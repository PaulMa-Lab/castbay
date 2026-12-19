import AppKit
import ApplicationServices

let name = "MacCast TV"
let args = CommandLine.arguments
let probe = args.contains("--probe")
let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/MacCast.log")
func log(_ message: String) {
  let line = ISO8601DateFormatter().string(from: Date()) + " " + message + "\n"
  print(line, terminator: "")
  if args.contains("--test") { return }
  if !FileManager.default.fileExists(atPath: logURL.path) {
    try? Data().write(to: logURL, options: .withoutOverwriting)
  }
  if let file = try? FileHandle(forWritingTo: logURL) {
    defer { try? file.close() }
    _ = try? file.seekToEnd()
    try? file.write(contentsOf: Data(line.utf8))
  }
}
enum State: String { case free, target, occupied, unknown }
typealias Dict = [String: Any]
func classify(_ data: Dict) -> State {
  guard let gpu = data["SPDisplaysDataType"] as? [Dict], !gpu.isEmpty else { return .unknown }
  let screens = gpu.flatMap { $0["spdisplays_ndrvs"] as? [Dict] ?? [] }
  let air = screens.filter { ($0["spdisplays_connection_type"] as? String) == "spdisplays_airplay" }
  if air.isEmpty { return .free }
  let devices = (data["SPAudioDataType"] as? [Dict] ?? []).flatMap { $0["_items"] as? [Dict] ?? [] }
  let outputs = devices.filter {
    ($0["coreaudio_device_transport"] as? String) == "coreaudio_device_type_airplay"
  }
  return outputs.count == 1 && (outputs[0]["_name"] as? String) == name ? .target : .occupied
}
func state() -> State {
  let p = Process()
  let pipe = Pipe()
  p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
  p.arguments = ["-timeout", "5", "-json", "SPDisplaysDataType", "SPAudioDataType"]
  p.standardOutput = pipe
  guard (try? p.run()) != nil else { return .unknown }
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  p.waitUntilExit()
  guard p.terminationStatus == 0, let d = try? JSONSerialization.jsonObject(with: data) as? Dict
  else { return .unknown }
  return classify(d)
}
func pauseFor(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
typealias Element = AXUIElement
func attr(_ e: Element, _ key: String) -> AnyObject? {
  var v: CFTypeRef?
  guard AXUIElementCopyAttributeValue(e, key as CFString, &v) == .success else { return nil }
  return v
}
func labels(_ e: Element) -> [String] {
  ["AXTitle", "AXDescription", "AXValue"].compactMap { attr(e, $0) as? String }
}
func role(_ e: Element) -> String { attr(e, "AXRole") as? String ?? "" }
func find(_ e: Element, _ match: (Element) -> Bool, _ depth: Int = 0) -> Element? {
  if match(e) { return e }
  if depth >= 16 { return nil }
  for child in attr(e, "AXChildren") as? [Element] ?? [] {
    if let x = find(child, match, depth + 1) { return x }
  }
  return nil
}
func press(_ e: Element) -> Bool { AXUIElementPerformAction(e, "AXPress" as CFString) == .success }
func waitFor(_ seconds: Double, _ query: () -> Element?) -> Element? {
  let end = ProcessInfo.processInfo.systemUptime + seconds
  repeat {
    if let x = query() { return x }
    pauseFor(0.25)
  } while ProcessInfo.processInfo.systemUptime < end
  return nil
}
func displayMenu() -> (Bool, String) {
  guard let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension"),
    NSWorkspace.shared.open(url)
  else { return (false, "无法打开显示器设置") }
  var lastInfo = ""
  func windows() -> [Element] {
    guard
      let pid = NSRunningApplication.runningApplications(
        withBundleIdentifier: "com.apple.systempreferences"
      ).first?.processIdentifier
    else { return [] }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 2)
    var v: CFTypeRef?
    let err = AXUIElementCopyAttributeValue(app, "AXWindows" as CFString, &v)
    let wins = v as? [Element] ?? []
    let info =
      "windows=\(wins.count) error=\(err.rawValue) displays=\(wins.contains{labels($0).contains("显示器") || labels($0).contains("Displays")})"
    if lastInfo != info {
      log(info)
      lastInfo = info
    }
    return wins
  }
  func button() -> Element? {
    for win in windows() {
      let correct = !Set(labels(win)).isDisjoint(with: ["显示器", "Displays"])
      if let b = find(
        win,
        { e in
          let r = role(e)
          guard ["AXMenuButton", "AXButton", "AXPopUpButton"].contains(r) else { return false }
          let id = attr(e, "AXIdentifier") as? String ?? ""
          if id == "plus" && correct { return true }
          return (correct || id == "plus")
            && !Set(labels(e)).isDisjoint(with: ["添加", "添加显示器", "Add", "Add Display"])
        })
      {
        return b
      }
    }
    return nil
  }
  func inspect() {
    for ext in NSRunningApplication.runningApplications(
      withBundleIdentifier: "com.apple.Displays-Settings.extension")
    {
      let app = AXUIElementCreateApplication(ext.processIdentifier)
      var v: CFTypeRef?
      let err = AXUIElementCopyAttributeValue(app, "AXChildren" as CFString, &v)
      log("DisplaysExt pid=\(ext.processIdentifier) children error=\(err.rawValue)")
    }
    for w in windows() {
      var roles = [String: Int]()
      _ = find(
        w,
        { e in
          let r = role(e)
          roles[r, default: 0] += 1
          if r.isEmpty || r == "AXMenuButton" {
            var pid: pid_t = 0
            let pidErr = AXUIElementGetPid(e, &pid)
            var v: CFTypeRef?
            let err = AXUIElementCopyAttributeValue(e, "AXRole" as CFString, &v)
            log(
              "node pid=\(pid) piderr=\(pidErr.rawValue) roleerr=\(err.rawValue) proc=\(NSRunningApplication(processIdentifier:pid)?.bundleIdentifier ?? "-")"
            )
          }
          if r == "AXMenuButton" || attr(e, "AXIdentifier") as? String == "plus" {
            log("menu role=\(r) plus=\((attr(e,"AXIdentifier") as? String)=="plus")")
          }
          return false
        })
      log("roles \(roles)")
    }
  }
  guard waitFor(9, { button() }) != nil else {
    inspect()
    return (false, "未找到显示器设置的添加按钮")
  }
  func menu() -> Element? {
    for w in windows() { if let m = find(w, { role($0) == "AXMenu" }) { return m } }
    return nil
  }
  func cancel() { if let m = menu() { AXUIElementPerformAction(m, "AXCancel" as CFString) } }
  func locate() -> Element? {
    guard let b = button() else { return nil }
    if menu() == nil && !press(b) { return nil }
    return waitFor(4) {
      guard let m = menu() else { return nil }
      let items = attr(m, "AXChildren") as? [Element] ?? []
      let found = items.filter { role($0) == "AXMenuItem" && labels($0).contains(name) }
      return found.count == 1 ? found[0] : nil
    }
  }
  for attempt in 1...4 {
    if !probe && state() != .free { return (false, "显示状态已变化，已停止操作") }
    if attempt > 1 {
      _ = NSWorkspace.shared.open(url)
      pauseFor(1.3)
    }
    log("menu \(attempt)")
    let item = locate()
    if let item = item {
      if probe {
        cancel()
        return (true, "已找到接收端，检查模式未点击设备")
      }
      guard state() == .free, (attr(item, "AXMenuItemMarkChar") as? String ?? "").isEmpty,
        (attr(item, "AXEnabled") as? Bool) == true, labels(item).contains(name)
      else {
        cancel()
        return (false, "接收端已勾选、不可用或已有投屏，已停止操作")
      }
      log("request target once")
      guard press(item) else {
        cancel()
        return (false, "无法选择接收端，未重试")
      }
      for _ in 0..<20 {
        pauseFor(0.7)
        if state() == .target { return (true, "已连接接收端") }
      }
      return (false, "未确认连接，请检查映湾或配对提示")
    }
    cancel()
    pauseFor(0.6)
  }
  return (false, "未发现唯一的MacCast TV，请确认映湾已打开")
}
if args.contains("--test") {
  let air: Dict = ["spdisplays_connection_type": "spdisplays_airplay"]
  let a: Dict = ["SPDisplaysDataType": [["spdisplays_ndrvs": [air]]]]
  assert(classify([:]) == .unknown)
  assert(classify(["SPDisplaysDataType": [Dict()]]) == .free)
  assert(classify(a) == .occupied)
  for n in [name, "Other TV"] {
    var d = a
    d["SPAudioDataType"] = [
      ["_items": [["_name": n, "coreaudio_device_transport": "coreaudio_device_type_airplay"]]]
    ]
    assert(classify(d) == (n == name ? .target : .occupied))
  }
  print("5 checks passed")
  exit(0)
}
let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
status.button?.title = "MacCast…"
func finish(_ ok: Bool, _ msg: String) -> Never {
  log(msg)
  status.button?.title = msg
  if !ok && !probe {
    let alert = NSAlert()
    alert.messageText = "MacCast"
    alert.informativeText = msg
    application.activate(ignoringOtherApps: true)
    alert.runModal()
  } else {
    pauseFor(1.5)
  }
  exit(ok ? 0 : 1)
}
#if compiler(>=6.3)
  if #available(macOS 27.3, *), args.contains("--request-all") || args.contains("--permissions") {
    func allowed(_ target: String, prompt: Bool = false) -> Bool {
      let options = [
        kAXTrustedCheckOptionTargetBundleIdentifier as String: target as Any,
        kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt as Any,
      ]
      return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    let all = kAXTrustedCheckTargetAllApplications as String
    log(
      "all=\(allowed(all)) displays=\(allowed("com.apple.Displays-Settings.extension")) settings=\(allowed("com.apple.systempreferences")) control=\(allowed("com.apple.controlcenter"))"
    )
    if args.contains("--request-all") && !allowed(all) {
      application.setActivationPolicy(.regular)
      let w = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 440, height: 115), styleMask: [.titled, .closable],
        backing: .buffered, defer: false)
      w.title = "MacCast · 权限检查"
      w.isReleasedWhenClosed = false
      let label = NSTextField(wrappingLabelWithString: "正在请求系统授权。请只在 macOS 系统提示中确认。")
      label.frame = NSRect(x: 20, y: 12, width: 400, height: 83)
      w.contentView?.addSubview(label)
      w.center()
      w.makeKeyAndOrderFront(nil)
      application.activate(ignoringOtherApps: true)
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
        guard w.isVisible else { exit(0) }
        let opts = [
          kAXTrustedCheckOptionTargetBundleIdentifier as String: [
            kAXTrustedCheckTargetAllApplications as String
          ] as Any, kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true as Any,
        ]
        let ok = AXIsProcessTrustedWithOptions(opts as CFDictionary)
        log("front=\(application.isActive) all prompt returned=\(ok)")
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
        label.stringValue = "系统尚未确认整机权限。这里是MacCast的状态窗口，不接收密码。请查看系统设置中的授权请求。"
      }
      Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
        if !w.isVisible { exit(0) }
        if allowed(all) {
          log("all approved")
          exit(0)
        }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 150) { exit(2) }
      application.run()
    }
    exit(0)
  }
#endif
let initial = state()
log("start \(initial.rawValue) probe=\(probe) AX=\(AXIsProcessTrusted())")
if !AXIsProcessTrusted() {
  if probe { finish(false, "尚未授权") }
  let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
  _ = AXIsProcessTrustedWithOptions(prompt)
  log("waiting for permission, no connection attempt")
  exit(2)
}
if !probe {
  switch initial {
  case .target: finish(true, "接收端已连接")
  case .occupied: finish(false, "已有其他或未识别的投屏，保持原样")
  case .unknown: finish(false, "无法确认目前显示状态")
  case .free: break
  }
}
let result = displayMenu()
finish(result.0, result.1)
