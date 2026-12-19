import AppKit
import CryptoKit
import Darwin

umask(0o077)
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Application Support/MacCast")
let pending = folder.appendingPathComponent("pending")
let paired = folder.appendingPathComponent("paired")
func show(_ title: String, _ detail: String) {
  let msg = NSAlert()
  msg.messageText = title
  msg.informativeText = detail
  msg.runModal()
}
app.activate(ignoringOtherApps: true)
let entry = NSAlert()
entry.messageText = "MacCast for CastBay · 映湾投屏"
entry.informativeText = "配对后，接收端上的人可以在 Mac 已登录并解锁时，点击查看这台 Mac 的整个桌面。请只在自己的设备和可信家庭网络上配对。"
entry.addButton(withTitle: "显示配对码")
entry.addButton(withTitle: "取消")
if FileManager.default.fileExists(atPath: paired.path) { entry.addButton(withTitle: "解除配对") }
let action = entry.runModal()
if action == .alertThirdButtonReturn {
  try? FileManager.default.removeItem(at: pending)
  do {
    try FileManager.default.removeItem(at: paired)
    show("已解除配对", "接收端不能再请求投屏。已在进行的投屏不受影响。")
  } catch { show("解除失败", "请检查助手文件权限。") }
} else if action == .alertFirstButtonReturn {
  let code = String(format: "%06d", Int.random(in: 0...999999))
  let hash = SHA256.hash(data: Data(code.utf8)).map { String(format: "%02x", $0) }.joined()
  let payload = Data("\(Int(Date().timeIntervalSince1970)+600) \(hash)".utf8)
  do {
    try payload.write(to: pending, options: .atomic)
    let dialog = NSAlert()
    dialog.messageText = "配对码   " + code
    dialog.informativeText =
      "10 分钟内有效，仅可尝试一次。记住数字，点「已记下」后再停止镜像。打开接收端上的映湾，点「配对 Mac mini」输入数字。配对后旧设备凭据失效。"
    dialog.addButton(withTitle: "已记下")
    dialog.addButton(withTitle: "作废")
    if dialog.runModal() == .alertSecondButtonReturn, (try? Data(contentsOf: pending)) == payload {
      try? FileManager.default.removeItem(at: pending)
    }
  } catch { show("生成失败", "无法写入配对状态。") }
}
