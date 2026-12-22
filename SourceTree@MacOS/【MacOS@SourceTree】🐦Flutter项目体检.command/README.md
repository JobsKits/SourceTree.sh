# `【MacOS@SourceTree】🐦Flutter项目体检.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、运行方式](#jobs-toc-heading-2)
- [二、执行前检查](#jobs-toc-heading-3)
- [三、实际执行流程](#jobs-toc-heading-4)
- [四、风险与失败处理](#jobs-toc-heading-5)
- [五、日志与产物](#jobs-toc-heading-6)
- [六、验证边界](#jobs-toc-heading-7)
- [七、流程图](#jobs-toc-heading-8)
  - [SDK获取前网络检测](#jobs-toc-heading-9)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：51（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

这是 [**Sourcetree**](https://www.sourcetreeapp.com/) 的 [**Flutter**](https://flutter.dev/) 工程动作。默认检查 Flutter 工具链健康状态，也可明确选择仅拉取依赖或清理后拉取依赖。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

在 Sourcetree 已安装的动作中传入 `$REPO`。系统终端独立运行先打印脚本内置自述，按回车继续，按 `Ctrl+C` 取消；运行时不读取 README。Sourcetree 身份通过环境变量或父进程确认，非 TTY 本身不会绕过确认。

```shell
zsh "./【MacOS@SourceTree】🐦Flutter项目体检.command" "<工程目录>"
```

参数为 `[--check|--help] [工程路径] [doctor|clean-get|pub-get]`，默认动作是 `doctor`。未知动作在操作工程前拒绝；路径中的引号、反斜杠、中文、空格和 `|` 保留原样。

| 入口 | 实际行为 | 工程写入 |
| --- | --- | --- |
| 默认 / `doctor` | `flutter doctor -v`；警告或错误返回非零 | 不主动改工程；SDK 自身可能准备缓存 |
| `--check` | 定位工程、SDK 并打印命令计划 | 不调用 SDK、不创建日志 |
| `pub-get` | `flutter pub get` | 依赖、锁定文件和工具状态 |
| `clean-get` | 终端精确输入 `YES` 后 clean，再 pub get | 清理缓存及生成目录，并写入依赖 |

```shell
zsh "./【MacOS@SourceTree】🐦Flutter项目体检.command" \
  --check \
  "<工程目录>"
```

`--help` 和 `--check` 均先显示内置自述，再直接完成只读流程，无须确认，不创建日志、不调用 SDK。普通入口在自述及确认阶段只输出屏幕；确认后才初始化日志。非 Sourcetree 且没有交互输入时直接退出。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、执行前检查 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

需要工程对应 Flutter SDK。工程需在 `pubspec.yaml` 的 `dependencies.flutter.sdk` 声明 `flutter`，支持常见块映射、单行 flow 映射、引号、注释和 UTF-8 BOM / CRLF；普通 Dart 包、嵌套伪声明和依赖声明中的 YAML 锚点不作为有效 Flutter 工程。

脚本从指定目录或文件所在目录开始向上查找，命中最近的 Flutter 工程就停止。`flutter.fonts` 中多个字体可分别声明 `family`，列表项及其子字段不参与依赖匹配。向上未命中时才搜索子目录，跳过 `.codex`、`.pub-cache`、`pub-cache`、构建目录和第三方目录。若找不到工程或找到多个，请直接指定目标工程目录。

先使用工程 `.fvm/flutter_sdk/bin/flutter`；声明 [**fvm**](https://fvm.app) 但对应本地 SDK 缺失时停止，提示人工完成 `fvm install / fvm use`，不会回退全局版本或隐式安装。没有固定 SDK 时使用当前 `PATH` 的真实 Flutter 路径。不会安装或升级 [**Homebrew**](https://brew.sh/)，不会修改 shell 配置。

```shell
zsh "./【MacOS@SourceTree】🐦Flutter项目体检.command" "<工程目录>" doctor
zsh "./【MacOS@SourceTree】🐦Flutter项目体检.command" "<工程目录>" clean-get
```

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、实际执行流程 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

选择 SDK 前先进入工程，避免读取启动目录的 FVM 配置。`doctor` 子进程优先从所选 SDK 的 `bin` 目录查找 Flutter 和 Dart，避免混用全局版本。目录含 `PATH` 分隔符时保留原搜索路径。系统和终端配置保持不变。

```shell
flutter doctor -v
# clean-get：flutter clean && flutter pub get
# pub-get：flutter pub get
```

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、风险与失败处理 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

`doctor` 检查外部命令退出码及诊断报告：Flutter 命令即使返回 `0`，报告 `[!]`、`[✗]`、`[x]` 或 “Doctor found issues” 时仍返回 `1`，避免把命令执行完成误报为环境健康。原命令的非零退出码原样传递。

Flutter 自身可能准备 SDK 缓存；另外两个显式动作会写入工程依赖或清理构建目录。`clean-get` 只允许在可交互终端精确输入大写 `YES` 后运行；Sourcetree / 非交互入口直接停止。

Sourcetree 不发起输入等待；无法安全确定目标或缺少必要条件时直接报错。外部命令失败返回非零状态，后续业务停止。脚本及外部输出在受限输出窗口使用纯文本。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">五、日志与产物 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

执行日志位于系统临时目录，文件名为 `【MacOS@SourceTree】🐦Flutter项目体检.log`。终端和 Sourcetree 都会打印实际日志位置。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

已用隔离假 SDK 验证默认诊断、显式依赖动作、clean-get 无交互拒绝、诊断有问题但命令返回 0、原始失败码传播、引号 / 反斜杠 / 空格 / 中文 / 竖线路径，以及块 / flow YAML、BOM / CRLF、注释、伪声明和锚点边界。

已通过 `zsh -n` 静态语法检查。入口已隔离验证非交互拒绝、确认前不创建日志、`NO_COLOR` 空值降级与业务失败退出码传播。含多组字体、本地包和示例的真实工程已通过 `--check`，并使用项目 FVM 执行 `doctor -v`。网络等诊断项以当次报告为准。未执行真实构建、安装、依赖清理或模拟器操作。

## <span id="jobs-toc-heading-8" data-jobs-toc="v2">七、流程图 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

```mermaid
flowchart TD
    A[展示内置自述] --> R{只读选项}
    R -->|help| U[显示用法后结束]
    R -->|check| E[定位目标与检查条件]
    R -->|无| B{是否 Sourcetree 动作}
    B -->|是| C[无交互解析参数]
    B -->|否| D[终端回车确认]
    D --> C
    C --> E
    E --> F{目标是否唯一且有效}
    F -->|否| G[报错并退出]
    F -->|是| Q{check 模式}
    Q -->|是| P[显示计划后结束]
    Q -->|否| H[顺序执行业务并记录日志]
    H --> I{命令是否成功}
    I -->|否| G
    I -->|是| J[输出结果与日志位置]
```

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>


### <span id="jobs-toc-heading-9" data-jobs-toc="v2">SDK获取前网络检测</span><!-- jobs-toc:heading-end -->

Flutter SDK源码、Dart首次补齐及平台制品获取前，先以目标版本/engine/架构的小Range正文核对来源与现有网络路线；显式源和代理（包含空值）保留。自动获取公开 Flutter SDK 时，按当前网络出口选择已验证的路线。只有中国大陆出口优先使用可信大陆镜像。境外和地区未知时只测官方线路，慢速和失败重试也遵守地区限制。AUTO 仅在中国大陆加入 CFUG 和上海交大的等价公开对象。配置仅传当前SDK子进程，不持久修改Shell、Git或系统代理。健康本地Dart缓存可直接复用；获取失败自动使路线缓存失效并持续退避重测，Ctrl+C结束。构建、运行及项目依赖业务不因SDK网络错误被整段重放。
