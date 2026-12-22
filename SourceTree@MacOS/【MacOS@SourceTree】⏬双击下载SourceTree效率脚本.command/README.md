# `【MacOS@SourceTree】⏬双击下载SourceTree效率脚本.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、执行前检查](#jobs-toc-heading-2)
- [二、运行方式](#jobs-toc-heading-3)
- [三、下载和替换流程](#jobs-toc-heading-4)
- [四、风险和产物](#jobs-toc-heading-5)
- [五、日志和常见问题](#jobs-toc-heading-6)
- [六、验证边界](#jobs-toc-heading-7)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：18（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

从 [**JobsKits 脚本仓库**](https://github.com/JobsKits/SourceTree.sh) 下载 [**Sourcetree**](https://www.sourcetreeapp.com/) 效率脚本。下载、语法及结构校验完成后才替换下载检出目录，旧内容完整保存在同级备份。

这是下载配置用的独立脚本，通过双击或终端运行，不挂入 Sourcetree 自定义菜单。脚本文件与既有调用能力保留，菜单安装器会排除旧配置中的此动作。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、执行前检查 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

运行环境为 [**macOS**](https://www.apple.com/macos/) 与系统 `/bin/zsh`，需要健康 [**Git**](https://git-scm.com/)。不使用 `sudo`；目标下载检出目录必须是普通目录，符号链接和文件占用会停止。无需 Homebrew，也不改 shell 配置。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

```shell
/bin/zsh './【MacOS@SourceTree】⏬双击下载SourceTree效率脚本.command'
```

终端先展示内置自述并等待回车；`Ctrl+C` 取消。已有下载检出目录时必须再输入 `YES`，其它输入结束且不改目录。Sourcetree 模式无交互，仅允许目标尚不存在时首次安装；下载检出目录已存在时报告错误并提示改用终端。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、下载和替换流程 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

1、在当前用户家目录建立独立暂存目录，克隆官方仓库；网络失败保留现有下载检出目录。

2、检查总 `README.md`、各 `.command` 的配套 README 和 `zsh -n` 语法；跳过 Git、第三方及生成目录，仅为下载包中经校验的 `.command` 入口添加用户执行权限。

3、将旧下载检出目录完整移到带时间戳及随机后缀的同级备份，再写入已校验的新目录；写入失败恢复原目录。

4、仅清理本次生成的暂存目录。下载后不自动执行新脚本；菜单由库内安装入口维护。

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、风险和产物 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

Git 下载检出目标为 `~/JobsCommand@SourceTree`。菜单的独立运行库由安装器发布到 `~/SourceTree.command`。下载检出内容的备份名为 `JobsCommand@SourceTree.bak.年月日_时分秒.随机后缀`，包含旧脚本、README、隐藏文件及 Git 元数据。新下载内容可能替换尚未推送的自定义代码，只有确认 `YES` 后才替换；通过同级备份恢复旧版本。语法校验不能证明远端脚本业务正确，运行前仍应阅读各自 README。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">五、日志和常见问题 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

日志位于系统临时目录，文件名 `【MacOS@SourceTree】⏬双击下载SourceTree效率脚本.log`，确认前不写入。克隆失败检查网络、Git 和仓库访问；README 或语法缺失时停止替换；目标是符号链接时先使用真实独立目录。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

已通过 `zsh -n`；隔离夹具验证下载失败、无效包、已有目录门禁与替换失败保留旧目录。未实际下载并替换用户运行库。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
