# 🚀 一键配置 [**Flutter**](https://flutter.dev/) 项目

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、使用方式](#jobs-toc-heading-2)
  - [双端界面实拍](#screenshots)
- [二、配置和失败处理](#jobs-toc-heading-4)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：16（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

在 [**Sourcetree**](https://www.sourcetreeapp.com/) 当前仓库的右键菜单选择「🚀 一键配置 Flutter 项目」。它打开与 [**Windows**](https://www.microsoft.com/windows/) 资源管理器相同的项目配置窗口，配置范围和进度由窗口管理。需要运行设备时另选「🐦打开：运行Flutter项目」。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、使用方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 先用 Jobs 右键菜单管理面板安装 Flutter 开发相关辅助工具并勾选「一键配置 Flutter 项目」。通过[菜单安装器](../Install-Menu.ps1/README.md)登记 Sourcetree 仓库动作，参数为 `-SourceTree -Target "$REPO"`。动作窗口不要求输入。
- Sourcetree 输出窗保持纯文本。独立配置窗口按自己的终端能力着色，支持时自述和成功信息为绿色，确认提示为红色粗体，链接为蓝色下划线。仅在转发菜单请求时隔离 Sourcetree 的禁色标记，保留用户和系统设置的禁色偏好。
- 也可双击[同名 CMD](<./【WindowsOS@SourceTree】🚀一键配置Flutter项目.cmd>)，输入本机工程绝对路径后按回车确认，按 Ctrl+C 取消。CMD 只对本次 [**Windows PowerShell**](https://learn.microsoft.com/powershell/scripting/windows-powershell/overview) 使用 `RemoteSigned`，不修改全局策略。
- [实施脚本](<./【WindowsOS@SourceTree】🚀一键配置Flutter项目.ps1>)通过[公共模块](../Scripts/SourceTree.psm1)核对根目录 `pubspec.yaml` 的 Flutter SDK 声明。只处理指定目录，不递归寻找子项目或使用父工程。

### <span id="screenshots">双端界面实拍</span>

「一键配置 Flutter 项目」与系统右键菜单共用配置窗口。下图是示例工程 `JobsFlutterDemo` 的实拍，macOS 已选中四个平台，Windows 使用预览模式。两端均未执行配置。

| macOS · Flutter 项目配置 | Windows · Flutter 项目配置 |
| --- | --- |
| [![macOS · Flutter 项目配置](../../官网/Screenshots/macOS/flutter-setup.png)](../../官网/Screenshots/macOS/flutter-setup.png) | [![Windows · Flutter 项目配置](../../官网/Screenshots/Windows/flutter-setup.png)](../../官网/Screenshots/Windows/flutter-setup.png) |

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">二、配置和失败处理 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

按当前用户已注册的 Jobs Flutter 扩展定位 `OpenCmd.ps1`，核对发布目录和 `menu-state.txt` 后传入 `project-setup`。目标无效、未安装、动作停用或安装不完整时返回失败。请核对工程根目录或使用管理面板更新对应功能。

Sourcetree 的成功状态只表示已转交请求。后续工具链和依赖下载、工程配置写入、取消与最终结果以配置窗口为准。派发日志在系统临时目录，文件名以 `JobsSourceTree-project-setup-` 开头。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
