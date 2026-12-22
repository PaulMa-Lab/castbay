import AppKit
import ServiceManagement

func authorized(_ prompt: Bool = false) -> Bool {
  var opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt as Any]
  if #available(macOS 27.3, *) {
    let all = kAXTrustedCheckTargetAllApplications as String
    opts[kAXTrustedCheckOptionTargetBundleIdentifier as String] = prompt ? [all] as Any : all as Any
  }
  return AXIsProcessTrustedWithOptions(opts as CFDictionary)
}
final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 502, height: 460),
    styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let msg = NSTextField(wrappingLabelWithString: "正在启动…")
  let pin = NSTextField(labelWithString: "—")
  let label = NSTextField(labelWithString: "MacCast")
  let login = NSButton(checkboxWithTitle: "登录后自动启动", target: nil, action: nil)
  let auth = NSButton(title: "授权显示器控制", target: nil, action: nil)
  var server: MirrorServer?
  func applicationDidFinishLaunching(_ notification: Notification) {
    window.title = "MacCast for CastBay · 0.5.0 Public Beta 1"
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    status.button?.image = NSImage(
      systemSymbolName: "display.and.arrow.down", accessibilityDescription: "MacCast")
    if status.button?.image == nil { status.button?.title = "MacCast" }
    status.button?.target = self
    status.button?.action = #selector(show)
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.spacing = 14
    stack.frame = NSRect(x: 24, y: 20, width: 454, height: 420)
    window.contentView?.addSubview(stack)
    label.font = .boldSystemFont(ofSize: 22)
    pin.font = .monospacedDigitSystemFont(ofSize: 36, weight: .semibold)
    pin.textColor = .controlAccentColor
    func hint(_ text: String) -> NSTextField {
      let f = NSTextField(wrappingLabelWithString: text)
      f.widthAnchor.constraint(equalToConstant: 440).isActive = true
      f.textColor = .secondaryLabelColor
      f.alignment = .center
      return f
    }
    msg.alignment = .center
    msg.widthAnchor.constraint(equalToConstant: 440).isActive = true
    auth.target = self
    auth.action = #selector(ask)
    let pair = NSButton(title: "显示配对码", target: self, action: #selector(generate))
    let forget = NSButton(title: "解除配对", target: self, action: #selector(remove))
    let quit = NSButton(
      title: "退出 MacCast", target: NSApp, action: #selector(NSApplication.terminate(_:)))
    login.target = self
    login.action = #selector(toggle)
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    let row = NSStackView(views: [auth, pair, forget])
    let footer = NSStackView(views: [login, quit])
    footer.spacing = 32
    let views: [NSView] = [
      label, hint("在同一局域网打开「映湾 · MacCast」，选择上方名称。核对标识后输入配对码。配对成功将立即请求投屏。"), pin, msg, row,
      hint("控制权限用于操作系统显示器菜单，可能允许控制整台 Mac。只在可信网络配对，能操作该电视的人将能请求查看已解锁的完整桌面。"), footer,
      hint("CastBay · weenas 与贡献者   /   MacCast · PaulMa-Lab"),
    ]
    for v in views { stack.addArrangedSubview(v) }
    auth.isEnabled = false
    pair.isEnabled = false
    forget.isEnabled = false
    show()
    let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/MacCastPublic")
    MirrorServer.prepare(root: root) { [weak self] result in
      guard let self else { return }
      self.finishStartup(result)
      pair.isEnabled = self.server != nil
      forget.isEnabled = self.server != nil
    }
  }
  private func finishStartup(_ result: Result<MirrorServer, Error>) {
    do {
      let s = try result.get()
      server = s
      label.stringValue = s.title
      s.onUpdate = { [weak self] text in
        self?.msg.stringValue = text
        self?.refresh()
      }
      s.listener.stateUpdateHandler = { [weak self, weak s] state in
        guard let s else { return }
        switch state {
        case .ready:
          self?.msg.stringValue =
            FileManager.default.fileExists(atPath: s.record.path) ? "已配对，等待电视请求" : "请授权后点「显示配对码」"
        case .failed, .waiting: self?.msg.stringValue = "请检查局域网访问权限和网络，然后重新打开 MacCast。"
        default: break
        }
      }
      s.start()
      refresh()
      Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    } catch { msg.stringValue = "启动失败，请检查本机可用空间和应用目录权限。" }
  }
  func refresh() {
    guard let s = server else { return }
    let ok = authorized()
    auth.isEnabled = !ok
    auth.title = ok ? "控制已授权" : (requested ? "打开系统设置" : "授权显示器控制")
    if ok && requested {
      requested = false
      msg.stringValue = "已授权，点「显示配对码」开始配对。"
      NSApp.setActivationPolicy(.accessory)
      show()
    }
    if s.pin != nil && Date() >= s.expires {
      s.pin = nil
      msg.stringValue = "配对码已过期，请重新生成"
    }
    pin.stringValue = s.pin ?? "—"
  }
  func windowWillClose(_ n: Notification) {
    NSApp.setActivationPolicy(.accessory)
    if server?.pin != nil {
      server?.pin = nil
      msg.stringValue = "配对码已取消"
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    show()
    return true
  }
  @objc func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  private var requested = false
  @objc func ask() {
    if requested {
      if let link = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
      {
        NSWorkspace.shared.open(link)
      }
      return
    }
    requested = true
    NSApp.setActivationPolicy(.regular)
    show()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { _ = authorized(true) }
    msg.stringValue = "请在 macOS 系统窗口中确认 MacCast 的权限，再回来生成配对码。"
  }
  @objc func generate() {
    guard let s = server else { return }
    guard authorized() else {
      ask()
      return
    }
    guard unlocked() else {
      msg.stringValue = "无法确认 Mac 已解锁"
      return
    }
    s.pin = String(format: "%06d", Int.random(in: 0...999999))
    s.expires = Date().addingTimeInterval(600)
    msg.stringValue = "10 分钟内有效，仅可尝试一次。成功后替换之前配对的电视。"
    refresh()
  }
  @objc func remove() {
    guard let s = server else { return }
    s.pin = nil
    if FileManager.default.fileExists(atPath: s.record.path) {
      do { try FileManager.default.removeItem(at: s.record) } catch {
        msg.stringValue = "解除失败"
        return
      }
    }
    msg.stringValue = "已解除。当前投屏请在系统菜单里断开。"
    refresh()
  }
  @objc func toggle() {
    do {
      if login.state == .on {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch { msg.stringValue = "请先将 MacCast 放入应用程序，再检查系统登录项。" }
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
  }
}
