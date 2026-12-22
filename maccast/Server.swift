import AppKit
import CryptoKit
import Darwin
import Network
import Security

func hex<T: Sequence>(_ bytes: T) -> String where T.Element == UInt8 {
  bytes.map { String(format: "%02x", $0) }.joined()
}
func unhex(_ text: String) -> Data? {
  guard text.utf8.count == 64, text.allSatisfy({ $0.isHexDigit && $0.isASCII }) else { return nil }
  let b = Array(text.utf8)
  return Data(
    stride(from: 0, to: 64, by: 2).compactMap {
      UInt8(String(decoding: b[$0..<$0 + 2], as: UTF8.self), radix: 16)
    })
}
enum Failure: Error { case invalid, identity }
func runTool(_ exe: String, _ arguments: [String]) throws -> Data {
  let p = Process()
  let out = Pipe()
  p.executableURL = URL(fileURLWithPath: exe)
  p.arguments = arguments
  p.standardOutput = out
  p.standardError = FileHandle.nullDevice
  try p.run()
  DispatchQueue.global().asyncAfter(deadline: .now() + (exe.hasSuffix("dns-sd") ? 2 : 8)) {
    if p.isRunning { p.terminate() }
  }
  let result = out.fileHandleForReading.readDataToEndOfFile()
  p.waitUntilExit()
  guard p.terminationStatus == 0 || exe.hasSuffix("dns-sd") else { throw Failure.invalid }
  return result
}
func makeIdentity(_ root: URL) throws -> (sec_identity_t, String) {
  let file = root.appendingPathComponent("identity.p12")
  if !FileManager.default.fileExists(atPath: file.path) {
    let dir = root.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let key = dir.appendingPathComponent("key").path
    let crt = dir.appendingPathComponent("cert").path
    let tmp = dir.appendingPathComponent("identity.p12")
    _ = try runTool(
      "/usr/bin/openssl",
      [
        "req", "-x509", "-newkey", "rsa:3072", "-nodes", "-sha256", "-days", "1825", "-subj",
        "/CN=MacCast", "-keyout", key, "-out", crt,
      ])
    _ = try runTool(
      "/usr/bin/openssl",
      [
        "pkcs12", "-export", "-in", crt, "-inkey", key, "-out", tmp.path, "-certpbe",
        "PBE-SHA1-3DES", "-passout", "pass:MacCast",
      ])
    try FileManager.default.moveItem(at: tmp, to: file)
  }
  let data = try Data(contentsOf: file)
  var items: CFArray?
  let options = [
    kSecImportExportPassphrase as String: "MacCast" as Any, kSecImportToMemoryOnly as String: true,
  ]
  let code = SecPKCS12Import(data as CFData, options as CFDictionary, &items)
  if code != errSecSuccess { NSLog("Identity import status %d", code) }
  guard code == errSecSuccess,
    let first = (items as? [[String: Any]])?.first,
    let raw = first[kSecImportItemIdentity as String]
  else { throw Failure.identity }
  let id = raw as! SecIdentity
  var cert: SecCertificate?
  guard SecIdentityCopyCertificate(id, &cert) == errSecSuccess, let cert,
    let local = sec_identity_create(id)
  else { throw Failure.identity }
  return (local, hex(SHA256.hash(data: SecCertificateCopyData(cert) as Data)))
}
func unlocked() -> Bool {
  guard let d = try? runTool("/usr/sbin/ioreg", ["-a", "-n", "Root", "-d1"]),
    let info = try? PropertyListSerialization.propertyList(from: d, format: nil)
  else { return false }
  let root = (info as? [Dict])?.first ?? (info as? Dict)
  return (root?["IOConsoleUsers"] as? [Dict])?.contains { u in
    (u["kCGSSessionUserIDKey"] as? NSNumber)?.uint32Value == getuid()
      && u["kCGSSessionOnConsoleKey"] as? Bool == true
      && u["kCGSessionLoginDoneKey"] as? Bool == true
      && u["CGSSessionScreenIsLocked"] as? Bool != true
  } == true
}
func verifyTV(_ target: String, _ ip: String) -> Bool {
  guard !target.hasPrefix("-"),
    let d = try? runTool("/usr/bin/dns-sd", ["-L", target, "_airplay._tcp", "local."])
  else { return false }
  let hosts = Set(
    String(decoding: d, as: UTF8.self).components(separatedBy: "can be reached at ").dropFirst()
      .compactMap { $0.split(separator: ":").first.map(String.init) })
  guard hosts.count == 1, let h = hosts.first, h.lowercased().hasSuffix(".local.") else {
    return false
  }
  var list: UnsafeMutablePointer<addrinfo>?
  guard getaddrinfo(h, nil, nil, &list) == 0 else { return false }
  defer { freeaddrinfo(list) }
  var cursor = list
  var ips = Set<String>()
  while let item = cursor?.pointee {
    cursor = item.ai_next
    guard item.ai_family == AF_INET else { continue }
    var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
    if getnameinfo(
      item.ai_addr, item.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0
    {
      ips.insert(String(cString: buf))
    }
  }
  return ips == [ip]
}
func isLocal(_ ip: String) -> Bool {
  guard let a = IPv4Address(ip) else { return false }
  let d = a.rawValue
  return d[0] == 10 || (d[0] == 192 && d[1] == 168) || (d[0] == 172 && (16...31).contains(d[1]))
}
final class MirrorServer {
  let listener: NWListener
  let fingerprint: String
  let record: URL
  let test: Bool
  var pin: String?
  var expires = Date.distantPast
  var busy = false
  var active = 0
  var onUpdate: (String) -> Void = { _ in }
  var title: String {
    var title = test ? "MacCast-Test" : (Host.current().localizedName ?? "Mac")
    while title.utf8.count > 46 { title.removeLast() }
    return title + " · " + fingerprint.prefix(6).uppercased()
  }
  // Load the local identity away from AppKit. Only the main queue starts the listener.
  static func prepare(root: URL, test: Bool = false,
                      completion: @escaping (Result<MirrorServer, Error>) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try MirrorServer(root: root, test: test) }
      DispatchQueue.main.async { completion(result) }
    }
  }
  init(root: URL, test: Bool = false) throws {
    self.test = test
    record = root.appendingPathComponent("paired")
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let (identity, fp) = try makeIdentity(root)
    fingerprint = fp
    let tls = NWProtocolTLS.Options()
    sec_protocol_options_set_local_identity(tls.securityProtocolOptions, identity)
    sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
    let params = NWParameters(tls: tls)
    if test && !args.contains("--browse-test") {
      params.requiredInterfaceType = .loopback
      params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    } else if let ipv4 = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
      ipv4.version = .v4
    }
    listener = try NWListener(using: params)
    if !test {
      let txt = NetService.data(fromTXTRecord: ["fp": Data(fp.utf8)])
      listener.service = NWListener.Service(name: title, type: "_maccast._tcp", txtRecord: txt)
    }
  }
  func start() {
    listener.newConnectionHandler = { [weak self] c in self?.accept(c) }
    listener.start(queue: .main)
  }
  func accept(_ c: NWConnection) {
    guard case .hostPort(let host, _) = c.endpoint else {
      c.cancel()
      return
    }
    let ip = String(String(describing: host).split(separator: "%")[0])
    guard active < 8, test ? ip == "127.0.0.1" : isLocal(ip) else {
      c.cancel()
      return
    }
    active += 1
    var done = false
    func end() {
      if !done {
        done = true
        active -= 1
        c.cancel()
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 20) { end() }
    c.start(queue: .main)
    let nonce = hex(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    c.send(
      content: Data((nonce + "\n").utf8),
      completion: .contentProcessed { err in if err != nil { end() } })
    var input = Data()
    func read() {
      c.receive(minimumIncompleteLength: 1, maximumLength: 256) { data, _, closed, err in
        guard !done, err == nil, let data else {
          end()
          return
        }
        input.append(data)
        guard input.count <= 256 else {
          end()
          return
        }
        if input.last != 10 {
          if closed { end() } else { read() }
          return
        }
        let line = String(decoding: input.dropLast(), as: UTF8.self)
        self.handle(line, nonce, ip) { reply in
          c.send(content: Data((reply + "\n").utf8), completion: .contentProcessed { _ in end() })
        }
      }
    }
    read()
  }
  func handle(_ line: String, _ nonce: String, _ ip: String, _ reply: @escaping (String) -> Void) {
    let a = line.components(separatedBy: " ")
    guard a.count == 3 else { return reply("AUTH") }
    if a[0] == "PAIR" {
      guard let code = pin, Date() < expires else { return reply("CODE") }
      pin = nil
      guard code == a[1], let key = unhex(a[2]) else {
        onUpdate("配对码无效，请重新生成")
        return reply("CODE")
      }
      guard test || unlocked() else {
        onUpdate("请先解锁 Mac")
        return reply("LOCKED")
      }
      do { try key.write(to: record, options: .atomic) } catch { return reply("ERROR") }
      onUpdate("已配对，等待电视发起投屏请求。")
      return reply("PAIRED")
    }
    guard a[0] == "CAST", let key = try? Data(contentsOf: record), key.count == 32,
      let proof = unhex(a[1]),
      HMAC<SHA256>.isValidAuthenticationCode(
        proof, authenticating: Data(("cast-v2:" + nonce + ":" + a[2]).utf8),
        using: SymmetricKey(data: key)),
      let raw = Data(base64Encoded: a[2]), raw.count <= 63,
      let target = String(data: raw, encoding: .utf8), !target.isEmpty,
      target.rangeOfCharacter(from: .controlCharacters) == nil
    else { return reply("AUTH") }
    guard !busy else { return reply("BUSY") }
    if test { return reply("ACCEPTED") }
    guard authorized() else { return reply("PERMISSION") }
    guard unlocked() else { return reply("LOCKED") }
    busy = true
    name = target
    guard state() == .free else {
      busy = false
      return reply("OTHER")
    }
    guard verifyTV(target, ip) else {
      busy = false
      return reply("TARGET")
    }
    log("cast accepted")
    reply("ACCEPTED")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
      defer { self.busy = false }
      func allowed() -> Bool {
        authorized() && unlocked() && (try? Data(contentsOf: self.record)) == key
      }
      guard allowed() else {
        log("cast cancelled")
        self.onUpdate("权限、配对或锁屏状态已改变，已停止投屏请求。")
        return
      }
      self.onUpdate("正在连接 " + target)
      let result = displayMenu(permit: allowed)
      log(result.0 ? "connected" : "connection unconfirmed")
      self.onUpdate(result.1)
    }
  }
}

#if DEBUG
  var testing: MirrorServer?
  func runTest() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    MirrorServer.prepare(root: dir, test: true) { result in
      guard case let .success(s) = result else { exit(1) }
      startTest(s, dir: dir)
    }
  }
  func startTest(_ s: MirrorServer, dir: URL) {
    testing = s
    if args.contains("--browse-test") {
      s.listener.service = NWListener.Service(
        name: s.title, type: "_maccast._tcp",
        txtRecord: NetService.data(fromTXTRecord: ["fp": Data(s.fingerprint.utf8)]))
    }
    s.pin = "123456"
    s.expires = Date().addingTimeInterval(30)
    s.listener.stateUpdateHandler = { state in
      if case .ready = state {
        print(s.listener.port!.rawValue, s.fingerprint)
        fflush(stdout)
      }
    }
    s.start()
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
      try? FileManager.default.removeItem(at: dir)
      exit(0)
    }
  }
#endif
