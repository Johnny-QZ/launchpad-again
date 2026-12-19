<p align="center">
  <img src="Docs/Icon.png" width="112" alt="Launchpad Again">
</p>
<h1 align="center">如初启动台 · Launchpad Again</h1>
<p align="center">
  还记得那个应用放在哪一页吗？手指记得。<br>
  <em>Your fingers still remember where that app lives.</em>
</p>
<p align="center"><a href="#中文">中文</a> · <a href="#english">English</a></p>

<p align="center">
  <a href="https://github.com/Johnny-QZ/launchpad-again/releases/latest"><strong>下载最新版 · Download</strong></a> · Apple silicon · macOS 15+ · <a href="LICENSE">MIT</a>
</p>

![四指捏合、文件夹开合、跟手翻页和边缘拉扯演示 · Pinch, folders, interactive paging and edge resistance](Docs/Preview.gif)

<sub>使用模拟应用和手势演示，白点表示触点。 · Rendered with sample apps and simulated gestures. White dots show finger positions.</sub>

## 中文

有些应用，你可能一时想不起名字，却记得它在第二页右下角。

**如初启动台** 是一款用 Swift 和 AppKit 编写的 Mac 应用启动器。把常用应用摆在顺手的位置，四指捏合打开，滑到熟悉的那一页，点一下就走。松手前改变主意？往回滑就好。

### 试试这几个动作

- **翻到一半，停一下。** 触控板上手指停住，两页也跟着停住。松手时，滑动的距离和速度决定翻页还是归位。到了头，图标会轻轻跟着手指拉动。
- **把两个应用叠在一起。** 将一个图标拖到另一个上方，等它高亮后松开，即可建立文件夹。点名称改名，点空白处收起。拖到屏幕边缘稍停可以跨页整理。
- **直接打字。** 输入名称或拼音，例如输入 `beiwanglu` 查找「备忘录」。用方向键选中，回车打开。
- **用完就收起。** 按 Esc 逐层退出，或在启用手势后四指张开收起。启动台会在后台待命，不占用程序坞。

### 下载和使用

从 [Releases](https://github.com/Johnny-QZ/launchpad-again/releases/latest) 下载文件名以 `-arm64.zip` 结尾的压缩包。解压后把应用拖入「应用程序」，手动打开一次。中文环境下显示为「启动台」，英文环境下显示为「Launchpad Again」。如果该位置已有同名应用，请先确认来源，不要直接覆盖。

发布包使用本地临时签名，未经 Apple 公证。macOS 可能会阻止首次打开。也可以按下方步骤从源码构建。

### 从源码构建

需要 Apple 芯片 Mac、macOS 15 或更高版本，以及带有 Swift 编译器和 macOS SDK 的 Xcode 开发工具。打开终端，在项目目录执行以下命令。

```sh
./build.sh
```

将生成的 `Build/Launchpad Again.app` 拖入「应用程序」，手动打开一次。首次打开时会扫描本机的应用程序目录，建立新布局。**不会自动导入旧版系统启动台的排列。**

在 macOS 26 及以上版本，按 **Control + H** 显示或收起。右键点主页空白处，可设置四指捏合、登录时静默启动，或退出应用。在 macOS 15 上保留系统原有快捷键和手势，可从访达打开本应用。

### 数据和兼容性

- 布局保存在 `~/Library/Application Support/org.launchpadagain.launcher/`。记录中含有应用名称和路径，反馈问题时请避免上传该目录。
- 按住 Option 或长按图标进入整理模式。点叉号只从网格移除图标，磁盘上的应用会保留。
- 四指手势默认关闭，依赖非公开的触控板接口，系统更新后可能失效。使用时请避免与系统手势重复绑定。普通鼠标滚轮停滚约 0.16 秒视为松手。
- 应用提供简体中文和英文界面。这是独立开发的项目，与 Apple 无隶属关系。

## English

You may have forgotten an app’s name, but you still know it belongs in the bottom-right corner of page two.

**Launchpad Again** is a native Mac app launcher built with Swift and AppKit. Arrange your apps where you expect to find them, pinch to open the grid, and swipe to a familiar spot. Change your mind halfway through a swipe? Just slide back.

### Try it

- **Pause mid-swipe.** Keep your fingers on the trackpad and both pages hold their position. When you lift, distance and speed determine whether the page turns or settles back. At either end, the grid moves gently against your fingers.
- **Stack two apps.** Drag one icon over another and release when it highlights to create a folder. Click its title to rename it or click empty space to close it. Hold an icon near the screen edge to move between pages.
- **Start typing.** Search by name or pinyin. For example, `beiwanglu` finds 备忘录 on a Chinese-language Mac. Use the arrow keys to select a result and Return to open it.
- **Tuck it away.** Press Escape to back out one level at a time, or spread four fingers with gestures enabled. The launcher stays ready in the background without a Dock icon.

### Download and run

Download the `-arm64.zip` file from [Releases](https://github.com/Johnny-QZ/launchpad-again/releases/latest). Unzip it, drag the app to Applications, then open it once. Its display name is **Launchpad Again** in English and **启动台** in Chinese. If another app has the same name, check it before replacing anything.

The download is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. You can also build the app locally.

### Build from source

Use an Apple silicon Mac running macOS 15 or later with Xcode developer tools, including the Swift compiler and macOS SDK. Run this command from the project directory.

```sh
./build.sh
```

Drag `Build/Launchpad Again.app` to Applications and open it once. The first launch scans local application folders to create a fresh grid. **Your old system Launchpad layout is not imported automatically.**

On macOS 26 and later, use **Control + H** to toggle the grid. Right-click empty space on the main grid to configure four-finger pinch, start quietly at login, or quit. On macOS 15, the system keeps its shortcuts and gestures. Open the app from Finder instead.

### Data and compatibility

- Layouts stay in `~/Library/Application Support/org.launchpadagain.launcher/`. They contain app names and paths. Please keep this folder out of bug reports.
- Hold Option or long-press an icon to edit the grid. The × button removes the icon and leaves the app installed.
- Four-finger gestures are off by default. They rely on a private trackpad API that may change with macOS updates. Avoid assigning the same gesture in System Settings. A conventional mouse wheel counts as released after about 0.16 seconds of inactivity.
- The interface supports English and Simplified Chinese. This is an independent project unaffiliated with Apple.

## 测试 · Tests

```sh
./test.sh
./test.sh --render
```

测试使用模拟应用和布局。第二条命令需要已登录的 macOS 桌面环境，会在隐藏窗口中验证翻页、拖动、搜索和动画。生成的测试文件位于 `Build/`。

The tests use synthetic apps and layouts. The second command requires a logged-in macOS desktop and checks paging, drag and drop, search, and animations in a hidden window. Test outputs go to `Build/`.


## 许可与商标 · License and trademarks

本项目采用 [MIT 许可证](LICENSE)。这是独立的开源项目，未获 Apple 赞助或认可。Launchpad、Mac 和 macOS 是 Apple Inc. 的商标。

Released under the [MIT License](LICENSE). This independent project is not sponsored or endorsed by Apple. Launchpad, Mac and macOS are trademarks of Apple Inc.
