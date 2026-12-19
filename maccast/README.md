> **0.4 测试分支**　请使用[菜单栏版安装说明](CONNECT.md)。下方是旧版设计和历史步骤。

# MacCast for CastBay · 映湾投屏

在电视上点一次「Mac mini · 主动投屏」，让已配对的无头 Mac 把桌面投到电视上。适合已经登录 Mac，又不想每次找另一台设备远程操作的用户。

**原作与分工**　[CastBay · 映湾投屏](https://github.com/weenas/castbay) 由 weenas 和项目贡献者开发，提供 Android 接收端、AirPlay、解码、播放、全屏显示等能力。感谢 [easonxiang 对原型的反馈](https://github.com/weenas/castbay/issues/532#issuecomment-7860013866)。本分支由 PaulMa-Lab 独立维护，增加电视端请求按钮、配对和 Mac 助手，不代表映湾官方。沿用 [GPLv3](../LICENSE) 和原有署名。原项目的下载链接不含主动投屏功能。

**Experimental source fork.** The original CastBay receiver is by [weenas and contributors](https://github.com/weenas/castbay). PaulMa-Lab adds a TV-side request button and a separate macOS helper. This is an unofficial, opt-in companion, not an upstream release. Tested as a private prototype on one Mac mini and Android display. This generalized branch still needs hardware validation. Mac UI messages are currently Chinese.

## 工作方式与限制

1. 电视端仅向配对的 Mac 发送请求。Mac 校验证书通道内的请求凭据、来源地址、桌面状态和 Bonjour 接收器地址，再启动本地 MacCast 应用。
2. MacCast 通过 macOS 辅助功能操作「系统设置 → 显示器」，选择唯一匹配的接收器。音视频由系统 AirPlay 直接传给映湾。助手不接收任意命令，不传输视频，也不负责切换音箱。
3. 目前是一台 Mac 对一台电视。需要固定的局域网 IPv4、已唤醒且已登录解锁的 Mac，以及前台运行的映湾。不能远程解锁、唤醒或抢占已有投屏。多机选择还在计划中。
4. 原型已在无头 Mac mini 和安卓大屏上跑通。本分支改为每人本地生成配置，未做新版真机验收。系统语言、macOS 更新和不同电视的密钥库都可能影响兼容性。

## 从源码试用 / Local build

Use a trusted private LAN. Anyone with access to the paired TV can request your entire unlocked desktop. Never forward the helper port. Build your own APK with a local certificate. Keep the Mac awake, signed in and unlocked.

准备 macOS、Swift 命令行工具、Python 3.10+、JDK 17–21 和[上游 Android 构建环境](../README.md#building-from-source)。原型开发环境为 macOS 27.3、Swift 6.4。以下命令从仓库根目录运行。请将两个参数替换为 Mac 和电视各自的局域网地址，建议在路由器上保留地址。

```bash
git clone --branch maccast https://github.com/PaulMa-Lab/castbay.git
cd castbay
git submodule update --init -- third_party
./maccast/build.sh
python3 maccast/setup_local.py MAC_IPV4 TV_IPV4
./gradlew :app:assembleStandardDebug
```

- 将 `app/build/outputs/apk/standard/debug/app-standard-debug.apk` 安装到自己的电视。包名独立，两个接收端不要同时运行。打开设置，把设备名自定义为 `MacCast TV`，关闭「名称后附加电视名称」，确认首页设备名完全一致。未生成配置时不会显示按钮。标准版和 F-Droid 构建都关闭了上游应用内更新。
- In the TV settings, name the receiver exactly `MacCast TV` and disable the TV name suffix. Keep the app open. Authorize only the locally built MacCast app for UI control. Run the helper below in a terminal, open MacCast Pair, generate a code and enter it on the TV. Select **Mirror Mac mini**. Stop the helper with Ctrl+C.
- 在 Mac 的隐私与安全设置里，仅对自己编译的 `maccast/out/MacCast.app` 授予操作显示器设置所需的权限。新版 macOS 可能需要「系统与 App 保护覆盖」的整机控制权限。这项权限范围很大，若不接受请勿启用。配对应用和 Python 服务不需要这项权限。重新编译后可能要重新授权。
- 运行下面的命令，保持终端打开。本分支不自动安装登录项。

```bash
python3 -I maccast/helper.py
```

打开 `maccast/out/MacCast Pair.app`，显示六位配对码。在电视端选「配对 Mac mini」输入数字，再点「Mac mini · 主动投屏」。配对码十分钟内只能尝试一次。首次使用可能要确认系统弹窗。请求获准不代表画面已经送达，请在电视上确认。

## 安全与撤销

- 仅在自己控制的可信局域网中使用。服务绑定指定 Mac 地址的 TCP 18136，仅接受指定电视地址。电视固定验证 Mac 的证书，配对后使用 Android Keystore 和每次连接的新挑战验证请求。AirPlay 最后仍按设备名称选取，不能保证同名设备的身份。不要开放公网端口。
- 任何能操作已配对电视的人都可能看到完整桌面。可在 MacCast Pair 解除配对，在电视「管理」清除凭据。要立即停止新请求，在终端按 Ctrl+C。已建立的镜像需在 Mac 单独断开。停用后撤销 MacCast 的控制权限。
- Mac 的本地配置、证书私钥和配对状态在 `~/Library/Application Support/MacCast/`，诊断日志在 `~/Library/Logs/MacCast.log`。请勿上传。生成的 APK 含本机地址和公有证书，不适合公开分发。应用原有的统计及报告选项仍由映湾提供，排查本分支问题请勿将配对数据发给上游。
- 地址变更时先停助手，重新执行配置、构建、安装和配对。证书有效期一年。过期时停止助手，妥善移走原 MacCast 配置目录，再重新初始化并配对。不要复用其他人的证书或签名材料。

## 开发验证

```bash
./maccast/build.sh
maccast/out/MacCast.app/Contents/MacOS/MacCast --test
(cd maccast && python3 test_helper.py)
./gradlew :app:testStandardDebugUnitTest :app:testFdroidDebugUnitTest :app:lintVitalStandardRelease :app:lintVitalFdroidRelease
```

测试只在回环地址使用临时证书和模拟连接动作。它不测试电视上的 Android Keystore、系统弹窗或实际画面。真机验收时检查首次配对、断开后再次请求、锁屏拒绝、解除配对、播放时隐藏系统栏和声音输出。更新上游时优先对照正式标签，保留本分支包名与更新策略。
