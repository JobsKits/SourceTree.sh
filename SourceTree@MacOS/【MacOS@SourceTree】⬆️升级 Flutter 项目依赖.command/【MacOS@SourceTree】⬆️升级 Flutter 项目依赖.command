#!/bin/zsh
# 脚本自述：
# - 检查 Sourcetree 选定的工程根目录，然后用工程 SDK 升级适用的依赖。
# - 通过检查后将交互和日志交给 Terminal，直接回车确认升级。
# - 升级可能写入依赖清单、锁文件和包缓存。

# 菜单只为当前 Apple Terminal 会话启用配色，保留指向文件和后台的输出约定。
jobs_st_prepare_color() {
  # 冷启动的 Terminal 会继承启动器的环境。只把菜单设置纯文本前的原值传给它。
  typeset -ga JOBS_ST_TERMINAL_ENV=(-u NO_COLOR -u FORCE_COLOR -u CLICOLOR -u ANSI_COLORS_DISABLED -u npm_config_color -u PLAIN_OUTPUT)
  local color_key
  for color_key in NO_COLOR FORCE_COLOR CLICOLOR ANSI_COLORS_DISABLED npm_config_color PLAIN_OUTPUT; do
    [[ ${parameters[$color_key]-} != *export* ]] || JOBS_ST_TERMINAL_ENV+=("$color_key=${(P)color_key}")
  done
  [[ $ZSH_EVAL_CONTEXT != *:file* && -t 0 && -t 1 && -n "${TERM:-}" && "$TERM" != dumb ]] || return 0
  [[ "${PLAIN_OUTPUT:-0}" != 1 && "${JOBS_PLAIN_OUTPUT:-0}" != 1 && "${IS_SOURCETREE_RUNTIME:-0}" != 1 ]] || return 0
  case "${JOBS_SOURCETREE_COLOR:-terminal}" in
    never) export NO_COLOR=1 ;;
    terminal)
      [[ "${TERM_PROGRAM:-}" == Apple_Terminal && "${NO_COLOR:-}" == 1 ]] || return 0
      /usr/bin/env | LC_ALL=C /usr/bin/grep -iE '^(SOURCETREE|SOURCE_TREE)' >/dev/null && return 0
      unset NO_COLOR
      ;;
  esac
}
jobs_st_prepare_color

# 先创建执行会话。激活失败或回复超时均不能再开一个窗口。
jobs_st_open_worker() {
  local worker_path="$1" detail="" rc=0
  detail="$(/usr/bin/env "${JOBS_ST_TERMINAL_ENV[@]}" /usr/bin/osascript - "$worker_path" 2>&1 <<'JOBS_TERMINAL_EVENT'
on run argv
  set launchCommand to quoted form of (item 1 of argv)
  tell application id "com.apple.Terminal"
    do script launchCommand
    try
      activate
    end try
  end tell
  return ""
end run
JOBS_TERMINAL_EVENT
  )" || rc=$?
  (( rc != 0 )) && [[ -f "$worker_path" ]] || return 0
  print -ru2 -- "🟡 Terminal 自动化退出码 $rc，$detail"
  [[ "$detail" != *'(-1712)'* ]] || return "$rc"
  print -ru2 -- '🔵 改用系统打开服务交给 Terminal。'
  /usr/bin/env "${JOBS_ST_TERMINAL_ENV[@]}" /usr/bin/open -b com.apple.Terminal "$worker_path"
}

# 参数逐一转义，转交端只负责开窗。执行端先领取一次性文件，再进入原确认流程。
jobs_st_run_terminal() {
  local label="$1" directory worker rc=0
  shift
  directory="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/JobsTerminal.XXXXXXXX")" || return $?
  worker="${directory:A}/Run.command"
  {
    print -r -- '#!/bin/zsh -f'
    printf '/bin/rm -- %q || exit 1\n' "$worker"
    printf '/bin/rmdir -- %q 2>/dev/null || :\n' "$directory"
    print -r -- '[[ -t 0 && -t 1 ]] || { print -u2 "需要在交互终端中运行。"; exit 1; }'
    printf '%q ' "$@"
    print -rl -- '' 'rc=$?'
    printf 'label=%q\n' "$label"
    cat <<'JOBS_TERMINAL_RESULT'
if [[ -n "${TERM:-}" && "$TERM" != dumb && "${PLAIN_OUTPUT:-0}" != 1 && "${JOBS_PLAIN_OUTPUT:-0}" != 1 &&
      "${JOBS_SOURCETREE_COLOR:-terminal}" != never &&
      ( ${+NO_COLOR} == 0 || ( "${JOBS_SOURCETREE_COLOR:-terminal}" == terminal && "${TERM_PROGRAM:-}" == Apple_Terminal && "${NO_COLOR:-}" == 1 ) ) ]]; then
  (( rc == 0 )) && tone=32 || tone=31
  printf '\n%s，退出码：\033[1;%sm%s\033[0m\n' "$label" "$tone" "$rc"
else
  printf '\n%s，退出码：%s\n' "$label" "$rc"
fi
exit "$rc"
JOBS_TERMINAL_RESULT
  } > "$worker" || rc=74
  if (( rc == 0 )); then /bin/chmod 700 "$worker" || rc=$?; fi
  if (( rc == 0 )); then jobs_st_open_worker "$worker" || rc=$?; fi
  if (( rc != 0 )); then
    /bin/rm -f -- "$worker"
    /bin/rmdir -- "$directory" 2>/dev/null || :
    print -ru2 -- "🔴 Terminal 未完成转交，退出码：$rc。请检查已有窗口。"
  fi
  return "$rc"
}

typeset -r ENTRY_PATH="$0"
typeset -r ENTRY_SOURCE="${(%):-%x}"
typeset -r ENTRY_NAME='【MacOS@SourceTree】⬆️升级 Flutter 项目依赖.command'

# 只有选中目录自己的生产依赖能证明它是 Flutter 工程。
is_flutter_root() {
  local manifest="$1/pubspec.yaml"
  [[ -f "$manifest" && ! -L "$manifest" ]] || return 1
  /usr/bin/ruby -ryaml -e '
    begin
      exit 1 if File.size(ARGV[0]) > 1_048_576
      document = YAML.safe_load(File.binread(ARGV[0]), aliases: true)
      dependencies = document["dependencies"] if document.is_a?(Hash)
      flutter = dependencies["flutter"] if dependencies.is_a?(Hash)
      exit(flutter.is_a?(Hash) && flutter["sdk"] == "flutter" ? 0 : 1)
    rescue Psych::Exception, SystemCallError, ArgumentError
      exit 1
    end
  ' "$manifest"
}

resolve_entry() {
  local candidate
  for candidate in "$ENTRY_SOURCE" "$ENTRY_PATH" \
    "$HOME/SourceTree.command/SourceTree@MacOS/$ENTRY_NAME/$ENTRY_NAME" \
    "$HOME/Documents/GitHub/JobsGenesis/JobsCommand@SourceTree/SourceTree@MacOS/$ENTRY_NAME/$ENTRY_NAME"; do
    [[ -f "$candidate" && -x "$candidate" && -d "${candidate:A:h}/DependencyUpgrade" ]] || continue
    print -r -- "${candidate:A}"
    return 0
  done
  print -u2 -r -- '找不到升级脚本的完整目录。'
  return 1
}

open_terminal() {
  jobs_st_run_terminal '依赖升级结束' /bin/zsh "$1" "$2" --terminal
}

main() {
  local mode="${2:-}" project="${1:-}" entry=''
  if (( $# < 1 || $# > 2 )) || [[ "$project" != /* ||
      ( -n "$mode" && "$mode" != --sourcetree && "$mode" != --terminal ) ]]; then
    print -u2 -r -- '用法：脚本 <工程绝对路径> [--sourcetree|--terminal]'
    return 64
  fi
  if [[ ! -d "$project" ]]; then
    print -u2 -r -- "所选项目目录不存在：$project"
    return 66
  fi
  project="${project:a}"
  if [[ -L "$project" ]] || ! is_flutter_root "$project"; then
    print -r -- "已跳过：所选目录不是 Flutter 工程根目录。$project"
    return 0
  fi
  entry="$(resolve_entry)" || return $?
  if [[ "$mode" != --sourcetree && -t 1 && "${TERM:-dumb}" != dumb && ${+NO_COLOR} == 0 && "${PLAIN_OUTPUT:-0}" != 1 ]]; then
    printf '\033[32m%s\n%s\033[0m\n' '⬆️ 升级 Flutter 项目依赖' "工程 $project"
  else
    print -r -- '⬆️ 升级 Flutter 项目依赖'
    print -r -- "工程 $project"
  fi
  if [[ "$mode" == --sourcetree ]]; then
    export PLAIN_OUTPUT=1 NO_COLOR=1 FORCE_COLOR=0 CLICOLOR=0 ANSI_COLORS_DISABLED=1 npm_config_color=false
    open_terminal "$entry" "$project" || return $?
    print -r -- '已打开 Terminal，依赖升级和确认在新终端进行。'
    return 0
  fi
  if [[ ! -t 0 || ! -t 1 ]]; then
    print -u2 -r -- '依赖升级需要可交互的 Terminal。'
    return 2
  fi
  cd -- "$project" || return $?
  export PATH="$PATH:$HOME/.pub-cache/bin:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin"
  dispatch_dependency_upgrade "$project" "${entry:h}/DependencyUpgrade" all
}

# 与 Finder 使用相同的工程环境和升级 worker。
dispatch_dependency_upgrade() {
  local project="$1" resources="$2" group="$3" flutter="" dart="" root="" candidate=""
  local -a ohpm_candidates=()
  # 引用随包资源的固定路径。模块拥有各自的布局函数，加载模块可覆盖同名函数。
  source "$resources/ProjectEnvironment.zsh" || return $?
  PE_PROJECT="$project"
  pe_read_environment || return $?
  if [[ -e .fvmrc || -L .fvmrc || -e .fvm/fvm_config.json || -L .fvm/fvm_config.json ||
        -e .fvm/flutter_sdk || -L .fvm/flutter_sdk ]]; then
    flutter="$project/.fvm/flutter_sdk/bin/flutter"
  elif [[ -n "$PE_CONFIG_FLUTTER" ]]; then
    flutter="$PE_CONFIG_FLUTTER"
  else
    flutter="$(whence -p flutter)"
  fi
  if [[ -n "$flutter" && -f "$flutter" && -x "$flutter" ]]; then
    flutter="${flutter:A}"
    dart="${flutter:h}/cache/dart-sdk/bin/dart"
  fi
  [[ -n "$dart" && -f "$dart" && -x "$dart" ]] || {
    print -u2 '依赖升级需要可用的项目 Flutter 和已就绪的 Dart，请先通过安装/切换 Flutter SDK 或一键配置准备。'
    return 1
  }
  if [[ "$group" == all || "$group" == android ]]; then
    if [[ -e .java-version || -L .java-version ]]; then
      source "$resources/ManageProjectJava.zsh" || return $?
      if pj_bind_project_java "$project" sdk-only; then
        export JOBS_FLUTTER_UPGRADE_JAVA_HOME="$JAVA_HOME"
      else
        # 由 Android 组单独报告 Java 不可用，避免阻断其它依赖组。
        export JOBS_FLUTTER_UPGRADE_JAVA_ERROR='无法解析项目 .java-version，请先配置该项目的 JDK。'
      fi
    elif [[ -n "$PE_CONFIG_JAVA" ]]; then
      export JOBS_FLUTTER_UPGRADE_JAVA_HOME="$PE_CONFIG_JAVA"
    fi
  fi
  if [[ ( "$group" == all || "$group" == harmony ) && -d ohos &&
        -z "${JOBS_FLUTTER_UPGRADE_OHPM:-}" ]] && ! whence -p ohpm >/dev/null; then
    local requested="${DEVECO_STUDIO_HOME:-${TOOL_HOME:-}}"
    local -a roots=(/Applications/DevEco*.app/Contents(N/) "$HOME"/Applications/DevEco*.app/Contents(N/)
                    "$HOME/Library/Application Support/JobsHarmonySimulator"/clt-*(N/))
    [[ -z "$requested" ]] || roots=("$requested" "$requested/Contents")
    for root in "${roots[@]}"; do
      for candidate in "$root/ohpm/bin/ohpm" "$root/tools/ohpm/bin/ohpm"; do
        [[ -f "$candidate" && -x "$candidate" ]] || continue
        candidate="${candidate:A}"
        (( ${ohpm_candidates[(Ie)$candidate]} )) || ohpm_candidates+=("$candidate")
      done
    done
    (( ${#ohpm_candidates} != 1 )) || export JOBS_FLUTTER_UPGRADE_OHPM="${ohpm_candidates[1]}"
  fi
  local worker="$resources/FlutterDependencyUpgrade.dart"
  [[ -f "$worker" && ! -L "$worker" ]] || {
    print -u2 'Sourcetree 脚本包缺少依赖升级资源，请检查完整脚本目录。'
    return 1
  }
  exec "$dart" "$worker" "$project" "$group" "$flutter"
}

main "$@"
