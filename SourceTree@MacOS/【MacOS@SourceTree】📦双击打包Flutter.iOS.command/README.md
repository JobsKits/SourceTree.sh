# `【MacOS@SourceTree】📦双击打包Flutter.iOS.command`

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

> 当前总行数：38（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

这是 [**Sourcetree**](https://www.sourcetreeapp.com/) 的 [**Flutter**](https://flutter.dev/) 工程动作。对选定 Flutter 工程执行 `flutter build ipa`，输出 IPA 或明确提示只有 xcarchive。

自动获取公开 Flutter SDK 时，按当前网络出口选择已验证的路线。只有中国大陆出口优先使用可信大陆镜像。境外和地区未知时只测官方线路，慢速和失败重试也遵守地区限制。显式源、代理及空值保持原样。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

在 Sourcetree 已安装的动作中传入 `$REPO`。系统终端独立运行先打印脚本内置自述，按回车继续，按 `Ctrl+C` 取消；运行时不读取 README。Sourcetree 身份通过环境变量或父进程确认，非 TTY 本身不会绕过确认。

```shell
zsh "./【MacOS@SourceTree】📦双击打包Flutter.iOS.command" "<工程目录>"
```

`[工程路径] [--mode release|debug|profile] [--flavor 名称]`，默认 release。`HEARTBEAT_SECS` 默认 15，必须为正整数；`OPEN_AFTER_BUILD=0` 关闭自动打开。iOS 不接受 `--target`。

自述与确认阶段只输出到屏幕；确认后才初始化日志。非 Sourcetree 且没有交互输入时直接退出，不执行工程业务。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、执行前检查 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

需要对应 Flutter SDK 与可调用的 [**Xcode**](https://developer.apple.com/xcode/)；工程含 `ios/Podfile` 时要求 [**CocoaPods**](https://cocoapods.org/) 可用。签名、证书和导出配置需由工程预先准备。

路径支持中文、空格和拖拽外层引号。需要递归定位的工程动作会排除依赖、缓存和构建目录；多个工程候选时应直接指定目标。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、实际执行流程 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

前台管道保留失败退出码，后台只展示心跳，退出时停止心跳。IPA 位于工程 `build/ios/ipa/`；只有 `build/ios/archive/*.xcarchive` 时明确报告导出尚未完成；两者都不存在则返回失败。

```shell
xcodebuild -version
flutter pub get
flutter build ipa --release
# 可追加 --flavor 名称
```

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、风险与失败处理 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

会解析依赖并调用 Xcode 构建与签名。完整Xcode缺失时只打开一次Apple官方安装页面，已有但许可／组件未就绪时只打开一次对应应用并持续复检；不以CLT替代完整Xcode，不改全局xcode-select。实际Podfile才需要CocoaPods，健康pod直接复用，缺失时仅准备用户Ruby／Gem，不使用sudo或改系统Ruby。签名授权仍由本人完成。具体导出要求见 [Flutter 官方 iOS 发布说明](https://docs.flutter.dev/deployment/ios)。

健康SDK与工具直接复用；明确流程所需组件缺失或损坏时在终端内准备并复检，SourceTree动作本身不等待输入，必要准备转交独立Terminal并停止原进程。取消及失败保留原退出码，不继续工程业务。外部命令失败返回非零状态，后续业务停止。脚本及外部输出在受限输出窗口使用纯文本。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">五、日志与产物 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

执行日志位于系统临时目录，文件名为 `【MacOS@SourceTree】📦双击打包Flutter.iOS.log`。终端和 Sourcetree 都会打印实际日志位置。构建详情另写入同目录的 `.build.log` 文件。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

已用假 SDK / Xcode 验证 pub get 和 build 失败传播、选项错误提前拒绝、IPA / archive 路径检查和终止后心跳清理；未执行真实签名构建。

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

[**Homebrew**](https://brew.sh/) 安装路径由用户选择：已有可运行安装时复用；确实需要安装时先强提示，只有精确输入大写 `YES` 才选择系统标准目录，其它输入或直接回车选择当前用户的 `.local/homebrew`。`YES` 只表示选择路径，权限与密码由官方安装器实际处理；有管理员权限也可以选用户目录。选定路径失败立即停止，不自动切换；`Ctrl+C` / 输入结束取消整个任务。

Sourcetree 缺少必要SDK或安装工具时转交独立Terminal，保留目标及原参数；只有该终端处理安装路径和后续确认。健康环境维持原动作模式。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>


### <span id="jobs-toc-heading-9" data-jobs-toc="v2">SDK获取前网络检测</span><!-- jobs-toc:heading-end -->

原业务前先准备Flutter/Dart，平台打包前独立预缓存目标SDK；获取失败持续退避重试并重新检测来源与网络，Ctrl+C终止。显式源/代理包含空值保留，AUTO仅在获准公开等价制品及现有配置路线中选择；只注入当前SDK子进程，不写系统网络或Shell/Git配置。业务clean/pub/build保持原顺序且仅执行一次。
