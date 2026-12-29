<p align="center">
  <img src="docs/images/icon.png" width="100" alt="ZoomPin 应用图标">
</p>
<h1 align="center">ZoomPin</h1>
<p align="center"><strong>轻量、低占用的 macOS 菜单栏截图与演示工具</strong></p>
<p align="center">截图、贴图、批注、实时放大，一键调用。工具栏按需加载，待机时不持续采集屏幕。</p>
<p align="center">
  <a href="https://github.com/Hwen-Yong/ZoomPin/releases/download/v0.1.2/ZoomPin-0.1.2-arm64.dmg"><strong>下载 DMG</strong></a> ·
  <a href="https://github.com/Hwen-Yong/ZoomPin/releases/latest">版本说明与校验文件</a> ·
  <a href="#默认快捷键">快捷键</a>
</p>
<p align="center">macOS 14 及以上 · Apple 芯片（M 系列）· 无需 Xcode</p>

<p align="center">
  <img src="docs/images/annotation.png" width="680" alt="截图选区内绘制实线、虚线和点线箭头，工具栏下方展开了线宽与线型面板">
</p>

## 安装

1. 下载 **ZoomPin-0.1.2-arm64.dmg**，双击打开，将 **ZoomPin.app** 拖入 **Applications（应用程序）**。
2. 推出磁盘映像，从「应用程序」启动 ZoomPin。点击屏幕顶部菜单栏的图标即可使用或打开设置。
3. 首次截图或缩放时，在「系统设置 → 隐私与安全性」中允许 ZoomPin 录制屏幕，按提示退出并重新打开。只在透明层上批注无需录屏权限。

> 此版本使用本地开发证书签名，未经 Apple 公证。macOS 可能阻止首次启动。请核对下载来源与校验值，再参阅 [Apple 的应用打开说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。无需关闭系统安全保护。

<details>
<summary>校验下载文件（可选）</summary>

将同一版本的 DMG 和 <code>SHA256SUMS.txt</code> 放入「下载」目录，再在终端执行下列命令。结果应为 <code>OK</code>。

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS.txt
```
</details>

## 截图与贴图

按 **⌥⌘1**，移动鼠标选中窗口，单击确认。也可以拖动框选，或在框选前按空格选中鼠标所在的整块屏幕。

<p align="center">
  <img src="docs/images/snap.png" width="680" alt="光标悬停时自动识别前方编辑器窗口并压暗周围区域">
</p>

- **复制或保存**　按回车或 ⌘C 复制，⌘S 保存 PNG。导出包含选区和批注，不包含工具栏或贴图阴影。
- **置顶对照**　按 ⌘P 贴图。也可以拖动选区右上角，或在选区内滚动、捏合，松手后按调整的大小贴图。
- **继续编辑**　拖动贴图可移动，滚动可缩放，右键展开工具栏继续批注。贴图显示大小不影响导出分辨率。双击可关闭单张贴图。

## 定格缩放与实时缩放

讲解某一帧时，按 **⌥⌘2** 定格画面。滚动或捏合可调整倍率，按住空格拖动平移。右键可隐藏或显示工具栏。

<p align="center">
  <img src="docs/images/zoom.png" width="640" alt="定格画面的工具栏显示 2.0 倍，鼠标悬停在 Live Zoom 实时缩放入口">
</p>

需要边讲边操作时，点击 **Live Zoom**，或直接按 **⌥⌘4**。放大画面跟随鼠标，仍可点击原应用。按住 **⌃ Control** 滚动调节倍率，按 Esc 退出。允许「辅助功能」权限后，ZoomPin 可拦截调倍率的滚动事件，避免下方应用同时滚动。

**截取放大画面**　实时缩放时按 **⌥⌘1**，画面会定格，鼠标不再带动画面移动。拖动框选或按空格选全屏。此时不吸附窗口，截图完成或按 Esc 取消后回到正常桌面。想保留当前倍率继续讲解，可在实时缩放时按 **⌥⌘2** 切换到定格缩放。

## 默认快捷键

| 快捷键 | 操作 |
| --- | --- |
| ⌥⌘1 | 区域截图或窗口截图 |
| ⌥⌘2 | 定格缩放 |
| ⌥⌘3 | 屏幕批注，底层视频可继续播放 |
| ⌥⌘4 | 开启或退出实时缩放 |
| ⌥⌘5 | 隐藏或显示全部贴图 |
| ⌥⌘6 | 关闭全部贴图，未保存的贴图会丢失 |

在截图、定格或批注画布中，数字 **1–6** 依次选择画笔、箭头、矩形、椭圆、荧光笔和文字。按 **⌘Z** 或 **Delete** 撤销，**H** 切换工具栏，**Esc** 退出。文字输入时按回车确认，Esc 取消输入。

<details>
<summary>自定义快捷键、倍率和批注样式</summary>

从菜单栏打开「设置…」。点击「设置」录制组合键，× 清除，↺ 恢复默认。实时调倍率只需录制辅助键。若快捷键与其他应用冲突，可从菜单栏直接启动相应功能。

<p align="center">
  <img src="docs/images/settings.png" width="420" alt="ZoomPin 设置页，含六组全局快捷键、实时缩放辅助键、初始倍率、工具、颜色和线宽">
</p>
</details>

## 隐私与存储

ZoomPin 在本机处理屏幕画面，不上传截图，不保存截图历史，也不把实时缩放画面录制成视频。设置保存在本机。需要长期保留的贴图请在关闭或退出前另存为 PNG。

## 从源码运行

仅开发需要安装 Swift 工具链及 macOS SDK。使用 Xcode Command Line Tools，在 Mac 图形登录会话的终端运行：

```sh
git clone https://github.com/Hwen-Yong/ZoomPin.git
cd ZoomPin
./test.sh
swift run ZoomPin
```

项目使用 AppKit、SwiftUI 和 ScreenCaptureKit，无第三方运行时依赖。测试使用合成画面，覆盖选区、批注、贴图、快捷键和窗口释放。

维护者的 `build.sh` 会验证指定的签名身份并生成 `dist/ZoomPin.app`。在其他 Mac 上自行打包前，请先用 `security find-identity -p codesigning` 查询自己的代码签名身份，并将脚本中的 `identity` 改为对应证书指纹。仓库不包含私钥。签名变化后可能需要重新授予屏幕录制权限。

## 致谢

交互设计参考 [Pinlume](https://github.com/pinlume/pinlume) 和 [ZoomIt for Mac](https://github.com/microsoft/Zoomit-Mac)。演示图使用合成画面。
