# `【MacOS@SourceTree】🫘在Sourcetree中运行Pod Update.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、运行范围与确认](#jobs-toc-heading-2)
- [二、依赖与日志](#jobs-toc-heading-3)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：10（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

在 Sourcetree 仓库右键菜单选择「🫘Pod_Update@Sourcetree」，立即对 `$REPO` 指定目录运行 `pod update`。进度与结果在 Sourcetree 的动作窗口显示。入口不弹出 Terminal，也不等待输入。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行范围与确认 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

仓库动作必须传入一个目录，且该目录包含 `Podfile`。CocoaPods 按该文件的版本约束重新解析全部依赖，可能更新 `Pods`、`Podfile.lock` 和 Xcode 工作区，也会按项目配置执行 Podfile 钩子。需要先确认再更新时，从菜单选择「🫘Pod_Update@终端」。

也可以从 Terminal 独立运行下列命令。显示自述后直接按回车开始更新。非空输入会重新提示，输入结束或 Ctrl+C 取消。

```shell
/bin/zsh './【MacOS@SourceTree】🫘在Sourcetree中运行Pod Update.command' '/项目目录'
```

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、依赖与日志 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

两个入口共用 [Pod Update 执行脚本](<../【MacOS%40SourceTree】🫘打开终端运行Pod Update.command/README.md>)。CocoaPods 子进程使用 UTF-8 环境完成版本检查和更新。每次执行的输出写入系统临时目录中独立的 `jobs-pod-update.log.*`，失败时返回 CocoaPods 的退出码。动作窗口和磁盘日志使用纯文本，完成显示 `[OK]`，有步骤跳过时显示 `[SKIP]`，失败显示 `[ERROR]`。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
