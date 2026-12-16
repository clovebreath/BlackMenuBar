# BlackMenuBar

[Website / 官网](https://clovebreath.github.io/BlackMenuBar/) · [Download for Mac](https://github.com/clovebreath/BlackMenuBar/releases/latest/download/BlackMenuBar.zip) · [中文说明](#中文说明)

**Upgrading from OldSchool** · Quit OldSchool and disable its login item first. Install BlackMenuBar in Applications, then re-enable Open at Login if needed. The bundle ID is unchanged so preferences can carry over.

**从 OldSchool 升级** · 请先关闭旧版的登录启动并退出旧版，再将 BlackMenuBar 拖入「应用程序」。如需自动启动，请在新版中重新勾选。内部标识保持不变，便于沿用偏好设置。

A black menu bar for macOS 14.2 and later. Runs on Apple silicon and Intel. Move BlackMenuBar to Applications and open it. Click the menu bar icon and choose **Language → System Default / 简体中文 / English**. The selection takes effect the next time you open the menu.

On macOS 26 with Reduce Transparency off, the native backdrop leaves text and icons to macOS without screen recording. If the system uses dark text or an opaque bar, reopen BlackMenuBar and enable Compatibility Mode. This mode uses ScreenCaptureKit locally, requires screen recording permission and shows the system capture indicator. No audio, saving or uploads.

This build is ad-hoc signed and not notarized. Check the release checksum and source before using Open Anyway in System Settings → Privacy & Security.

## 中文说明

点击菜单栏图标，选择「语言 → 跟随系统 / 简体中文 / English」。重新展开菜单即可看到新语言，选择会自动保存。


让 Mac 菜单栏呈现全屏时的黑底白字效果。保留系统菜单的点击操作，不修改壁纸、系统主题或辅助功能设置。

[下载最新版 BlackMenuBar.zip](https://github.com/clovebreath/BlackMenuBar/releases/latest/download/BlackMenuBar.zip) · [发布记录与校验文件](https://github.com/clovebreath/BlackMenuBar/releases)

## 安装

下载 **BlackMenuBar.zip**，解压后将 BlackMenuBar 拖进「应用程序」。支持 macOS 14.2 及以上，适用于 Apple Silicon 和 Intel。

- **原生背景** 在 macOS 26 及以上关闭「降低透明度」时默认启用。BlackMenuBar 只在菜单栏下方添加黑色背景，文字、图标、共享提示由 macOS 绘制。无需录屏权限，也不会因 BlackMenuBar 出现共享图标。建议关闭「显示菜单栏背景」并使用系统会显示白字的壁纸。
- **兼容模式** 适用于开启「降低透明度」、旧版 macOS 或系统显示黑字的情况。若菜单文字难以辨认，可重新双击运行中的 BlackMenuBar 打开菜单，勾选「使用兼容模式（需要录屏）」。点击感叹号图标选择「允许屏幕录制…」。应用仅在本机实时处理菜单栏区域，系统会显示录制指示器。
- 本版采用临时签名，未经 Apple 公证。如果系统阻止打开，请先核对来源和 SHA256.txt，确认信任后在「系统设置 → 隐私与安全性」中选择「仍要打开」。
- 授权后效果会自动启用。若仍提示待授权，请退出后重新打开。升级前请先退出旧版。
- 切换「降低透明度」后会自动调整模式。手动选择兼容模式后将记住偏好。

## 菜单栏设置

BlackMenuBar 静默常驻菜单栏，不显示 Dock 图标或启动窗口。点击矩形图标可查看版本、运行状态和生效的屏幕数量。暂停时显示暂停图标，缺少权限时显示感叹号。

- **登录时自动启动** 默认关闭。将应用放入「应用程序」后勾选即可。如果显示待批准，点击该项前往系统设置确认。
- **暂停 / 恢复** 立即停止或恢复菜单栏处理。暂停状态会保留到下一次启动。
- **仅在主显示器启用** 让外接副屏保留系统外观。
- **节能模式** 仅在兼容模式下显示，将最高刷新率从每秒 20 帧调至 8 帧。此选项和显示器选择会自动保存。
- **重新连接显示器** 可在唤醒或切换显示器后手动刷新效果。

## 工作原理与限制

原生背景模式通过 AppKit 创建不接收点击的背景窗口，不启动捕捉。兼容模式使用 ScreenCaptureKit 获取每块显示器顶部菜单栏区域的画面，按局部背景亮度提取文字和图标，再用一个允许点击穿透的窗口显示处理结果。系统授权范围是屏幕录制，应用不采集音频，不写入截图，不发送网络请求。

- 系统录制指示器及部分有颜色的图标会保留颜色。下拉菜单使用原有系统外观。
- 实时处理有少量延迟和额外能耗。透明菜单栏下的高对比度壁纸可能留下纹理。若出现重影或文字不清，请暂停应用。
- 本机已在 macOS 26 下验证「降低透明度」开关两种状态。其他系统版本、多显示器和自动隐藏场景尚未全面测试。

## 本地构建

安装 Xcode Command Line Tools 后，在项目根目录执行 `./scripts/build.sh`。产物为 `.build/BlackMenuBar.app` 和 `.build/BlackMenuBar.zip`。

向 GitHub 推送形如 `v1.0.1` 的版本标签会触发 GitHub Actions，构建通用应用、验证临时签名和压缩包，并发布 ZIP 和 SHA-256 校验文件。发布前请更新 RELEASE.md。
