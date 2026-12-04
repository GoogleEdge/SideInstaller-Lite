# SideInstaller Lite

基于 [SideInstaller by FrizzleM](https://github.com/FrizzleM/SideInstaller) 的个人使用改版。打开应用即可导入配对文件、登录 Apple ID、安装官方 LiveContainer + SideStore 合并版。

## 在 iPad 上使用

1. 安装并打开自行签名的 SideInstaller Lite。部署目标为 iPadOS 17.4。启用开发者模式，连接 LocalDevVPN，并在首次使用时允许本地网络访问。
2. 从「文件」选取已为本机配对的 `.mobiledevicepairing` 或 `.plist`。应用会检查文件结构、用本机 VPN 验证配对，并核对记录里的 UDID（如果有）。只有验证通过后才会替换已保存的文件。
3. 使用原签名的 Apple ID 登录。如 Apple 要求两步验证或选择开发团队，会弹出相应界面。
4. 点击「下载、签名并安装」。跟随进度，安装后根据系统提示信任开发者。合并版首次启用仍按 [LiveContainer 官方说明](https://livecontainer.github.io/docs/installation/lc_sidestore) 设置。

该流程使用已存在的经典 lockdown 配对记录。iPadOS 26.4 起系统会拒绝旧式记录通过本机 VPN 连接。导入入口仍可打开，连接验证失败时会明确报错。

### 内置 SideStore 登录

安装目标是 LiveContainer 官方推荐的 Nightly 合并包。首次登录若闪退，在内置 SideStore 的 Settings → User Customizations 关闭 On-Device Anisette，再通过 Anisette Servers 选 SideStore (New) 重试。开发者磁盘映像（DDI）的检查属于调试和 JIT 诊断，排查登录时先看 Anisette 和网络。

### 已有应用的数据

合并版的宿主是 LiveContainer，原始 Bundle ID 为 `com.kdt.livecontainer`。独立 SideStore 的原始 Bundle ID 是 `com.SideStore.SideStore`。如果设备上已有 LiveContainer，只有签名产物的 Bundle ID 和完整 `application-identifier` 与现有安装一致才会尝试原位安装。应用不会先卸载旧应用。

独立 SideStore 的数据库和账号仍留在原应用的数据容器。把合并版装上去无法恢复掉签的独立 SideStore，也不会自动把数据库、账号和应用列表迁入合并版。安装过程不会自动吊销原有签名证书。

## 构建自己使用的未签名 IPA

在自己的 fork 中启用 Actions。打开 **Actions → Build unsigned IPA → Run workflow**，然后从该次运行的 **Artifacts → SideInstaller-Lite-unsigned** 下载。工作流使用 GitHub 的 macos-26-intel runner，无需配置签名证书、密码、描述文件或 Secrets。

本地构建需要 Xcode 26 和 iOS 26 SDK、XcodeGen 和 Rust，运行 `bash scripts/build-ipa.sh`。Xcode SDK 属于构建环境，设备部署目标仍为 17.4。下载地址集中在 `ios-app/SideStoreDownloader.swift` 的 `recoveryAssetURL`。

此改版替换了原启动入口、前台安装流程和发布工作流。保留上游 Apple ID 登录、设备连接、签名、安装与配置交接实现。许可见 [LICENSE.md](LICENSE.md)。
