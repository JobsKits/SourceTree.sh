# `【MacOS@SourceTree】🫘打开终端运行Pod Install.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、运行方式](#jobs-toc-heading-2)
- [二、目录和依赖](#jobs-toc-heading-3)
- [三、执行流程](#jobs-toc-heading-4)
- [四、结果与风险](#jobs-toc-heading-5)
- [五、日志和常见问题](#jobs-toc-heading-6)
- [六、验证边界](#jobs-toc-heading-7)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：16（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

从 [**Sourcetree**](https://www.sourcetreeapp.com/) 打开 Terminal，并转交同库 [**CocoaPods**](https://cocoapods.org/) 安装入口。完整安装参数与边界见 [Pod Install README](<../【MacOS@SourceTree】🫘在Sourcetree中运行Pod Install.command/README.md>)。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

```shell
/bin/zsh './【MacOS@SourceTree】🫘打开终端运行Pod Install.command' '/项目目录'
```

Sourcetree 仓库动作参数为 `$REPO`。终端独立调用先显示自述并回车确认；Sourcetree 启动器无交互，新终端中的子入口仍显示自述并等待回车。`Ctrl+C` 取消后不安装。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、目录和依赖 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

只接受一个目标目录；无参数使用 `SOURCETREE_REPO_PATH`、`REPO` 或当前目录。文件参数取父目录；目录必须包含 `Podfile`。需要系统 `osascript` 及同库 Pod Install 子入口，转发前检查子入口的 `zsh -n` 语法。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、执行流程 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

通过 AppleScript 的 `argv` 和 `quoted form` 传递脚本与目录，支持中文、空格、引号及其它 shell 特殊字符；新终端调用 `/bin/zsh` 子入口，再输出安装退出码。默认安装为纯净模式的 `pod install --no-repo-update`。子入口自行检查 CocoaPods 健康状态。

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、结果与风险 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

启动器成功只表示已向 Terminal 提交命令，不能代表依赖安装成功。实际安装结果、退出码及失败原因在新终端与子入口日志中；安装会影响依赖、锁文件和 workspace。系统拒绝自动化权限时启动器返回失败。

交互终端中，绿色加粗的 `[OK]` 表示完成，黄色 `[SKIP]` 表示取消或部分跳过，红色 `[ERROR]` 表示失败。输入提示用红色显示。磁盘日志只保留纯文本。

如果项目在 `Podfile` 同级提供 `Scripts/ScriptsByPods/jobs_pod_output.rb/jobs_pod_output.rb`，终端也会标出子任务的成功、跳过与失败。下载时在同一行显示计时和旋转指示符，克隆进度从 `.` 到 `...` 循环。缺少该模块时沿用原始文本输出，保留本入口的结果标识。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">五、日志和常见问题 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

启动日志位于系统临时目录，文件名 `【MacOS@SourceTree】🫘打开终端运行Pod Install.log`；实际安装日志使用子入口文件名。找不到子入口时保留完整脚本库目录；缺少 Podfile 时传正确项目根目录；Terminal 拒绝启动时检查系统自动化授权。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

已通过 `zsh -n`，隔离检查目标/子入口校验和 AppleScript argv 转义。未实际打开 Terminal 或安装真实依赖。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
