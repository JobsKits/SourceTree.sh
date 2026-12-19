# 🚀 一键配置 Flutter 项目

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、使用方式](#jobs-toc-heading-2)
- [二、配置和失败处理](#jobs-toc-heading-3)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

在 Sourcetree 当前仓库的右键菜单选择「🚀 一键配置 Flutter 项目」。它打开与 Windows 资源管理器相同的项目配置窗口，配置范围和进度由窗口管理。需要运行设备时另选「🐦打开：运行Flutter项目」。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、使用方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 先用 Jobs 右键菜单管理面板安装 Flutter 开发相关辅助工具并勾选「一键配置 Flutter 项目」。通过[菜单安装器](../Install-Menu.ps1/README.md)登记 Sourcetree 仓库动作，参数为 `-SourceTree -Target "$REPO"`。动作窗口不要求输入。
- 也可双击[同名 CMD](<./【WindowsOS@SourceTree】🚀一键配置Flutter项目.cmd>)，输入本机工程绝对路径后按回车确认，按 Ctrl+C 取消。CMD 只对本次 Windows PowerShell 使用 `RemoteSigned`，不修改全局策略。
- [实施脚本](<./【WindowsOS@SourceTree】🚀一键配置Flutter项目.ps1>)通过[公共模块](../Scripts/SourceTree.psm1)核对根目录 `pubspec.yaml` 的 Flutter SDK 声明。只处理指定目录，不递归寻找子项目或使用父工程。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、配置和失败处理 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

按当前用户已注册的 Jobs Flutter 扩展定位 `OpenCmd.ps1`，核对发布目录和 `menu-state.txt` 后传入 `project-setup`。目标无效、未安装、动作停用或安装不完整时返回失败。请核对工程根目录或使用管理面板更新对应功能。

Sourcetree 的成功状态只表示已转交请求。后续工具链和依赖下载、工程配置写入、取消与最终结果以配置窗口为准。派发日志在系统临时目录，文件名以 `JobsSourceTree-project-setup-` 开头。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
