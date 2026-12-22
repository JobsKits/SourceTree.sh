# `【MacOS@SourceTree】⚙️收集当前Flutter工程的依赖.command`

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

> 当前总行数：33（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

这是 [**Sourcetree**](https://www.sourcetreeapp.com/) 的 [**Flutter**](https://flutter.dev/) 工程动作。读取现有依赖解析，收集 Dart / Flutter 包源码、工程原生依赖和关键清单到桌面 Zip。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

在 Sourcetree 已安装的动作中传入 `$REPO`。系统终端独立运行先打印脚本内置自述，按回车继续，按 `Ctrl+C` 取消；运行时不读取 README。Sourcetree 身份通过环境变量或父进程确认，非 TTY 本身不会绕过确认。

```shell
zsh "./【MacOS@SourceTree】⚙️收集当前Flutter工程的依赖.command" "<工程目录>"
```

`[工程路径] [-s|--select] [--pub-get|--no-pub-get]`。默认所有入口都不执行 pub get；显式 `--pub-get` 在真实终端以键盘菜单确认刷新，按 Esc 跳过；跳过只取消该可选刷新并继续读取现有解析文件。Sourcetree 的 `--select`／`--pub-get` 保留原参数转交独立 Terminal，不扩大为全量收集。

自述与确认阶段只输出到屏幕；确认后才初始化日志。非 Sourcetree 且没有交互输入时直接退出，不执行工程业务。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、执行前检查 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

需要 macOS `ruby`、`rsync`、`ditto`；默认收集已有解析文件不检查或安装 Flutter SDK；两份 SDK 环境清单明确记录未执行核验，以随包声明和 package_config 为准，只有明确刷新成功才记录实际 Flutter 版本及 pub deps。使用 `--select` 或确认刷新时需要 [**fzf**](https://formulae.brew.sh/formula/fzf)，健康版本复用，缺失时在终端准备必要依赖并复检。只有明确执行 pub get 才准备工程 SDK；FVM 保留声明版本、来源和缓存，用影子项目安装，不改真实 `.fvmrc`／旧配置，不回退其它版本。

路径支持中文、空格和拖拽外层引号。需要递归定位的工程动作会排除依赖、缓存和构建目录；多个工程候选时应直接指定目标。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、实际执行流程 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

支持工程路径包含中文或空格，以及 Dart workspace 的上级 package_config。上级 workspace 解析文件和根 pubspec 也随包保留。包名、重复项、缺失依赖路径、非法 URI 都会明确失败；Ruby 解析 / rsync / ditto 失败不会伪报成功。相对 rootUri 按配置文件目录解析，不拼接未编码 file URI。Zip 使用时间戳和本次随机后缀，不覆盖旧包。native 中保存既有 symlink，不承诺可直接离线恢复整个工程。

```shell
# 默认只读取现有解析文件
# --pub-get 才允许 flutter pub get
# 解析 .dart_tool/package_config.json 并复制已解析包根目录
# 复制现有 Pods / SwiftPM / 锁文件 / Gradle 声明
ditto -c -k --sequesterRsrc --keepParent "<临时集合目录>" "<桌面Zip>"
```

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、风险与失败处理 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

默认只读工程；`--pub-get` 会写入依赖解析和锁文件。Zip 可能较大，且包含本地路径 / 锁文件 / Gradle 属性等工程信息，分享前核对内容。不会自动 pod install，也不复制整个 Gradle 缓存。

多选面板按 ↑／↓／Tab 导航，回车勾选／取消，空格仅确认已勾选对象；取消、空选、EOF 和错误不会隐式全选或生成归档。全选和清空是操作行，不写入包清单。Sourcetree 不发起输入等待；需交互或必要修复时转交独立 Terminal，无法安全确定目标时直接报错。外部命令失败返回非零状态，后续业务停止。脚本及外部输出在受限输出窗口使用纯文本。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">五、日志与产物 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

执行日志位于系统临时目录，文件名为 `【MacOS@SourceTree】⚙️收集当前Flutter工程的依赖.log`。终端和 Sourcetree 都会打印实际日志位置。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

已用隔离 package_config 与实际 Ruby / rsync / ditto 验证中文空格路径、相对 URI、依赖缺失和非法名称拒绝、复制 / 压缩失败停止与默认不执行 pub get。

已通过 `zsh -n` 静态语法检查。 入口已隔离验证非交互拒绝、确认前不创建日志、`NO_COLOR` 空值降级与业务失败退出码传播。隔离夹具验证没有运行真实 Flutter / Xcode 构建、安装、依赖清理或模拟器操作；真实工程的签名、网络和工具版本仍需按运行日志确认。

## <span id="jobs-toc-heading-8" data-jobs-toc="v2">七、流程图 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

```mermaid
flowchart TD
    A[展示内置自述] --> B{是否 Sourcetree 动作}
    B -->|是| C[无交互解析参数]
    B -->|否| D[终端回车确认]
    D --> C
    C --> E[定位目标与检查条件]
    E --> F{目标是否唯一且有效}
    F -->|否| G[报错并退出]
    F -->|是| H[顺序执行业务并记录日志]
    H --> I{命令是否成功}
    I -->|否| G
    I -->|是| J[输出结果与日志位置]
```

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>


### <span id="jobs-toc-heading-9" data-jobs-toc="v2">SDK获取前网络检测</span><!-- jobs-toc:heading-end -->

Flutter SDK源码、Dart首次补齐及平台制品获取前，先以目标版本/engine/架构的小Range正文核对来源与现有网络路线；显式源和代理（包含空值）保留。自动获取公开 Flutter SDK 时，按当前网络出口选择已验证的路线。只有中国大陆出口优先使用可信大陆镜像。境外和地区未知时只测官方线路，慢速和失败重试也遵守地区限制。AUTO 仅在中国大陆加入 CFUG 和上海交大的等价公开对象。配置仅传当前SDK子进程，不持久修改Shell、Git或系统代理。健康本地Dart缓存可直接复用；获取失败自动使路线缓存失效并持续退避重测，Ctrl+C结束。构建、运行及项目依赖业务不因SDK网络错误被整段重放。
