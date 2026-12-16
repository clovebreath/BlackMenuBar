# OldSchool

让 Mac 菜单栏呈现全屏时的黑底白字效果。保留系统菜单的点击操作，不修改壁纸、系统主题或辅助功能设置。

[下载最新版 OldSchool.zip](https://github.com/clovebreath/OldSchool/releases/latest/download/OldSchool.zip) · [发布记录与校验文件](https://github.com/clovebreath/OldSchool/releases)

## 安装

下载 **OldSchool.zip**，解压后将 OldSchool 拖进「应用程序」。支持 macOS 14.2 及以上，适用于 Apple Silicon 和 Intel。

- 首次启动需要屏幕录制权限。应用只在本机实时处理菜单栏区域，不保存或上传画面。使用期间系统会显示录制指示器。
- 本版采用临时签名，未经 Apple 公证。如果系统阻止打开，请先核对来源和 SHA256.txt，确认信任后在「系统设置 → 隐私与安全性」中选择「仍要打开」。
- 授权后重新打开应用。点击菜单栏的矩形图标可暂停或退出，立即恢复系统外观。
- 建议开启「显示菜单栏背景」并保持菜单栏可见。透明背景、复杂壁纸或自动隐藏可能影响效果。

## 工作原理与限制

OldSchool 使用 ScreenCaptureKit 获取每块显示器顶部菜单栏区域的画面，按局部背景亮度提取文字和图标，再用一个允许点击穿透的窗口显示处理结果。系统授权范围是屏幕录制，应用不采集音频，不写入截图，不发送网络请求。

- 系统录制指示器及部分有颜色的图标会保留颜色。下拉菜单使用原有系统外观。
- 实时处理有少量延迟和额外能耗。透明菜单栏下的高对比度壁纸可能留下纹理。若出现重影或文字不清，请暂停应用。
- 本机在 macOS 26 的「降低透明度」模式下验证。其他系统版本、多显示器和自动隐藏场景尚未全面测试。

## 本地构建

安装 Xcode Command Line Tools 后，在项目根目录执行 `./scripts/build.sh`。产物为 `.build/OldSchool.app` 和 `.build/OldSchool.zip`。

向 GitHub 推送形如 `v1.0.1` 的版本标签会触发 GitHub Actions，构建通用应用、验证临时签名和压缩包，并发布 ZIP 和 SHA-256 校验文件。发布前请更新 RELEASE.md。
