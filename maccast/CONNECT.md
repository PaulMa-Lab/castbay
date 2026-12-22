# MacCast for CastBay 0.5.0 · Public Beta 1

基于 weenas 和贡献者开发的[映湾投屏](https://github.com/weenas/castbay)。此独立分支由 PaulMa-Lab 维护，保留 GPLv3。此版本用一个菜单栏应用取代早期的 Python 助手和独立配对应用。旧版手动填写地址和生成配置的步骤不适用。

[下载配套 APK、DMG、源码和校验值](https://github.com/PaulMa-Lab/castbay/releases/tag/maccast-0.5.0-beta.1) · [English](README.md)

Android 6 及以上的 ARM 电视、盒子或平板可使用同一份 APK，含 arm64-v8a 和 armeabi-v7a。基于映湾 1.14.0 和[全屏修复](https://github.com/weenas/castbay/pull/523)，独立包名，不覆盖官方版。不支持手机接收。自动更新关闭，请从本 Fork 获取新版。

**配对会立即请求展示整个桌面。** 请先关好敏感窗口。仅在可信局域网配对，避免同名接收器。MacCast 使用本地 TLS、设备指纹和配对凭据，局域网发现依赖网络可信。不要将端口映射到公网。映湾已有网络功能仍按接收端设置运行。安装前请核对 SHA256SUMS.txt。若系统阻止启动，请从源码构建或停止安装，保留系统安全保护。

## 安装和使用

1. 在 Apple 芯片 Mac 上使用 macOS 15 或更高版本。打开 DMG，将 MacCast.app 拖到「应用程序」，再从应用程序打开。测试版仅本地签名，未公证。允许访问本地网络。在窗口中按提示申请控制权限。新版 macOS 可能要求整机控制，请了解权限范围后再决定。
2. 点「显示配对码」。记下六位数字和名称末尾的设备标识。保持窗口打开。配对码十分钟内有效，仅可尝试一次。
3. 在同一可信局域网内，停止旧接收端，打开安卓测试版「映湾 · MacCast Beta」。若有多台 Mac，请点「选择 Mac」。核对标识后在电视端输入配对码。点「配对并投屏」后，电视会保存配对并自动请求一次投屏。无需再点 Mac 名称。首次 AirPlay 系统验证与应用配对相互独立。
4. 退出窗口后服务驻留菜单栏。登录启动默认关闭。要撤销访问，在 Mac 端点「解除配对」。已在进行的投屏请在系统中断开。要停止服务点「退出 MacCast」。

每台 Mac 当前只保留一台电视的配对。所有可操作该电视的人均可请求显示已登录且未锁定的桌面。需要 IPv4 私网和 Bonjour，网络设备隔离会影响发现。选屏前检查接收器名称及来源地址，系统最终仍按名称选择。Mac 身份和配对资料仅保存在用户的 Application Support/MacCastPublic 目录，勿分享。应用日志在用户的 Library/Logs/MacCastPublic.log。

## 再次使用和故障排查

- 此预览版只连接已登录且解锁的 Mac。锁屏时请先在 Mac 上解锁，然后在电视上点一次对应的 Mac。无需调整密码等待时间或佩戴手表。
- 找不到 Mac 或刚重开过助手时，请在「选择 Mac」中点「刷新」，重新核对设备标识。只有一台设备时可从「管理」进入列表。
- 如果配对已完成但未收到画面，先确认 Mac 仍解锁、控制权限已允许、映湾仍在前台。检查是否已有其他 AirPlay 投屏。确认后可手动点一次 Mac 名称，无需重新配对。
- Mac 本地日志中，cast accepted 表示请求通过，connected 表示系统检测到对应连接。是否实际显示画面仍需看电视。connection unconfirmed 表示未确认，可能稍后连上，请勿连续点击。

## 交给 Agent 安装

可以把下面这段话交给自己的助手。授权、核对设备及输入配对码由本人完成。

> 请从我指定的 MacCast 预览源码或可信的配套安装包安装 MacCast 和映湾 MacCast。保留已有投屏软件和配对资料，不关闭系统安全保护，不更改锁屏策略。遇到控制权限、本地网络授权或配对，请停下告诉我在哪里操作，不读取配对码和凭据。等我确认可以展示完整桌面后再测试，确认电视端有画面。

## Build from source

Use the full source archive attached to this release, or check out the tag and initialize the four Android submodules listed below. Follow the upstream [Android build prerequisites](../README.md). The Mac build uses the macOS 27.3 SDK and Swift 6.4.

```sh
# Git checkout only
git submodule update --init -- third_party/UxPlay third_party/alac third_party/libplist third_party/openssl

# Apple Silicon
bash maccast/build-connect.sh
maccast/out/connect/MacCast.app/Contents/MacOS/MacCast --test

# Android
./gradlew -PreleaseSuffix=-maccast.0.5.0-beta.1 :app:testStandardDebugUnitTest :app:lintVitalStandardRelease :app:assembleStandardRelease
```

The Mac app uses a local ad hoc signature. The Android build falls back to a debug key when release signing variables are absent. A self-built APK cannot update the published APK unless the signing identity matches. Keep signing files and pairing data outside the repository.

早期 Python 原型和固定地址配置不适用于本版。此版本仅支持系统原生 AirPlay，未加入锁屏唤醒、手表解锁或音频切换。Mac 助手界面为中文，系统菜单定位主要适配中英文环境。
