# BlackMenuBar

[Website / 官网](https://clovebreath.github.io/BlackMenuBar/) · [Download for Mac / 下载](https://github.com/clovebreath/BlackMenuBar/releases/latest/download/BlackMenuBar.zip) · [Releases](https://github.com/clovebreath/BlackMenuBar/releases)

A native black backdrop for your Mac menu bar. macOS draws the original text, icons and privacy indicators. No screen recording, audio capture or uploads. Requires macOS 14.2 or later. For a transparent system menu bar, use macOS 26 or later.

![Settings](docs/en.png)

## BlackMenuBar 2.0 · 无需录屏权限

退出旧版后解压 **BlackMenuBar.zip**，将应用移入「应用程序」。支持 Intel 和 Apple silicon。推荐 macOS 26，关闭「降低透明度」和「显示菜单栏背景」。旧系统或不透明菜单栏可能无法显示纯黑背景。

- 已彻底移除录屏模式。旧版用户可在系统设置中撤销原录屏权限。
- 如果浅色墙纸导致黑字，点击菜单栏图标 → **浅色墙纸白字辅助…** → 应用副本。看不清图标时，可再次打开运行中的应用来展开菜单。
- 该功能仅在确认后把当前桌面换成顶部带黑条的静态副本，原图保持不变。macOS 决定最终字色。暂停或退出不会切换墙纸，请使用「恢复原墙纸」。动态效果、轮换和裁剪可能需要手动恢复。
- 此版本采用临时签名，未经 Apple 公证。建议先核对 SHA256.txt 和来源，确认信任后再打开。

## No screen recording required

Quit the previous version and move BlackMenuBar to Applications. The Universal build is ad-hoc signed and not notarized. Screen recording has been removed. You can revoke previous grants. For a pure black bar use macOS 26 with Reduce Transparency and Show menu bar background off.

If macOS chooses dark text, select **White Text for Light Wallpaper…** and confirm. Reopen the running app if the icon is hard to see. A new static copy with a black strip at the top helps macOS select white text. It stays applied until you choose Restore Original Wallpaper or switch wallpapers. Motion, rotation and cropping may need manual setup.

[Website / 官网](https://clovebreath.github.io/BlackMenuBar/)

## Preferences · 偏好设置

Click the status icon to pause, open at login, limit the effect to the main display, or select English, Simplified Chinese or the system language. If upgrading from OldSchool, disable its login item and quit it first.

点击菜单栏图标即可暂停、设置登录启动、仅在主屏幕启用或切换中英文。从 OldSchool 升级前请先关闭旧版登录启动并退出。

![菜单](docs/zh-Hans.png)

## Wallpaper copies · 墙纸副本

The optional helper reads the current local image file, center-crops it to the display, and stores a static PNG in `~/Library/Application Support/BlackMenuBar/Wallpapers/`. It never samples the screen. Use a fixed local image and keep the menu bar visible. Restore the original before removing unused copies. Changing resolution or switching Spaces may require applying the helper again.

白字辅助只读取本地墙纸文件，居中裁切后将静态 PNG 保存在上述目录。请使用固定图片并保持菜单栏可见。恢复原图后可手动清理不用的副本。更换分辨率或切换桌面后可能需要重新应用。

## Build · 构建

Run `./scripts/build.sh` with Xcode Command Line Tools installed. The Universal app and ZIP are in `.build/`. Push a version tag such as `v2.0.1` to trigger the release workflow.
