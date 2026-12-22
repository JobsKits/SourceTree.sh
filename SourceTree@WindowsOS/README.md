# Windows Sourcetree 脚本

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、运行与安装](#jobs-toc-heading-2)
  - [双端界面实拍](#screenshots)
- [二、功能对照](#jobs-toc-heading-4)
- [三、平台排除与差异](#jobs-toc-heading-5)
- [四、验证](#jobs-toc-heading-6)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：73（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

> 32 个原生 Windows 动作（按 `actions.json` 登记计，不含安装器）和一个菜单安装入口，使用 [**PowerShell**](https://learn.microsoft.com/powershell/) 5.1+。可双击各包 `.cmd` 或显式传入工程路径。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行与安装 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 双击 `Install-Menu.ps1/Install-Menu.cmd` 安装 [**Sourcetree**](https://www.sourcetreeapp.com/) 当前用户菜单。先退出 Sourcetree；安装保留已有标题和未知动作，写前保存精确备份，`-Mode Restore` 检测配置未变化后恢复。配置位置以 [Atlassian 官方说明](https://support.atlassian.com/sourcetree/kb/edit-sourcetree-configurations-without-opening-the-application-windows/) 为准。
- 菜单传入 `-SourceTree -Target "$REPO"`。需要交互的动作转交独立 PowerShell，终端内打印自述并回车确认；危险操作精确输入 `YES`。远程复制/打开只有一个地址时直接执行，多个地址才转终端用 fzf 选择。进程级 `-ExecutionPolicy Bypass` 不修改系统策略。
- CMD 入口关闭继承的延迟展开，保留路径和参数中的 `!`；企业组策略仍优先。
- 请完整携带 `SourceTree@WindowsOS/`；运行、体检等示例使用随包模块。「一键配置 Flutter 项目」直接打开本机已启用的 Jobs Flutter 右键扩展配置窗口。
- 日志在 `%TEMP%/JobsSourceTree-动作-时间-运行编号.log`，复用模块日志在 `%TEMP%/JobsSourceTree/logs/`；不会把日志放进项目。

### <span id="screenshots">双端界面实拍</span>

「一键配置 Flutter 项目」与系统右键菜单共用配置窗口。下图是示例工程 `JobsFlutterDemo` 的实拍，macOS 已选中四个平台，Windows 使用预览模式。两端均未执行配置。

| macOS · Flutter 项目配置 | Windows · Flutter 项目配置 |
| --- | --- |
| [![macOS · Flutter 项目配置](../官网/Screenshots/macOS/flutter-setup.png)](../官网/Screenshots/macOS/flutter-setup.png) | [![Windows · Flutter 项目配置](../官网/Screenshots/Windows/flutter-setup.png)](../官网/Screenshots/Windows/flutter-setup.png) |

macOS 在「设置 → 自定义操作」载入 40 项，图中截取菜单名称列。Windows 在「选项 → 自定义操作」载入 32 项，窗口只显示部分列表。两端均未执行仓库命令。点击图片可查看原图。

| macOS · Sourcetree 自定义操作列表 | Windows · Sourcetree 自定义操作列表 |
| --- | --- |
| [![macOS · Sourcetree 自定义操作列表](../官网/Screenshots/macOS/custom-actions.png)](../官网/Screenshots/macOS/custom-actions.png) | [![Windows · Sourcetree 自定义操作列表](../官网/Screenshots/Windows/custom-actions.png)](../官网/Screenshots/Windows/custom-actions.png) |

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">二、功能对照 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 原功能 | Windows 入口 | 用途 |
| --- | --- | --- |
| ⏬双击下载SourceTree效率脚本 | [运行脚本](<【WindowsOS@SourceTree】⏬双击下载SourceTree效率脚本.ps1/【WindowsOS@SourceTree】⏬双击下载SourceTree效率脚本.ps1>) | 克隆效率脚本到新目录，保留已有库 |
| ⏬只拉取远程代码 | [运行脚本](<【WindowsOS@SourceTree】⏬只拉取远程代码.ps1/【WindowsOS@SourceTree】⏬只拉取远程代码.ps1>) | 同步明确 upstream，再按父仓 gitlink 更新子模块 |
| ♻️修复Flutter项目中文路径 | [运行脚本](<【WindowsOS@SourceTree】♻️修复Flutter项目中文路径.ps1/【WindowsOS@SourceTree】♻️修复Flutter项目中文路径.ps1>) | 备份并修复自有 Dart package 指令中的 Unicode 编码 |
| ♻️双击Git（识别子Git） 提交回退 | [运行脚本](<【WindowsOS@SourceTree】♻️双击Git（识别子Git） 提交回退.ps1/【WindowsOS@SourceTree】♻️双击Git（识别子Git） 提交回退.ps1>) | soft 撤回未推送提交；hard 固定目标并确认 |
| ⚙️收集当前Flutter工程的依赖 | [运行脚本](<【WindowsOS@SourceTree】⚙️收集当前Flutter工程的依赖.ps1/【WindowsOS@SourceTree】⚙️收集当前Flutter工程的依赖.ps1>) | 按已解析依赖复制源码并输出独立归档 |
| ⚙️运行授权 | [运行脚本](<【WindowsOS@SourceTree】⚙️运行授权.ps1/【WindowsOS@SourceTree】⚙️运行授权.ps1>) | 仅对可信 Windows 脚本移除下载来源标记 |
| 同步edgetunnel代码后手动升级 | [运行脚本](<【WindowsOS@SourceTree】同步edgetunnel代码后手动升级.ps1/【WindowsOS@SourceTree】同步edgetunnel代码后手动升级.ps1>) | 按现有 Wrangler 配置检查身份并确认部署 |
| 用Android Studio打开 | [运行脚本](<【WindowsOS@SourceTree】用Android Studio打开.ps1/【WindowsOS@SourceTree】用Android Studio打开.ps1>) | 使用 Windows Android Studio 打开所选目录 |
| 用Android Studio打开openjdk64-17.0.16 | [运行脚本](<【WindowsOS@SourceTree】用Android Studio打开openjdk64-17.0.16.ps1/【WindowsOS@SourceTree】用Android Studio打开openjdk64-17.0.16.ps1>) | 仅给新 Android Studio 进程设置已安装 Java17 |
| 用Trae打开@openjdk64-17.0.16 | [运行脚本](<【WindowsOS@SourceTree】用Trae打开@openjdk64-17.0.16.ps1/【WindowsOS@SourceTree】用Trae打开@openjdk64-17.0.16.ps1>) | 仅给新 Trae 进程设置已安装 Java17 |
| 用Trea打开 | [运行脚本](<【WindowsOS@SourceTree】用Trea打开.ps1/【WindowsOS@SourceTree】用Trea打开.ps1>) | 使用 Windows Trae 打开所选目录 |
| 用VSCode打开 | [运行脚本](<【WindowsOS@SourceTree】用VSCode打开.ps1/【WindowsOS@SourceTree】用VSCode打开.ps1>) | 使用 Windows VS Code 打开所选目录 |
| 用VSCode打开@openjdk64-17.0.16 | [运行脚本](<【WindowsOS@SourceTree】用VSCode打开@openjdk64-17.0.16.ps1/【WindowsOS@SourceTree】用VSCode打开@openjdk64-17.0.16.ps1>) | 仅给新 VS Code 进程设置已安装 Java17 |
| 用终端打开 | [运行脚本](<【WindowsOS@SourceTree】用终端打开.ps1/【WindowsOS@SourceTree】用终端打开.ps1>) | 在所选目录打开 PowerShell |
| 获取目标绝对地址 | [运行脚本](<【WindowsOS@SourceTree】获取目标绝对地址.ps1/【WindowsOS@SourceTree】获取目标绝对地址.ps1>) | 输出并复制目标绝对地址 |
| 🌐获取远程仓库地址 | [运行脚本](<【WindowsOS@SourceTree】🌐获取远程仓库地址.ps1/【WindowsOS@SourceTree】🌐获取远程仓库地址.ps1>) | 单地址直接复制；多地址终端 fzf 选择后复制 |
| 🌍打开远程仓库地址 | [运行脚本](<【WindowsOS@SourceTree】🌍打开远程仓库地址.ps1/【WindowsOS@SourceTree】🌍打开远程仓库地址.ps1>) | 共用全部 fetch/push 候选，单地址直接打开，多地址终端 fzf 选择 |
| 🐦Flutter自动化生产代码 | [运行脚本](<【WindowsOS@SourceTree】🐦Flutter自动化生产代码.ps1/【WindowsOS@SourceTree】🐦Flutter自动化生产代码.ps1>) | 按工程配置执行 Flutter 代码生成 |
| 🐦Flutter重新拉取第三方依赖 | [运行脚本](<【WindowsOS@SourceTree】🐦Flutter重新拉取第三方依赖.ps1/【WindowsOS@SourceTree】🐦Flutter重新拉取第三方依赖.ps1>) | 使用工程 SDK 执行 flutter pub get |
| 🐦Flutter项目体检 | [运行脚本](<【WindowsOS@SourceTree】🐦Flutter项目体检.ps1/【WindowsOS@SourceTree】🐦Flutter项目体检.ps1>) | 检查工程同源 Flutter/Dart SDK 并执行 doctor |
| 🚀 一键配置 Flutter 项目 | [配置窗口](<【WindowsOS@SourceTree】🚀一键配置Flutter项目.ps1/README.md>) | 使用本机资源管理器已启用的 Flutter 项目配置，选择平台并查看进度 |
| 🐦打开：运行Flutter项目 | [运行脚本](<【WindowsOS@SourceTree】🐦打开：运行Flutter项目.ps1/【WindowsOS@SourceTree】🐦打开：运行Flutter项目.ps1>) | 选择 Android、Web 或 Windows 设备；Android 启动已有 / 缺失时初始化 |
| ➕新建 Android 模拟器 | [运行脚本](<【WindowsOS@SourceTree】➕新建Android模拟器.ps1/【WindowsOS@SourceTree】➕新建Android模拟器.ps1>) | 选择机型、系统和名称，确认创建并启动 Android 模拟器 |
| ➕新建 鸿蒙 模拟器 | [运行脚本](<【WindowsOS@SourceTree】➕新建鸿蒙模拟器.ps1/【WindowsOS@SourceTree】➕新建鸿蒙模拟器.ps1>) | 选择机型、系统和名称，确认创建并启动 鸿蒙 模拟器 |
| 📘用Typora打开蓝皮书 | [运行脚本](<【WindowsOS@SourceTree】📘用Typora打开蓝皮书.ps1/【WindowsOS@SourceTree】📘用Typora打开蓝皮书.ps1>) | 使用 Windows Typora 打开项目 README |
| 📥修复Git无法Commit | [运行脚本](<【WindowsOS@SourceTree】📥修复Git无法Commit.ps1/【WindowsOS@SourceTree】📥修复Git无法Commit.ps1>) | 检查 Git 元数据与锁，修复有自有记录的失效目录过滤器，并真实验证双向转换 |
| 📥修复Git无法Fetch | [运行脚本](<【WindowsOS@SourceTree】📥修复Git无法Fetch.ps1/【WindowsOS@SourceTree】📥修复Git无法Fetch.ps1>) | 分阶段 fetch、prune、pack-refs 并传播错误 |
| 📥修复Git无法Push | [运行脚本](<【WindowsOS@SourceTree】📥修复Git无法Push.ps1/【WindowsOS@SourceTree】📥修复Git无法Push.ps1>) | 当前仓库单线路诊断、安全整合、普通推送与服务端 OID 核验；平台限制分类停止 |
| 📦双击打包Flutter.android | [运行脚本](<【WindowsOS@SourceTree】📦双击打包Flutter.android.ps1/【WindowsOS@SourceTree】📦双击打包Flutter.android.ps1>) | 使用工程 SDK 构建 Android APK 和 AAB |
| 📦双击打包Flutter.ohos | [运行脚本](<【WindowsOS@SourceTree】📦双击打包Flutter.ohos.ps1/【WindowsOS@SourceTree】📦双击打包Flutter.ohos.ps1>) | 使用已有鸿蒙适配 SDK 一次同时构建 HAP 和 APP，核验两种产物 |
| 🚀逐层空白提交并Push | [运行脚本](<【WindowsOS@SourceTree】🚀逐层空白提交并Push.ps1/【WindowsOS@SourceTree】🚀逐层空白提交并Push.ps1>) | 子仓先于父仓，以已有本地分支同步明确远端分支 |
| 🪄配置并运行Magic Resume | [运行脚本](<【WindowsOS@SourceTree】🪄配置并运行Magic Resume.ps1/【WindowsOS@SourceTree】🪄配置并运行Magic Resume.ps1>) | 复用或克隆官方仓库并在当前窗口运行开发服务 |

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">三、平台排除与差异 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 不创建 iOS 模拟器、Xcode 打开、Flutter iOS / IPA 打包、两类 Pod Install 的 Windows 入口。[Flutter 官方平台要求](https://docs.flutter.dev/platform-integration)明确 iOS 开发限 macOS。对应 6 个 Mac 动作仍在 `../SourceTree@MacOS/`。
- 运行授权使用 `Unblock-File` 去除选定可信脚本下载标记，不执行 chmod、不全局修改执行策略。
- Magic Resume 复用官方同级仓或安全新克隆，检查 Node/pnpm，在当前终端运行 3000 端口开发服务，`Ctrl+C` 停止；端口已占用时停止，不终止现有进程。Windows 入口不接管 macOS 后台 PID。
- edgetunnel 使用工程现有 Wrangler 配置；先校验登录，部署需 `YES`，不自动创建账户或 KV。请先在工程配置实际绑定。
- Git Commit 修复检查对象连通性、残留锁、子模块状态与暂存预检；仅在无在途 Git/Sourcetree 进程、排他打开锁成功且 `YES` 后归档锁。工作树绑定、gitlink 形态冲突保留现场并提示处理。Fetch 先 fetch/prune，仍有引用冲突经确认再 pack-refs；不清空引用目录或凭据。
- SourceTree 的只拉取动作保留其固定 gitlink 策略，子模块可能为 detached HEAD；这与 Gits 下载配置脚本的分支最新策略不同。已有子仓独有提交或源码修改停止；本仓 tracked 修改可逐项展示后 YES 舍弃，未跟踪和忽略文件不删除。更新并非跨仓事务，后层失败保留已经成功更新的父层供审阅。
- 逐层 Push 只用已有本地分支，各仓显式映射远端目标（`remote.<name>.jobsPushBranch` 本仓覆盖；Gitee 默认 `gitee`），先 fetch 全部线路，再暂存/提交/整合/推送同一最终 HEAD。检查点存实际 Git 目录，失败后选择续跑或从头，续跑核对原分支、HEAD、配置指纹与已完成仓远端真值，中途失败复用当前仓已生成的提交。不同或多个 `pushurl` 在提交前停止，避免验证错线路。不创建额外本地分支、不强推；OC 独立快照仓停止。
- 远程地址动作枚举所有 remote 的全部 fetch/push URL，按原值去重，状态与 fzf 脱敏、复制保留原值。打开支持 HTTP(S)、SSH/scp、原生 Git 转网页；非标准 SSH/Git 端口拒绝猜测，本地/危险协议停止。只有缺少健康工具时才检查 WinGet，在终端确认后用户范围安装/修复一次并复检；详见[复制说明](./【WindowsOS@SourceTree】🌐获取远程仓库地址.ps1/README.md)与[打开说明](./【WindowsOS@SourceTree】🌍打开远程仓库地址.ps1/README.md)。
- Flutter 使用工程 `.fvm/flutter_sdk`；已锁版本却缺 SDK 时停止，不静默换成全局工具。鸿蒙必须有适配 SDK 和 `ohos/`。
  - 鸿蒙打包固定同时执行 `flutter build hap` 与 `flutter build app`，不弹类型菜单，`OHOS_BUILD_TARGET` 不能缩减产物；`BUILD_MODE` 默认 release，支持 debug/profile。先核验两类 SDK 能力，任一命令失败或任一类没有非空产物均失败；日志保留两种构建输出。签名沿用工程现有配置，不安装设备、不发布；缓存与未签名产物单独标记。

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">四、验证 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

PowerShell Parser 检查全部入口和模块；隔离测试使用临时 Git 工作树和本地 bare remote，检查 Unicode 路径、import 备份、soft 回退、双远端同 HEAD 与本地分支集合。

当前作者环境为 macOS：未在 Windows 实机验收双击、菜单界面、IDE/浏览器启动和 SDK 构建；未对真实项目执行构建、部署、提交或推送。



<!-- JOBS_TERMINAL_STYLE_V1:BEGIN -->

> Windows 终端配色保护：支持完整颜色查询的交互控制台会先保存当前会话默认前景、背景与16色色表，再临时使用黑底白字和统一强调色；正常结束、业务失败及可捕获中断后恢复。用户运行中自行改动的颜色保留并提示，不修改用户主题、共享 Profile、注册表或全局策略。快照不包含进入前任意叠加的临时文字样式。非控制台、重定向、`NO_COLOR`、Sourcetree 及无法可靠保存／恢复颜色的环境保持原状态或降级为纯文本。

配置窗口的 CMD 仅转交同名脚本，不修改终端配色。

> 其它 `.cmd`／`.bat` 入口内嵌完整会话守护：黑底白字及强调色保护就绪或明确降级后才开始业务，全部退出路径同步等待恢复回执；同时核对父进程身份。原 PowerShell／Python 启动命令和业务参数不经过再次解析，保护初始化后恢复进入时的延迟扩展模式，原业务自己的 `setlocal` 保留；嵌套 PowerShell 复用同一会话保护。守护脚本只写入本轮系统临时目录，成功恢复后清理控制文件。

> 强制结束进程或终端崩溃无法保证自动恢复。恢复失败时保留并提示本轮 `%TEMP%\JobsTerminalStyle-<PID>-*.ps1` 恢复脚本，需在原控制台核对后运行；不要通过重置用户配置恢复。`-ExecutionPolicy Bypass` 如被入口使用，仅作用于本次子进程，不持久修改策略。

> 验证范围：已完成 PowerShell 语法、参数／退出与隔离生命周期核验；Windows 原生控制台的显示、按键与 `Ctrl+C` 实机验证尚未完成。

<!-- JOBS_TERMINAL_STYLE_V1:END -->

Flutter 依赖拉取在已确认的动作中复用随包项目 SDK 准备器，缺少精确绑定版本时只准备该版本并复检；不修改项目 FVM 绑定，不转用其它 SDK，不进入代码生成或获取 Protobuf 工具。只读体检仍只报告现状。该调用链已用假 SDK 提供器和假工具验证；目标 Windows 原生运行仍待验。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
