# 升级 Flutter 项目依赖

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、执行流程](#jobs-toc-heading-2)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：11（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

在 Sourcetree 选中仓库，打开「自定义操作 → ⬆️ 升级 Flutter 项目依赖」。安装参数为 `$REPO --sourcetree`。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、执行流程</span><!-- jobs-toc:heading-end -->

1. 只检查所选目录自己的 `pubspec.yaml`。必须在 `dependencies.flutter.sdk` 声明 `flutter`。普通 Git 仓库、纯 Dart 工程或只在子目录包含 Flutter 的仓库直接跳过。
2. 符合条件时打开一个 Terminal 会话，复用工程绑定 FVM SDK，或复用当前可用的 Flutter。终端再次检查项目并显示所有适用依赖。
3. 查看绿色升级计划后直接回车执行。输入其它内容会重新提示，按 Ctrl+C 或结束输入会取消。各组日志独立分隔，末尾显示总结及退出码。支持颜色时，退出码 0 为绿色，非零为红色。终端关闭颜色时使用纯文本提示。

单独从终端执行时，传入工程绝对路径。脚本使用 macOS 自带 Ruby 解析 YAML，并调用随包的 Dart 和项目环境模块。工程有 `.java-version` 时，先通过随包的项目识别器验证根目录，再绑定已安装的 JDK。进入 Java 配置时，主版本输入按 `←` 返回 JDK 选择，执行确认可返回本机 JDK 选择或主版本输入。启动器从 `DependencyUpgrade/` 直接加载模块。

iOS／macOS 的 Xcode 工作区优先使用与工程同名的共享 Scheme，否则使用可唯一确定的共享 Scheme。无法确定时，该组报告原因并保留原锁文件。

<a id="🔚" href="#前言">点我回到首页</a>
