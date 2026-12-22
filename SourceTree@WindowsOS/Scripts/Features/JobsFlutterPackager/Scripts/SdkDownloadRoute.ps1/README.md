# SDK 下载前网络预检与当前任务选路

## 🔥 <span id="前言">前言</span>

> 当前总行数：22（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

该模块由同目录上级 SDK 获取助手载入，不单独执行安装，不修改系统代理、注册表、Shell 或 Git 配置。

## 一、<span id="下载源与代理选择">下载源与代理选择</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- 显式存储源、Pub 源和代理（包括空值）优先保留；SDK 选路不自动修改 Pub 源。
- 只有独立工具 `fvm` 和 `protoc_plugin` 的首次全局激活会探测 [pub.dev](https://pub.dev/) 的包元数据。只有明确为中国大陆时才同时探测 [CFUG](https://docs.flutter.dev/community/china)。两边可达时要求最新版和 SHA-256 对得上。仅为该子进程设置 `PUB_HOSTED_URL`，大陆双源可用时，连接中断后换源一次。已有工具锁、显式 Pub 源、项目 `pub get` 和业务锁文件保持原处理。
- 自动模式只在大陆比较官方与 CFUG 的同路径公开制品。已配置代理和直连分别处理。未知 engine、用户 fork、非空 realm 和自定义 engine override 不向公共镜像探测，读取真实小 Range 的 TLS、DNS、首字节、吞吐和字节证据，不以 HEAD 或错误页当成功。
- 仅公开且可切换的制品通过 [Cloudflare](https://www.cloudflare.com/cdn-cgi/trace) 查询出口地区，只使用地区码。可在本次进程设置 `JOBS_DOWNLOAD_REGION=CN`、`OVERSEAS` 或 `UNKNOWN`。仅明确为 `CN` 时优先使用 CFUG，并在复用大陆线路前复核地区。境外、港澳台和地区未知时只用官方源，慢速或失败也不探测和回退大陆站点。

## 二、<span id="测速、校验与失败重试">测速、校验与失败重试</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- 可自动选路的 SDK 下载先比较有效速率。curl 连续 20 秒低于 128 KiB/s 会切到其它已验证的可用线路。再次使用失败过的线路时尝试 HTTP/1.1，保留 1 B/s 停滞保护与续传校验。原生 BITS 和第三方工具只能依据预检与实际失败重新选择。
- 每候选最多 256 KiB、连接 2 秒、传输 6 秒，候选并行；当前任务按版本、engine、架构、源和代理配置缓存 300 秒，获取失败失效，实际下载失败的路线降权 120 秒，优先轮换其它仍在显式约束内的已验证候选，全部失败持续退避重测。
- Android 命令行工具和 Temurin 等没有已验证镜像的归档保留官方来源。已锁定 SHA-256 的 GitHub 发布 ZIP 可跳转到 GitHub 官方签名资源，下载后仍检查完整摘要。持续低速时只在可用通道间切换或改用 HTTP/1.1。
- 优先用官方相同对象样本或官方对象元数据（总长及 MD5／HTTP ETag）核验 CFUG。大陆出口且 Google 完全不可达时，允许已授权 CFUG 精确目标路径的 Range、总长、ETag 与制品结构自证，并明确“官方摘要未取得”；不冒称官方 hash 核验。完整归档仍按已取得的可信发布 SHA 或对象 MD5 验证。
- Windows 原生 SDK 的 PowerShell／BITS 通道按实际 WinINET 代理和绕过规则比较来源；PAC 无法有界解析时保留原通道并明确未测速。不把另一条 curl 代理路线冒称已套用到 BITS。
- 下载诊断及来源、版本、路由理由均脱敏；测试只使用假传输与临时元数据，不接触用户 SDK 或真实会话。
- 下载重试统一按本次异常链识别取消、权限及其它确定错误；Windows PowerShell 5.1 在前置取消之后遇到新的传输错误，仍应进入可取消的退避重试，不沿用此前取消的分类。

## 三、<span id="预缓存与运行时准备">预缓存与运行时准备</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- `precache --universal` 按当前 engine 的通用缓存、宿主工具与 Pub 配置检查就绪状态；健康缓存不强制联网，缺失时探测实际通用制品，不误用 Android 制品。对象元数据路径解析兼容 Windows PowerShell 5.1。

FVM 使用只读 `api context` 的生效 Git URL 和缓存位置，原始 JSON 不落盘／不写日志；支持时使用 `install --no-setup`，Git 与 Dart 自举分阶段。请求 channel 或 upgrade 时先用发布清单 `current_release` 解析所请求的新版本归档，并在相同子进程环境中预检原 Git 来源；不把已安装旧 SDK 的版本当升级目标。所有选择仅写入请求或子进程环境，取消后不会留下全局代理设置。

文本FVM启动器若通过PATH调用Flutter的`dart.bat`，会在FVM版本/API context/help首次元数据前单独准备该管理器实际SDK的Dart缓存；待安装项目SDK与管理器运行时分开。原生AOT FVM、固定独立Dart及健康缓存不强制调用PATH Flutter；取消时不会继续元数据查询。

## 四、<span id="终端配色与恢复">终端配色与恢复</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

<!-- JOBS_TERMINAL_STYLE_V1:BEGIN -->

> Windows 终端配色保护：支持完整颜色查询的交互控制台会先保存当前会话默认前景、背景与16色色表，再临时使用黑底白字和统一强调色；正常结束、业务失败及可捕获中断后恢复。用户运行中自行改动的颜色保留并提示，不修改用户主题、共享 Profile、注册表或全局策略。快照不包含进入前任意叠加的临时文字样式。非控制台、重定向、`NO_COLOR`、Sourcetree 及无法可靠保存／恢复颜色的环境保持原状态或降级为纯文本。

> 强制结束进程或终端崩溃无法保证自动恢复。恢复失败时保留并提示本轮 `%TEMP%\JobsTerminalStyle-<PID>-*.ps1` 恢复脚本，需在原控制台核对后运行；不要通过重置用户配置恢复。`-ExecutionPolicy Bypass` 如被入口使用，仅作用于本次子进程，不持久修改策略。

> 验证范围：已完成 PowerShell 语法、参数／退出与隔离生命周期核验；Windows 原生控制台的显示、按键与 `Ctrl+C` 实机验证尚未完成。

<!-- JOBS_TERMINAL_STYLE_V1:END -->

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
