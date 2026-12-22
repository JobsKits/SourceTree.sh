# `【MacOS@SourceTree】用终端打开.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、脚本用途](#jobs-toc-heading-2)
- [二、运行方式](#jobs-toc-heading-3)
  - [2.1、SourceTree 自定义动作](#jobs-toc-heading-4)
  - [2.2、终端独立运行](#jobs-toc-heading-5)
- [三、路径解析规则](#jobs-toc-heading-6)
- [四、风险说明](#jobs-toc-heading-7)
- [五、流程图](#jobs-toc-heading-8)
- [六、验证边界](#jobs-toc-heading-9)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：62（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

- 脚本定位：用于 [**SourceTree**](https://www.sourcetreeapp.com/) 自定义动作入口，打开 macOS `Terminal.app` 后让命令行直接进入当前仓库、文件所在目录或指定目录。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、脚本用途 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 本自述文件对应脚本：`【MacOS@SourceTree】用终端打开.command`。


- 推荐参数：在 [**SourceTree**](https://www.sourcetreeapp.com/) 自定义动作的参数栏填写 `"$REPO"`。
- 核心结果：脚本会打开终端窗口，并执行 `cd` 进入目标目录；如果传入文件，则进入文件所在目录。
- 安全边界：不提交、不推送、不删除、不修改 Git 索引或业务文件。
- 日志位置：系统临时目录中的 `【MacOS@SourceTree】用终端打开.log`。

| 项目 | 说明 |
|---|---|
| 脚本名称 | `【MacOS@SourceTree】用终端打开.command` |
| 主要入口 | [**SourceTree**](https://www.sourcetreeapp.com/) 自定义动作 |
| 推荐参数 | `"$REPO"` |
| 打开应用 | macOS `Terminal.app` |
| 终端位置 | 新窗口命令行直接进入目标目录 |
| 文件目标 | 自动打开所在目录 |
| 是否修改项目文件 | `否` |
| 是否修改 Git 状态 | `否` |
| 是否可能联网 | `否` |

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

### <span id="jobs-toc-heading-4" data-jobs-toc="v2">2.1、SourceTree 自定义动作 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 推荐配置如下：

  | 配置项 | 建议值 |
  |---|---|
  | 脚本 | `./【MacOS@SourceTree】用终端打开.command` |
  | 参数 | `"$REPO"` |
  | 输出 | 建议开启完整输出，方便排查路径来源 |

- 运行后脚本会把 `$REPO` 解析为物理目录路径，并打开 `Terminal.app` 新窗口执行 `cd` 到该目录。

### <span id="jobs-toc-heading-5" data-jobs-toc="v2">2.2、终端独立运行 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 进入脚本目录后执行：

  ```shell
  chmod +x './【MacOS@SourceTree】用终端打开.command'
  './【MacOS@SourceTree】用终端打开.command' '/path/to/target'
  ```

- 不传参数时，脚本会先展示内置自述，再让你拖入或输入目标路径；直接回车会使用当前工作目录。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">三、路径解析规则 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 优先级 | 来源 | 说明 |
|---|---|---|
| 1 | 命令行参数 | [**SourceTree**](https://www.sourcetreeapp.com/) 配置 `"$REPO"` 后会走这里 |
| 2 | 环境变量 `REPO` | 兼容其它脚本入口 |
| 3 | 终端输入 | 独立运行且没有参数时使用 |

- 输入目录时，终端会直接进入该目录。
- 输入文件时，终端会进入文件所在目录。
- 相对路径会按当前工作目录转换。
- `~/xxx` 会展开为当前用户家目录；拖入路径的 Shell 转义安全解码，不执行输入内容。
- 每次只接受一个路径参数，多个参数会停止；包含空格的路径请整体加引号。
- 日志保留路径原文，不把反斜杠解释为换行或制表符。
- 目标不存在时会停止，并在日志里输出无法解析的原始路径。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">四、风险说明 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 脚本不会执行 `git add`、`git commit`、`git push`、`rm`、`sudo` 等动作。
- 脚本会写入系统临时目录日志，用于排查 [**SourceTree**](https://www.sourcetreeapp.com/) 输出窗口关闭后的历史结果。
- 脚本使用 AppleScript 打开 `Terminal.app`，并执行 `builtin cd --` 到目标目录；如果系统自动化权限异常，日志会输出失败原因。

## <span id="jobs-toc-heading-8" data-jobs-toc="v2">五、流程图 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

```mermaid
graph TD
    A([开始]) --> B[展示脚本内置自述]
    B --> C{是否为 SourceTree 运行}
    C -->|是| D[跳过交互]
    C -->|否| E[等待回车确认]
    D --> F[解析目标路径]
    E --> F[解析目标路径]
    F --> G[转换为可打开目录]
    G --> H[使用 Terminal.app 打开]
    H --> I[输出结果和日志位置]
    I --> J([结束])
```

## <span id="jobs-toc-heading-9" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 已执行 macOS `zsh -n` 与隔离假命令回归，覆盖中文 / 空格 / 引号 / 反斜杠、家目录展开、参数唯一性、Sourcetree 无交互和终端确认拒绝。
- 未打开真实 Terminal.app 或写入真实系统剪贴板；AppleScript / pbcopy 在回归中由假命令接收并检查参数。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
