# `【MacOS@SourceTree】📘用Typora打开蓝皮书.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、运行方式](#jobs-toc-heading-2)
- [二、目标与依赖](#jobs-toc-heading-3)
- [三、打开与失败策略](#jobs-toc-heading-4)
- [四、文档目标](#jobs-toc-heading-5)
- [五、日志与风险](#jobs-toc-heading-6)
- [六、验证边界](#jobs-toc-heading-7)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：35（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

使用 [**Typora**](https://typora.io/) 打开传入目录的顶层 `README.md`，或明确传入的现有 `.md` 文件。

入口用于 [**Sourcetree**](https://www.sourcetreeapp.com/) 自定义动作，也支持终端独立运行；脚本自述写在源码里，不读取 README 作为运行说明。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- Sourcetree 动作使用本目录同名脚本，参数为 `"$REPO"`，整个路径作为一个参数传入。
- 在终端进入脚本目录后运行：

  ```shell
  './【MacOS@SourceTree】📘用Typora打开蓝皮书.command' '/path/to/project'
  ```

- 终端先打印内置自述，按回车确认，`Ctrl+C` 取消；真实 Sourcetree 父进程或相关环境变量被识别后无交互执行。
- 非 Sourcetree 且没有可交互输入时停止；相对脚本路径、无 TTY、`TERM=dumb` 都不会单独绕过确认。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、目标与依赖 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 项目 | 规则 |
|---|---|
| 目标来源 | 单个命令行参数优先，其次 `REPO`；终端无参数时使用当前目录 |
| Sourcetree 缺参数 | 停止，并提示配置 `"$REPO"` |
| 路径支持 | 中文、空格、配对外层引号、`~/`；多参数停止，避免错误拼接 |
| 目标类型 | 现有目录或 Markdown 文件 |
| CLI | `typora` 存在且 `--version` 成功才使用；损坏 CLI 回退 app |
| 应用候选 | 系统级 / 用户级 Typora |
| 系统命令 | macOS `open`；日志使用原生 Shell 和系统文本工具 |

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、打开与失败策略 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

1、完成目标校验，尝试健康 CLI。

2、CLI 缺失或健康检查失败时，检查本机已有 `.app`，按明确路径启动。真正启动失败保留命令退出码，不显示操作成功。

3、没有可用应用时打开官方下载页面，返回 `3` 表示目标尚未打开；网页启动失败则保留实际退出码。不自动下载、安装、升级或修改 shell 环境配置。

4、参数和目标校验失败返回 `2`，其它运行错误返回非零；Sourcetree 输出窗口可据此识别失败。

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、文档目标 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 目录参数映射为该目录的 `README.md`；不使用脚本目录或忽略传入的仓库路径。
- 文件参数必须是现有 `.md` 文件，扩展名不区分大小写。
- 缺少文档时直接报错，不创建空文档；缺少 Typora 时打开官网，不克隆软件仓库。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">五、日志与风险 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 日志位于系统临时目录，文件名为 `【MacOS@SourceTree】📘用Typora打开蓝皮书.log`；确认后初始化日志，记录自述摘要和业务输出；取消前不清空旧日志。
- Sourcetree、非彩色终端或设置 `NO_COLOR` 时输出纯文本；路径中的反斜杠按原文保留。
- 启动应用并写入临时日志；不改写项目文件或 Git 状态。
- 关闭输出窗口后仍可查看日志；应用启动接受请求不等于项目构建或运行成功。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 已执行真实 macOS `zsh -n` 和隔离假命令回归，覆盖路径校验、损坏 CLI 回退、启动失败、Sourcetree 无交互和终端确认拒绝。
- 回归没有安装软件、启动真实编辑器或改写用户业务项目；各应用 GUI 和实际项目加载仍由使用时确认。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
