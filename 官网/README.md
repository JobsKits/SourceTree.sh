# SourceTree.sh · 官网

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、从源码到网站](#publish)
- [二、在本机预览](#preview)
  - [双端界面实拍](#screenshots)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：29（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

[访问官网](https://jobskits.github.io/SourceTree.sh/) · [产品说明](../README.md) · [查看发布进度](https://github.com/JobsKits/SourceTree.sh/actions/workflows/website-pages.yml)

把 Git 操作、工程启动和移动端构建放进 SourceTree 自定义菜单。按功能查找，再选择对应平台。

## 一、<span id="publish">从源码到网站</span> <a href="#前言">🔼</a> <a href="#🔚">🔽</a>

1. 在仓库 Settings → Pages 选择 GitHub Actions。只有推送到该仓库的 `main` 分支才自动发布。
2. 在 `官网/` 更新正文和目录链接。页面使用相对资源路径。添加静态文件时同时登记[属性](../.gitattributes)中的 `jobs-pages` 和[导出清单](../.github/Pages/Build.mjs)。Markdown 自述沿用仓库的 `jobs-markdown-toc` 过滤器，整文件暂存时处理目录，正文与清单不进入站点。
3. 推送 `main` 后，[工作流](../.github/workflows/website-pages.yml)从该次提交读取已登记的普通文件。先验收再发布，文件缺失、为空、仍是 LFS 指针或变为链接时构建失败。仅部署步骤有 Pages 写入权限。也可以在 Actions 选 `main` 手动运行。
4. 打开部署记录的站点地址，核对首页、搜索、版本或工具入口。桌面和窄屏分别切换语言，核对顶栏和正文分组同名同序，逐个点击并刷新确认标题可见。项目有子仓时，更新导航内容后再推送本仓。站点不读取本机工具配置。

## 二、<span id="preview">在本机预览</span> <a href="#前言">🔼</a> <a href="#🔚">🔽</a>

顶栏依次直达[界面实拍](./index.html#screenshots)、[功能目录](./index.html#tools)、[配置自定义动作](./index.html#guide)。[页面脚本](./app.js)在加载和切换语言后按正文标题同步导航，窄屏下链接另起一行。在[首页](./index.html)选择分类、输入关键词或按 `/` 搜索。13 张图标卡按功能组织。11 项提供双端入口，Xcode 和 iOS 模拟器仅列 MacOS。卡片用彩色图标区分功能。MacOS 和 WindowsOS 按钮默认显示底色，[苹果标志](https://thesvg.org/icon/apple)以内联 SVG 保存，离线可见。已发布的动作在新标签页打开脚本目录。新建 iOS 模拟器提供站内说明，在本地源码目录还能打开对应 README。顶栏主题默认跟随系统，也可固定为白天或黑夜。浏览器保存主题和语言偏好，无法识别的旧主题按跟随系统处理。

从 Git 仓库分出的三条路径分别指向同步、打开工程和生成安装包。切换分类可查看对应的操作路径。本地和在线访问都可拖动模型，或用左右键旋转、Home 复位。设备无法使用 WebGL 2 时显示静态预览。

顶栏始终可见。向下阅读时，当前组名停在顶栏下方，读完该组后随内容移出。右下角的箭头可立即跳到页首或页尾。到达一端时只显示另一个方向，整页可见时隐藏两键。[样式](./style.css)和[页面脚本](./app.js)按顶栏实际高度定位，滚动状态不写入浏览器存储。

在本地 Chrome 用 320 至 1440 像素宽度、键盘和模拟触控核对分组与首尾跳转。按 `frontend-design` 和 `impeccable` 复查截图，窄屏仅固定组名，给正文留出阅读空间。真机与线上版本需分别验证。

双击 [index.html](./index.html) 即可离线操作。也可在 Git 仓库根执行以下命令，再打开 [本机预览](http://127.0.0.1:8765/)。按 `Ctrl+C` 停止。

```shell
python3 -m http.server 8765 --bind 127.0.0.1 --directory "官网"
```

使用 [**Three.js**](https://threejs.org/) 0.180.0，模块和圆角几何体随站点本地提供，保留 [MIT 许可](./Vendor/LICENSE)。[页面交互](./app.js)与[三维场景](./Scene.js)分离。预览图取自本场景。修改场景后，在本目录执行以下命令并将 [离线脚本](./Scene.runtime.js) 一起提交。浏览器直接加载同一份普通脚本。

```shell
npm exec --yes --package=esbuild@0.28.2 -- esbuild Scene.js --bundle --alias:three=./Vendor/three.module.min.js --format=iife --target=es2020 --minify --legal-comments=inline --outfile=Scene.runtime.js
```

### <span id="screenshots">双端界面实拍</span>

打开[首页实拍区](./index.html#screenshots)，截图每 6 秒切换一次。可用缩略图、左右箭头、键盘方向键或横滑切换，点击图片查看原图。手动切换后暂停轮播，点击播放可继续。系统开启「减少动态效果」时默认暂停。运行实拍由 16 帧原始窗口截图组成，首张播放 8 秒。减少动态效果时使用静态图。

「一键配置 Flutter 项目」与系统右键菜单共用配置窗口。下表是启动前的 `JobsFlutterDemo`，macOS 已勾选四个平台，Windows 为预览模式。

[macOS 运行实拍](./Screenshots/macOS/flutter-running.webp)展示单独配置 Web 的过程。窗口计时从 6 秒走到 13 秒，进度从准备 Web SDK 进入解析 Pub 依赖。[静态图](./Screenshots/macOS/flutter-running.png)保留第 6 秒画面。Windows 运行中画面待实拍。

| macOS · Flutter 项目配置 | Windows · Flutter 项目配置 |
| --- | --- |
| [![macOS · Flutter 项目配置](./Screenshots/macOS/flutter-setup.png)](./Screenshots/macOS/flutter-setup.png) | [![Windows · Flutter 项目配置](./Screenshots/Windows/flutter-setup.png)](./Screenshots/Windows/flutter-setup.png) |

macOS 在「设置 → 自定义操作」载入 40 项，图中截取菜单名称列。Windows 在「选项 → 自定义操作」载入 32 项，窗口只显示部分列表。两端均未执行仓库命令。点击图片可查看原图。

| macOS · Sourcetree 自定义操作列表 | Windows · Sourcetree 自定义操作列表 |
| --- | --- |
| [![macOS · Sourcetree 自定义操作列表](./Screenshots/macOS/custom-actions.png)](./Screenshots/macOS/custom-actions.png) | [![Windows · Sourcetree 自定义操作列表](./Screenshots/Windows/custom-actions.png)](./Screenshots/Windows/custom-actions.png) |

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
