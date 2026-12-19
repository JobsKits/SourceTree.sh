# 🚀 一键配置 Flutter 项目

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、使用方式](#jobs-toc-heading-2)
- [二、只读检查与排错](#jobs-toc-heading-3)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

在 [**Sourcetree**](https://www.sourcetreeapp.com/) 的本地仓库列表中，右键单个 Flutter 仓库，选择「自定义操作 → 🚀 一键配置 Flutter 项目」。与 Finder 共用「Flutter 项目配置」窗口。配置完成后，如需选择设备和启动应用，再用相邻的[打开／运行 Flutter 项目](../【MacOS@SourceTree】🐦打开：运行Flutter项目.command/README.md)。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、使用方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 先在 Jobs 右键菜单管理面板安装 Flutter 开发辅助工具并启用「一键配置 Flutter 项目」。[菜单安装器](../【MacOS】安装SourceTree自定义菜单.command/README.md)将[仓库动作](./【MacOS@SourceTree】🚀一键配置Flutter项目.command)登记在运行入口前，参数为 `$REPO`。
- 只检查所选目录自身的 `pubspec.yaml`，要求普通文件、不超过 1 MiB 且存在 `dependencies.flutter.sdk` 值为 `flutter`。不递归搜索子工程，也不执行仓库自己的脚本。
- 由 macOS 定位已登记的 `com.jobs.JobsFlutterTools`，把完整工程路径作为一个 URL 参数交给 `project-setup`。窗口默认不选平台。勾选平台可预览，点「开始配置」并在窗口内确认后才会准备工具链和依赖。只打开窗口不会配置或运行项目。
- 配置过程中可能下载 SDK 及依赖、更新工程环境记录。进度、取消和结果以窗口内终端为准。动作返回成功只表示系统接受了打开请求。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、只读检查与排错 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

在本包目录执行下列命令，将参数换成目标 Flutter 工程的绝对路径。检查只输出宿主位置和请求 URL，不开窗口，也不改工程。去掉 `--check` 后，交互终端按回车继续，按 Ctrl+C 可取消。

```shell
./【MacOS@SourceTree】🚀一键配置Flutter项目.command "/目标目录/示例 Flutter 工程" --check
```

工程无效时检查根目录和 SDK 声明。找不到宿主、缺少窗口资源或功能停用时，在 Jobs 右键菜单管理面板重新勾选并安装。受理记录可在系统临时目录的 `JobsFlutterTools.log` 查看。已在 macOS 实点仓库右键菜单，核对窗口收到当前工程且停在「开始配置」前。实际 SDK 和依赖安装由用户在窗口内发起。[隔离回归](../Tests/InstallerMenuCompatibility.Tests.rb/README.md)覆盖菜单补项、特殊字符路径和无效目标。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
