# `【MacOS】安装SourceTree自定义菜单.command`

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、运行方式](#jobs-toc-heading-2)
- [二、发送脚本库](#jobs-toc-heading-3)
- [三、菜单安装和回收](#jobs-toc-heading-4)
  - [双端界面实拍](#screenshots)
- [四、同步和重载](#jobs-toc-heading-6)
- [五、依赖、风险与日志](#jobs-toc-heading-7)
- [六、验证边界](#jobs-toc-heading-8)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 <font id=前言>前言</font></span><!-- jobs-toc:heading-end -->

> 当前总行数：82（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

先释放脚本库到 `~/SourceTree.command`，再维护 [**Sourcetree**](https://www.sourcetreeapp.com/) 的 `actions.plist`。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、运行方式 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

安装时按稳定脚本路径合并动作，应用 CocoaPods 组的固定标题，保留当前用户的其它标题、快捷键、显示设置及额外动作。覆盖前保存可恢复备份。

安装只使用当前用户可写的目录和配置，不需要管理员身份。普通账户或访客账户应直接运行，不使用 `sudo`；目录被系统限制写入时会按实际失败原因停止。

两台 Mac 均使用不带 `1` 的当前主入口；同目录的 `【MacOS】安装SourceTree自定义菜单1.command` 保留为旧版对照。菜单路径按本次源库和目标目录重新解析，模板中另一位用户的旧路径会迁移；Flutter 运行入口的旧 ASCII 冒号路径也会迁移到现有全角冒号路径。



复制诊断先同步收集，再逐行显示并写入日志；工具没有末尾换行时会补齐，不与后面的成功信息连行。真正的读取、归档、提取或清单生成错误继续显示并停止，不能用过滤错误文本的方式隐藏失败。正常输出示例：

```text
ℹ 跳过运行时 socket：<Git 元数据目录>/fsmonitor--daemon.ipc
✔ 已把 Git 元数据复制为目标库独立 .git。
ℹ 菜单运行库：<本次采用的运行库>
```

```shell
/bin/zsh './【MacOS】安装SourceTree自定义菜单.command'
```

需要可交互终端。先显示内置自述并等待回车，`Ctrl+C` 取消；不使用 `sudo`。此安装器不作为无交互 Sourcetree 动作挂载。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、发送脚本库 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 子模块副本处理 | 原写法 | 当前写法与结果 |
| --- | --- | --- |
| 清除旧工作树路径 | `git -C 暂存目录 config --local --unset core.worktree`，可能先进入失效路径而失败 | `git config --file 配置文件 --unset-all core.worktree`，直接清理暂存 `.git/config` 与已有的 `.git/config.worktree` |
| 确认独立副本 | 只检查 [**Git**](https://git-scm.com/) 命令退出码，清理失败被忽略 | 核对工作树根目录就是暂存目录；配置写入异常立即停止，Git 校验失败显示原始诊断 |

典型子模块配置 `core.worktree=../../../JobsCommand@SourceTree` 相对于原 Git 元数据目录解析；复制为独立 `.git` 后，这个相对位置已经改变。清理配置必须先于工作树校验，源库配置保持原样。路径解析规则见 [**Git**](https://git-scm.com/docs/git-config#Documentation/git-config.txt-coreworktree) 官方说明。

工作树和真实 Git 目录先由系统 `find` 生成 NUL 分隔的相对文件清单，按实际类型预排除 `fsmonitor--daemon.ipc` 等运行时 socket，再交给系统 `tar` 按清单复制。每个 socket 只显示清楚的中文跳过提示，避免归档器尝试读取其扩展属性。相同名字的普通文件仍会完整保留，文件内容、执行权限、符号链接、硬链接及扩展属性按归档恢复。不删除源 socket，不停止源监控器，不修改源 Git 配置。

1、目标提示显示完整的默认路径，直接回车使用 `~/SourceTree.command`。输入父目录时在其中创建 `SourceTree.command`。也可直接输入完整的 `SourceTree.command` 目录，或显式指定旧版同名 `JobsCommand@SourceTree` 自定义运行库路径。

2、目标已存在时只显示一次选择提示「直接回车保留现有库，或输入全大写 YES 后回车，备份并替换」。只有精确输入 `YES` 才覆盖，旧目录移到同级 `<目标目录名>.bak.年月日_时分秒.PID`，其他输入保留现有库。

菜单动作统一校验实际运行库中的普通、可执行脚本。运行库缺文件、权限不足或脚本链接到 JobsGenesis 备份库时，安装在预检阶段停止，保留现有菜单。修复运行库后重试，或按上一条确认备份替换运行库。

3、从已安装运行库启动且源目标相同时跳过复制。JobsGenesis 备份库、源目录的子目录或不合格的目标链接会被拒绝。路径按已有祖先目录解析，防止通过软链接造成递归复制。

4、复制前显示工作树与 Git 元数据的本地来源、暂存目标。普通 `.git/` 与子模块 `.git` 指针两种源布局均支持，工作树和元数据中的运行时 socket 在生成清单时排除。子 Git 的真实元数据复制为目标独立 `.git`，直接通过配置文件路径去掉暂存 `.git/config` 和已有 `.git/config.worktree` 中的全部 `core.worktree`；未设置此键属于正常情况，其它清理失败会停止。随后核对工作树根目录、HEAD 对象及只读 Git 状态；本次校验命令临时禁用 fsmonitor，避免在暂存副本启动监控器，源与目标配置均不因此修改。共享对象的 linked worktree 或使用非空 `objects/info/alternates` 的仓库会停止发送，不替换目标；先建立完整独立克隆再部署。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、菜单安装和回收 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

[🚀 一键配置 Flutter 项目](../【MacOS@SourceTree】🚀一键配置Flutter项目.command/README.md) 在运行入口前，使用 `$REPO` 打开 Finder 的配置窗口。旧模板缺项时按脚本路径补齐，已有自定义标题与快捷键沿用原设置。安装菜单本身不会启动配置。

安装菜单时会补齐 [⏬只拉取远程代码（终端）](../【MacOS@SourceTree】⏬只拉取远程代码.command/README.md) 动作，适用于没有推送权限的上游仓库。它打开独立终端执行，先抓取当前父仓的远程上游，抓取失败可空回车反复重试，非空输入或 Ctrl+C 取消；成功后进入安全预检与同步，再逐层按 gitlink 检出子模块，不提交、不推送；纯子仓 HEAD 漂移自动对齐。当前父仓本地内容须红字列明并精确输入 `YES` 才舍弃，子仓源码和暂存指针仍单独保护。目标平台缺少子提交时停止并显示仓库、来源及 SHA，不能用消费端提交或 push 解决。 Git 核验成功后输出真实待拉取数，并向运行中的 SourceTree 当前仓库发送清缓存刷新（`Cmd+R`）；自动化 / 辅助功能不可用时提示手动刷新，不删除账号、书签、自定义菜单或磁盘缓存。

安装菜单会补齐 [📥修复Git无法Push（终端）](../【MacOS@SourceTree】📥修复Git无法Push.command/README.md)，与 Commit／Fetch 修复相邻。动作参数为 `$REPO`，打开独立终端执行，不在 Sourcetree 输出窗口等待输入；缺项补齐、已有自定义标题保留。该动作只处理当前仓库的选定线路，先获取整合再普通推送，服务端提交号一致才成功。

安装菜单也会补齐 [📦打包生成HAP+APP文件（Flutter.ohos）](../【MacOS@SourceTree】📦双击打包Flutter.ohos.command/README.md)。[**Android**](https://developer.android.com) 打包产物为 APK / AAB，[**HarmonyOS**](https://developer.huawei.com/consumer/cn/harmonyos/) 入口同时生成 HAP 安装模块与 APP 发布包；该入口只处理已适配鸿蒙的 [**Flutter**](https://flutter.dev/) 工程，需要同时支持 `flutter build hap` 与 `flutter build app` 的 [适配 SDK](https://gitcode.com/CPF-Flutter/flutter_flutter) 和既有 `ohos/` 目录。安装菜单不会安装 SDK、迁移工程或生成签名配置。

脚本包没有 `actions.plist` 时从当前用户 Sourcetree 配置回收到所有等位包；两处都缺失则报错。已有配置时由 [**fzf**](https://formulae.brew.sh/formula/fzf) 选择：

| 方向 | 行为 |
| --- | --- |
| 脚本包 → Sourcetree | 按动作目标合并、补齐并归类。同步 CocoaPods 固定标题、鸿蒙双包默认标题及受管动作参数，保留其它用户标题、快捷键、显示设置及额外动作 |
| Sourcetree → 脚本包 | 将当前用户配置完整回收到等位包 |
| 取消 / Esc | 不覆盖菜单文件 |

安装方向使用 macOS 原生 Foundation 解档与重新归档，合并失败、重复目标或脚本校验失败会停止。旧 `~/JobsCommand@SourceTree`、旧 `MacOS/` 目录及旧终端 Pod Install 路径转换为现有入口。同路径匹配后将脚本目标、仓库参数及动作类型与脚本包对齐。已关联旧运行库或备份库的额外自定义动作按相对路径迁到运行库，保留其标题、快捷键和其它设置。默认指向 `~/SourceTree.command/SourceTree@MacOS`，指定其它发送目录后指向实际目标库。

菜单按稳定脚本路径连续排列成以下七组，标题修改不影响归类；额外动作保留原有相对顺序，排在受管动作之后。不增加可点击的分类占位项。下载配置和运行授权保留为独立脚本，安装时按脚本名从旧模板及当前菜单中排除，不再挂载。

每个标题以 emoji 开头。除 CocoaPods 固定标题和鸿蒙旧默认标题迁移外，已有图标和标题正文保留。缺少图标时 Android Studio 补 `🤖`、Trae 补 `🧠`、VSCode 补 `💻`，其它动作补 `🔧`。普通数字不算 emoji，现有 `3️⃣` 键帽图标仍保留；重复安装不叠加图标。

| 顺序 | 分类 | 组内顺序 |
| --- | --- | --- |
| 1 | 打开 | Typora → Xcode 递归 / 当前目录 → Android Studio 普通 / JDK → Trae 普通 / JDK → VSCode 普通 / JDK → 终端 → 一键配置 Flutter 项目 → Flutter 运行 → 远程仓库网页 |
| 2 | Git 与地址 | 获取远程地址 → 获取目标绝对地址 → 只拉取 → 逐层提交推送 → 本地回退 |
| 3 | 修复 | Git Commit 修复 → Git Fetch 修复 → Git Push 修复 → Flutter 中文路径修复 |
| 4 | Flutter 维护 | 项目体检 → 收集依赖 → 重新拉取依赖 → 升级 Flutter 项目依赖 → 自动化生产代码 |
| 5 | CocoaPods | `🫘Pod_Install@终端` → `🫘Pod_Install@Sourcetree` → `🫘Pod_Update@终端` → `🫘Pod_Update@Sourcetree` |
| 6 | 打包 | APK（Flutter.Android）→ iPA（Flutter.iOS）→ HAP+APP（Flutter.ohos）→ iPA（iOS 原生） |
| 7 | 工具 | edgetunnel 升级 → 魔法简历 |

体检菜单显示为 `🏥Flutter项目体检`，去掉标题末尾的 `.`；脚本文件名不变。模板提供 40 个仓库动作，下载配置、运行授权和菜单安装器不作为仓库动作挂载。

安装器按脚本路径补齐 iOS、Android 和鸿蒙三个新建模拟器动作，紧随 Flutter 运行入口。均传入 `$REPO`，在单个独立终端核对机型、系统和名称，保留用户标题。

安装脚本与模板登记四个 CocoaPods 仓库动作，均使用 `$REPO`，旧模板安装时补齐缺项。[终端 Pod Update](<../【MacOS@SourceTree】🫘打开终端运行Pod Update.command/README.md>) 打开独立 Terminal，显示更新范围后按回车执行。[Sourcetree 内 Pod Update](<../【MacOS@SourceTree】🫘在Sourcetree中运行Pod Update.command/README.md>) 由 Sourcetree 动作直接运行并显示完整输出。

`⏬只拉取远程代码（终端）` 同时登记在安装脚本与 `actions.plist` 模板中。即使旧模板尚未包含该动作，安装方向也会按稳定脚本路径补齐；目标为运行库中的同名可执行 `.command`，参数为 `$REPO`，仓库动作启用、文件动作关闭。默认不打开 Sourcetree 输出窗口，脚本负责启动独立 `Terminal.app` 承接交互；更新已有动作时仍保留用户的标题和窗口设置。终端启动失败或无法交互时停止，不能跳过 `YES` 门禁。

`📦打包生成HAP+APP文件（Flutter.ohos）` 同样同时登记在安装脚本与模板中，旧模板安装时按稳定脚本路径补齐并排入打包组。参数固定为 `$REPO --target all --mode release`，仓库动作启用、文件动作关闭，并启用独立输出窗口与完整输出；原默认标题 `📦双击打包Flutter.ohos` 自动改为双包名称，其它自取标题、快捷键和窗口设置继续保留。工具链与 HAP、APP 产物校验由打包入口负责。

[提交回退](<../【MacOS@SourceTree】♻️双击Git（识别子Git） 提交回退.command/README.md>) 保持仓库动作与 `$REPO` 参数，菜单不传选中的历史提交。当前分支的多远端快照不同时，脚本打开独立终端明确选择线路或历史提交，再执行 soft 回退；单线路仍以 upstream 为默认目标。更新同路径脚本后下次点击即读取新实现，菜单目标和用户标题沿用已有配置。

[🌐获取远程仓库地址](../【MacOS@SourceTree】🌐获取远程仓库地址.command/README.md) 与 [🌍打开远程仓库地址](../【MacOS@SourceTree】🌍打开远程仓库地址.command/README.md) 均使用 `$REPO` 仓库动作。打开动作同时登记在安装脚本与模板中，即使模板缺项也会补齐。单个去重 URL 直接复制 / 打开；多个 URL 由入口转交独立 Terminal 后使用 fzf 选择，Sourcetree 动作进程不等待输入。默认打开动作不另弹输出窗口、保留完整输出；更新已有项仍保留用户标题、快捷键和窗口设置，依赖自检由业务入口负责。

### <span id="screenshots">双端界面实拍</span>

「一键配置 Flutter 项目」与系统右键菜单共用配置窗口。下图是示例工程 `JobsFlutterDemo` 的实拍，macOS 已选中四个平台，Windows 使用预览模式。两端均未执行配置。

| macOS · Flutter 项目配置 | Windows · Flutter 项目配置 |
| --- | --- |
| [![macOS · Flutter 项目配置](../../官网/Screenshots/macOS/flutter-setup.png)](../../官网/Screenshots/macOS/flutter-setup.png) | [![Windows · Flutter 项目配置](../../官网/Screenshots/Windows/flutter-setup.png)](../../官网/Screenshots/Windows/flutter-setup.png) |

macOS 在「设置 → 自定义操作」载入 40 项，图中截取菜单名称列。Windows 在「选项 → 自定义操作」载入 32 项，窗口只显示部分列表。两端均未执行仓库命令。点击图片可查看原图。

| macOS · Sourcetree 自定义操作列表 | Windows · Sourcetree 自定义操作列表 |
| --- | --- |
| [![macOS · Sourcetree 自定义操作列表](../../官网/Screenshots/macOS/custom-actions.png)](../../官网/Screenshots/macOS/custom-actions.png) | [![Windows · Sourcetree 自定义操作列表](../../官网/Screenshots/Windows/custom-actions.png)](../../官网/Screenshots/Windows/custom-actions.png) |

## <span id="jobs-toc-heading-6" data-jobs-toc="v2">四、同步和重载 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

参与同步的等位包为当前库、`~/SourceTree.command` 运行库、JobsGenesis 中的 `JobsCommand@SourceTree` 备份库，以及本次发送的目标库。只同步实际存在的安装器目录。

写入用户配置前先静默预检菜单。预检失败时保留正在运行的 Sourcetree 和当前配置。预检通过后正常退出 Sourcetree，等它保存最新配置，再重新合并并报告一次实际运行库。退出失败则保留配置，最终合并失败时重新打开原应用。安装成功后重新打开并检查进程运行。应用原本未运行时保持关闭。每个目标覆盖前生成 `actions.plist.bak.年月日_时分秒.PID`；内容一致时跳过写入，复制失败时停止。

## <span id="jobs-toc-heading-7" data-jobs-toc="v2">五、依赖、风险与日志 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

需要系统 `find`、`tar`、健康 [**Git**](https://git-scm.com/)、`plutil`、`cmp`、`osascript`；只在选择同步方向时需要 fzf；已确认流程遇到缺失或损坏时，沿 Homebrew 链补齐并在当前会话复检，不升级其它软件。发送库会复制工作树，包括未提交内容；文件清单、tar 两端的读写或 Git 校验任一失败都会停止，清理本次临时目录并保留现有目标，不能将普通文件读取失败当作 socket 跳过。独立副本会复检 HEAD 和工作树状态；菜单安装可能正常重启 Sourcetree。不会创建提交、推送或切换用户仓库分支。

日志位于系统临时目录，文件名 `【MacOS】安装SourceTree自定义菜单.log`。必要 fzf 会在原终端流程中修复；Sourcetree 未退出时先结束正在进行的操作，再运行安装器。

出现“目标临时库 Git 元数据校验失败”时，先查看同时显示的 Git 原始错误与日志。应检查复制后 `core.worktree` 的真实绑定及同名脚本包是否完整。若仍出现 `Permission denied` 或 `dubious ownership`，按实际目标目录权限或仓库所有者排查；不使用 `sudo`、不关闭全局 Git 所有权检查。

日志中的“跳过运行时 socket”表示通信端点未进入复制清单，后续仍须完成 Git 校验才能替换目标。普通文件的 `Permission denied`、归档读取或提取失败仍属于错误；这些真实诊断会完整显示，不因输出规整而隐藏。

## <span id="jobs-toc-heading-8" data-jobs-toc="v2">六、验证边界 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

已通过 `zsh -n`、归档解档、菜单标题保留、重复目标拒绝和内容相同不误报失败的隔离验证。库发送与替换的失败路径在临时目录验证；未实际替换用户仓库或克隆目录。

安装器复制回归 使用临时 Unix socket 和真实临时 Git 仓库，覆盖独立 `.git/`、外置 gitdir 指针、同名普通文件、特殊字符路径、文件属性与链接保留、只读校验、成功替换前备份，以及普通文件不可读或提取失败时的失败传播和旧目标保护。测试不操作真实运行库或菜单。

菜单跨机兼容回归 使用不同临时用户目录和假可执行脚本，验证备份路径迁移、目标不完整时保留当前配置、备份目录与指向备份的脚本链接拒绝、用户设置保留、重装幂等，以及应用运行 / 未运行时报告只出现一次。复制回归另验证 socket 提示无原始 tar 噪声、诊断末尾缺换行时输出仍分行、临时清单回收。

本机含真实 fsmonitor socket 的源库也已在私有临时目录完成工作树和 Git 元数据复制；目标 HEAD 与源一致，独立工作树及只读状态可读取，源配置、索引、socket 和真实菜单未变。该检查没有整体替换实际运行库。

2026-11-29 已将本机 36 项菜单目标迁到 `~/SourceTree.command/SourceTree@MacOS/`。Sourcetree 正常退出时保存窗口，迁移前备份原归档，候选及写入后归档核对均只改变目标路径。应用重开后磁盘读回仍通过，36 项入口均可执行。旧 `~/JobsCommand@SourceTree` 工作树保留作回退。

远程地址动作的临时库验证覆盖缺项补齐、用户标题 / 快捷键 / 窗口设置及额外动作保留、仓库参数与动作类型校正、重复安装语义幂等、重复目标和不可执行脚本拒绝。

仅拉取动作的菜单合并已在临时运行库验证：模板动作按字段保留，现有配置与首次安装均能补齐缺少的动作；用户标题、快捷键、窗口设置和额外动作保留，仓库参数和动作类型校正，重复目标及不可执行脚本会拒绝安装。

鸿蒙动作的临时库检查覆盖缺项补齐、首次安装、用户字段和额外动作保留、重复安装幂等、重复目标与不可执行脚本拒绝。检查未改写真实用户菜单或执行真实打包。

Git 副本回归通过 37 项检查，覆盖普通仓库、真实吸收元数据的子模块、旧相对路径失效或误指现存目录、绝对路径、`config.worktree`、重复键、无提交仓库、共享对象拒绝及配置锁失败；同时核对源库配置、HEAD、索引和工作区不变，以及暂存目录移到最终位置后 `fsck` 成功。完整发送流程另通过新建目标、备份替换、失败保留目标并清理暂存三类隔离检查。非管理员新电脑仍需按实际工具和权限进行实机验收。


鸿蒙 Flutter 动作按稳定脚本路径维护，仅迁移旧默认标题，保留其它自取标题；参数固定为 `$REPO --target all --mode release`，一次生成 HAP 与 APP。模板、安装器默认登记和当前用户动作同义；不因更新此动作覆盖其它动作。

**终端配色保护：** 独立运行时，在支持完整保存与恢复配色的交互终端中临时使用黑底白字及统一强调色；正常结束、失败或可捕获中断后恢复进入前的配色，不修改终端全局偏好或 Shell 启动配置。不支持完整保护、无交互终端、`NO_COLOR`、既有纯文本模式和 Sourcetree 场景不切换配色，并沿用纯文本输出约定。强制终止（如 `kill -9`）无法由脚本自身保证恢复，请使用运行时显示的独立恢复入口。

用户目录安装Homebrew前先复用健康Git（含自定义来源）；系统Git只是占位器时先查实际CLT工具，缺失才打开一次Apple原生安装窗口并持续复检。许可与密码由本人处理；显式开发目录损坏、只读、非交互或取消时停止，不改全局xcode-select，也不在准备成功前写Homebrew目标。该公共函数的12项隔离场景含10项真实PTY，函数体一致性与每份源码语法分别核对，不代表真实安装已执行。

Homebrew 下载按当前公网出口选源。仅中国大陆出口优先测试清华和中科大镜像。境外和地区未知时只测官方线路，低速或失败重试也不访问大陆镜像。跳过更新且无需下载时不探测。保留用户显式源，不改全局配置。 交互终端的退出码零绿、非零红，日志为纯文本。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
