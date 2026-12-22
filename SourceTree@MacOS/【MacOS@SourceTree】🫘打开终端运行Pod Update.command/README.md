# `【MacOS@SourceTree】🫘打开终端运行Pod Update.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、运行与确认](#jobs-toc-heading-2)
- [二、依赖、日志和结果](#jobs-toc-heading-3)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：13（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

在目标项目中运行 `pod update`。CocoaPods 按 `Podfile` 的版本约束重新解析全部依赖，可能下载新版本并更新 `Pods`、`Podfile.lock` 和 Xcode 工作区。Podfile 钩子按项目配置执行。安装已有锁定版本时使用配套的 [Pod Install](<../【MacOS%40SourceTree】🫘打开终端运行Pod Install.command/README.md>)。[CocoaPods 官方说明](https://guides.cocoapods.org/using/pod-install-vs-update.html)

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行与确认</span><!-- jobs-toc:heading-end -->

- Sourcetree 仓库自定义动作选「🫘Pod_Update@终端」。动作把 `$REPO` 交给一个独立 Terminal 会话，启动器输出终端启动结果。
- 需要在 Sourcetree 内直接执行时，选择「🫘Pod_Update@Sourcetree」。进度和结果留在应用动作窗口。[Sourcetree 内运行说明](<../【MacOS%40SourceTree】🫘在Sourcetree中运行Pod Update.command/README.md>)。
- 也可以直接从 Terminal 运行以下命令。目录省略时依次使用 `SOURCETREE_REPO_PATH`、`REPO` 和当前目录。传入现有文件时使用其父目录。目标目录必须有 `Podfile`，只处理该目录。
- 终端显示项目目录后，直接按回车开始更新。非空输入会重新提示，输入结束或 Ctrl+C 取消。

```shell
/bin/zsh './【MacOS@SourceTree】🫘打开终端运行Pod Update.command' '/项目目录'
```

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、依赖、日志和结果</span><!-- jobs-toc:heading-end -->

终端需要已可用的 CocoaPods。脚本确认后在 UTF-8 环境中检查 `pod --version`，随后执行 `pod update`。CocoaPods 的输出同步写入系统临时目录下每次执行独有的 `jobs-pod-update.log.*`。实际更新结果和退出码在执行终端中显示。

交互终端中，绿色加粗的 `[OK]` 表示完成，黄色 `[SKIP]` 表示取消或部分跳过，红色 `[ERROR]` 表示失败。输入提示用红色显示。磁盘日志只保留纯文本。

如果项目在 `Podfile` 同级提供 `Scripts/ScriptsByPods/jobs_pod_output.rb/jobs_pod_output.rb`，终端也会标出子任务的成功、跳过与失败。下载时在同一行显示计时和旋转指示符，克隆进度从 `.` 到 `...` 循环。缺少该模块时沿用原始文本输出，保留本入口的结果标识。
