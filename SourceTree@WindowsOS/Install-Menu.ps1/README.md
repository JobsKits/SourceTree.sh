# Install-Menu

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、调用与依赖](#jobs-toc-heading-2)
  - [双端界面实拍](#screenshots)
- [二、输出与失败](#jobs-toc-heading-4)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：21（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

Windows Sourcetree 菜单安装器；支持 Install / Restore / Preview，保留用户动作标题和未知配置，写前备份，恢复前复查当前状态。

首次补齐[一键配置 Flutter 项目](<../【WindowsOS@SourceTree】🚀一键配置Flutter项目.ps1/README.md>)时排在运行入口之前。再次安装保留自定标题与已有次序。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、调用与依赖 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

在本包目录执行，完整保留上级功能目录及源码：

```powershell
powershell.exe -NoProfile -File "./Install-Menu.ps1" -Mode Preview
```

使用目标平台已有的解释器和本文件声明的工具；无关工作目录不改变资源基准。源码、日志、取消和真实系统状态分别核对；不以语法通过代替真实安装、设备或菜单验收。

安装模式显示菜单数量与目标配置后，直接按回车写入，非空输入或 Ctrl+C 取消。恢复模式会覆盖或删除本轮安装写入的菜单配置，必须输入全大写 `YES`，区分大小写。

### <span id="screenshots">双端界面实拍</span>

「一键配置 Flutter 项目」与系统右键菜单共用配置窗口。下图是示例工程 `JobsFlutterDemo` 的实拍，macOS 已选中四个平台，Windows 使用预览模式。两端均未执行配置。

| macOS · Flutter 项目配置 | Windows · Flutter 项目配置 |
| --- | --- |
| [![macOS · Flutter 项目配置](../../官网/Screenshots/macOS/flutter-setup.png)](../../官网/Screenshots/macOS/flutter-setup.png) | [![Windows · Flutter 项目配置](../../官网/Screenshots/Windows/flutter-setup.png)](../../官网/Screenshots/Windows/flutter-setup.png) |

macOS 在「设置 → 自定义操作」载入 40 项，图中截取菜单名称列。Windows 在「选项 → 自定义操作」载入 32 项，窗口只显示部分列表。两端均未执行仓库命令。点击图片可查看原图。

| macOS · Sourcetree 自定义操作列表 | Windows · Sourcetree 自定义操作列表 |
| --- | --- |
| [![macOS · Sourcetree 自定义操作列表](../../官网/Screenshots/macOS/custom-actions.png)](../../官网/Screenshots/macOS/custom-actions.png) | [![Windows · Sourcetree 自定义操作列表](../../官网/Screenshots/Windows/custom-actions.png)](../../官网/Screenshots/Windows/custom-actions.png) |

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">二、输出与失败 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

机器数据和日志展示分开；保留原错误与取消退出码，失败不得继续下游。终端模式保留自述确认，后台和模块调用不增加阻塞。

[返回上级说明](../README.md)。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
