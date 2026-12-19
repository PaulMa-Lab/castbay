# MacCast for CastBay 0.4 · 真机测试

基于 weenas 和贡献者开发的[映湾投屏](https://github.com/weenas/castbay)。本地实验分支由 PaulMa-Lab 维护，保留 GPLv3。此版本用一个菜单栏应用取代早期的 Python 助手和独立配对应用。旧版手动填写地址和生成配置的步骤不适用。

## 安装和使用

1. 在 Apple 芯片 Mac 上使用 macOS 15 或更高版本。将 DMG 中的 MacCast 拖到 Applications，再从应用程序打开。测试版仅本地签名，未公证。允许访问本地网络。在窗口中按提示申请控制权限。新版 macOS 可能要求整机控制，请了解权限范围后再决定。
2. 点「显示配对码」。记下六位数字和名称末尾的设备标识。保持窗口打开。配对码十分钟内有效，仅可尝试一次。
3. 在同一可信局域网内，停止旧接收端，打开安卓测试版「映湾 · MacCast」。若有多台 Mac，请点「选择 Mac」。核对标识后在电视端输入配对码。再点 Mac 名称请求投屏。首次 AirPlay 系统验证与应用配对相互独立。
4. 退出窗口后服务驻留菜单栏。登录启动默认关闭。要撤销访问，在 Mac 端点「解除配对」。已在进行的投屏请在系统中断开。要停止服务点「退出 MacCast」。

每台 Mac 当前只保留一台电视的配对。所有可操作该电视的人均可请求显示已登录且未锁定的桌面。需要 IPv4 私网和 Bonjour，网络设备隔离会影响发现。选屏前检查接收器名称及来源地址，系统最终仍按名称选择。Mac 身份和配对资料仅保存在用户的 Application Support/MacCastConnect 目录，勿分享。应用日志在用户的 Library/Logs/MacCastConnect.log。

## 开发者

使用 macOS 27.3 SDK 和 Swift 6.4，运行 `bash maccast/build-connect.sh`。本机签名的应用在 `maccast/out/connect/`。请使用干净工作区，确保没有旧版生成的 assets/maccast 目录。依照上游环境初始化依赖，运行 `./gradlew -PreleaseSuffix=-maccast.4 :app:assembleStandardRelease :app:testStandardDebugUnitTest :app:lintVitalStandardRelease`。测试版使用 Gradle 默认调试签名，不要作为官方发行版分发。

开发调试构建可传入 `-D DEBUG` 并使用 `--loopback-test` 在回环地址运行临时 TLS 服务器。ConnectTest.java 与 Android 端 MacConnect.java 同时编译，参数为测试端口和测试证书指纹。测试不发起实际投屏。正式构建不启用测试入口。
