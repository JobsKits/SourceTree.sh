# `配置并运行 Magic Resume`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、适用场景](#jobs-toc-heading-2)
- [二、行为边界](#jobs-toc-heading-3)
  - [2.1、仓库识别](#jobs-toc-heading-4)
  - [2.2、环境和依赖](#jobs-toc-heading-5)
  - [2.3、后台服务](#jobs-toc-heading-6)
- [三、运行方式](#jobs-toc-heading-7)
  - [3.1、Sourcetree 自定义动作](#jobs-toc-heading-8)
  - [3.2、系统终端](#jobs-toc-heading-9)
- [四、执行流程](#jobs-toc-heading-10)
- [五、日志与停止服务](#jobs-toc-heading-11)
- [六、风险说明](#jobs-toc-heading-12)
- [七、常见问题](#jobs-toc-heading-13)
  - [7.1、为什么没有创建新的同级目录？](#jobs-toc-heading-14)
  - [7.2、为什么没有再次启动 pnpm dev？](#jobs-toc-heading-15)
  - [7.3、为什么提示 3000 端口被其它目录占用？](#jobs-toc-heading-16)
  - [7.4、关闭终端后页面是否还能访问？](#jobs-toc-heading-17)
- [八、预演与回归验证](#jobs-toc-heading-18)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：73（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

> 该脚本用于从 [**Sourcetree**](https://www.sourcetreeapp.com/) 一键校验、准备并运行 [**JOYCEQL/magic-resume**](https://github.com/JOYCEQL/magic-resume)。开发服务器会脱离终端在后台运行，关闭 Sourcetree 输出窗口或终端不会停止服务。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、适用场景 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 当前 Sourcetree 仓库就是 `JOYCEQL/magic-resume`：直接进入当前仓库配置并运行。
- 当前 Sourcetree 仓库不是目标仓库：先扫描当前仓库父目录下的全部平级文件夹，找到任意目录名但 remote 匹配的官方仓库就直接复用；全部找不到才创建空目录并克隆。
- 希望运行 `pnpm dev` 后立即关闭终端：脚本通过 `nohup`、断开标准输入并脱离 zsh 作业控制启动后台服务。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、行为边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

### <span id="jobs-toc-heading-4" data-jobs-toc="v2">2.1、仓库识别 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 支持 `https://github.com/JOYCEQL/magic-resume.git`、`git@github.com:JOYCEQL/magic-resume.git` 等常见 HTTPS / SSH remote 写法。
- 会检查仓库的全部 remote，不要求 remote 必须命名为 `origin`。
- 当前仓库不匹配时，先扫描父目录第一层的全部同级文件夹；候选目录名不限，但候选自身必须是 Git 仓库根目录，并且至少一个 remote 指向 `JOYCEQL/magic-resume`。
- 已有同级官方仓库时立即切换并复用，不创建任何新目录。只有全部同级目录均未命中时，才选择 `magic-resume`、`magic-resume-JOYCEQL` 等安全候选创建空目录。
- 只会复用 remote 正确的 Git 仓库或完全空的文件夹；不会覆盖、清空或改写已有非空目录。候选目录枚举失败时停止，不能把权限或读取错误当作空目录。
- 参数路径保留文件名中的反斜线和内部引号，仅去除完整成对外围引号、末尾换行并展开 `~/`。交互拖入的路径先按字面检查，只有该路径不存在时才尝试还原 shell 转义；输入结束时停止。

### <span id="jobs-toc-heading-5" data-jobs-toc="v2">2.2、环境和依赖 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 需要 macOS 自带的 `git`、`curl`、`lsof`、`nohup` 和 `open`；Git会做实际健康检查；缺失时在已确认终端流程准备原生CLT并复检，取消或确定阻塞不继续服务。
- 优先复用现有 [**Node.js**](https://nodejs.org) 与 [**pnpm**](https://pnpm.io/)；缺少 Node.js 时通过当前脚本内嵌的 [**Homebrew**](https://brew.sh/) 自检、必要安装和激活函数补齐，不依赖外置模块。终端中缺少管理器时，精确输入 `YES` 选择系统目录，其他输入选择用户目录；Sourcetree必要工具缺失时保留原路径和参数转交独立Terminal，原动作不继续安装项目依赖或启动服务；动作进程不读输入。
- pnpm必须与 `package.json` 的精确packageManager版本相符；缺失／不符时经Corepack准备，原完整版本与integrity字符串作为参数保留。Corepack缺失时只安装到本工具的用户目录，不覆盖系统npm全局目录。缺失／latest／不明确声明停止，不猜版本或改工程文件。Node/npm健康优先复用，修复后复检，任一取消或失败不进入服务器生命周期。
- 按 [官方快速开始](https://github.com/JOYCEQL/magic-resume#-quick-start) 安装依赖并启动 Vite；启动命令为 `pnpm dev --port 3000 --strictPort`，端口占用时失败，不自动漂移到其它端口。不自动执行 `git pull`、依赖升级、构建或部署。

### <span id="jobs-toc-heading-6" data-jobs-toc="v2">2.3、后台服务 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- `pnpm dev` 的标准输入会断开，输出写入系统临时目录中的 `【MacOS@SourceTree】🪄配置并运行Magic Resume-dev.log`。
- 3000 端口的实际监听进程 PID 写入系统临时目录中的 `【MacOS@SourceTree】🪄配置并运行Magic Resume-dev.pid`。
- 先核验 3000 端口的全部 IPv4 / IPv6 监听 PID，工作目录与 Vite dev 身份必须全部属于当前仓库；存在任何未知或其它仓库进程即停止。只有本脚本 PID 文件记录的当前仓库 Vite dev 通过全部身份检查后才直接复用。
- 如果 3000 端口属于当前仓库未托管的 Vite dev，脚本只向该监听进程发送普通 `TERM`，等端口释放后重新后台启动；不会使用强制结束信号。
- 进程必须是 Node.js，并通过当前仓库实际 Vite 入口执行独立的 `dev` / `serve` 子命令。`preview` / `build`、其它目录及无法确认的非标准启动命令会报错退出，避免误停进程或打开错误页面。
- 服务就绪后调用系统默认浏览器打开 `http://localhost:3000`，随后脚本退出，后台服务继续运行。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">三、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

### <span id="jobs-toc-heading-8" data-jobs-toc="v2">3.1、Sourcetree 自定义动作 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

1、打开 Sourcetree 的“偏好设置 → 自定义操作”。

2、脚本目标选择当前目录中的 `./【MacOS@SourceTree】🪄配置并运行Magic Resume.command`。

3、参数填写 `$REPO`，并开启完整输出，便于查看安装与启动状态。

4、在任意仓库中执行该自定义动作。Sourcetree 模式会打印内置自述，但不会等待键盘输入。

### <span id="jobs-toc-heading-9" data-jobs-toc="v2">3.2、系统终端 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 传入当前 Git 仓库：

  ```shell
  './【MacOS@SourceTree】🪄配置并运行Magic Resume.command' '/path/to/current-repository'
  ```

- 不传参数时，脚本优先识别当前目录；无法识别时提示拖入 Git 仓库目录。终端模式会先等待回车确认。

## <span id="jobs-toc-heading-10" data-jobs-toc="v2">四、执行流程 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

```mermaid
flowchart TD
  A[接收 REPO 参数或当前目录] --> B{remote 是否为 JOYCEQL/magic-resume}
  B -->|是| C[进入当前仓库]
  B -->|否| D[扫描父目录第一层的全部同级文件夹]
  D --> E{任意目录名下已有正确仓库}
  E -->|是| F[复用同级仓库]
  E -->|否| Q[选择并创建安全的空目录]
  Q --> G[克隆官方仓库]
  C --> H[检查 Node.js 与 pnpm]
  F --> H
  G --> H
  H --> I[pnpm install]
  I --> J{3000 端口状态}
  J -->|脚本已托管| K[复用后台服务]
  J -->|当前仓库前台 Vite| P[TERM 后后台重启]
  J -->|空闲| L[nohup 后台执行 pnpm dev]
  J -->|其它进程占用| M[报错退出]
  K --> N[确认 HTTP 可访问]
  P --> L
  L --> N
  N --> O[默认浏览器打开 localhost:3000]
```

## <span id="jobs-toc-heading-11" data-jobs-toc="v2">五、日志与停止服务 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 业务日志位于系统临时目录中的 `【MacOS@SourceTree】🪄配置并运行Magic Resume.log`。

- 开发服务器日志位于系统临时目录中的 `【MacOS@SourceTree】🪄配置并运行Magic Resume-dev.log`。

- 查看 PID：

  ```shell
  cat "$TMPDIR/【MacOS@SourceTree】🪄配置并运行Magic Resume-dev.pid"
  ```

- 停止由脚本启动的服务：

  ```shell
  kill "$(cat "$TMPDIR/【MacOS@SourceTree】🪄配置并运行Magic Resume-dev.pid")"
  ```

  执行 `kill` 前先使用 `ps -p PID -o command=` 核对进程，避免临时 PID 文件过期后误停其它进程。

## <span id="jobs-toc-heading-12" data-jobs-toc="v2">六、风险说明 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- `git clone` 只写入新建或已确认完全为空的同级目录；克隆失败时保留现场，不自动删除非空残留。
- `pnpm install` 会写入项目依赖目录，并可能在上游清单与锁文件不一致时更新锁文件；执行前先确认当前仓库状态。
- 后台服务不会随终端关闭自动结束，需要按 PID 主动停止，或通过 `lsof -nP -iTCP:3000 -sTCP:LISTEN` 找到监听进程后核对并停止。
- 为满足“终端可关闭”，当前仓库已有但未被 PID 文件标记为脚本托管的 Vite dev 会先收到 `TERM`，再由脚本后台重启；其它类型进程不会被自动停止。

## <span id="jobs-toc-heading-13" data-jobs-toc="v2">七、常见问题 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

### <span id="jobs-toc-heading-14" data-jobs-toc="v2">7.1、为什么没有创建新的同级目录？ <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

当前仓库已经是官方仓库，或父目录第一层的任意名称文件夹中已经存在 remote 正确的官方仓库时，不重复创建和克隆。

### <span id="jobs-toc-heading-15" data-jobs-toc="v2">7.2、为什么没有再次启动 `pnpm dev`？ <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

只有 3000 端口监听 PID 与脚本 PID 文件一致时才直接复用。当前仓库手工前台启动的 Vite 会被安全停止并转为后台运行，确保关闭终端后仍可访问。

### <span id="jobs-toc-heading-16" data-jobs-toc="v2">7.3、为什么提示 3000 端口被其它目录占用？ <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

脚本不会结束未知进程，也不会让 Vite 自动漂移到其它端口。先核对并处理占用者，再重新运行脚本。

### <span id="jobs-toc-heading-17" data-jobs-toc="v2">7.4、关闭终端后页面是否还能访问？ <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

能。由该脚本新启动的服务已经通过 `nohup` 脱离终端；只要后台进程没有被主动停止，`http://localhost:3000` 就会继续提供服务。

## <span id="jobs-toc-heading-18" data-jobs-toc="v2">八、预演与回归验证 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

- 设置 `JOBS_MAGIC_RESUME_DRY_RUN=1` 可预演。已有目标仓库时需要预先可用 Node.js / npm / pnpm，只展示依赖安装和启动计划；未命中目标仓库时只展示克隆计划后退出，不创建目录。
- 支持单个明确仓库路径，来源按参数、`SOURCETREE_REPO_PATH`、`REPO`、当前目录依次选择。显式错误路径会停止，不改用其它目录。
- 已通过 `zsh -n`、非交互门禁、路径字面值与交互转义、目录枚举失败、Git 健康检查、预演禁止安装及 Vite 监听进程身份拒绝的隔离验证；未启动真实用户服务。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

Homebrew 下载按当前公网出口选源。仅中国大陆出口优先测试清华和中科大镜像。境外和地区未知时只测官方线路，低速或失败重试也不访问大陆镜像。跳过更新且无需下载时不探测。保留用户显式源，不改全局配置。 交互终端的退出码零绿、非零红，日志为纯文本。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
