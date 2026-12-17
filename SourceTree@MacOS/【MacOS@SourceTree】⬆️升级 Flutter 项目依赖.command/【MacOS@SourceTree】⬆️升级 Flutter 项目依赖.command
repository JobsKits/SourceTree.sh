#!/bin/zsh
# 脚本自述：
# - 检查 Sourcetree 选定的工程根目录，然后用工程 SDK 升级适用的依赖。
# - 通过检查后将交互和日志交给 Terminal，直接回车确认升级。
# - 升级可能写入依赖清单、锁文件和包缓存。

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
  /usr/bin/osascript - "$1" "$2" >/dev/null <<'APPLESCRIPT'
on run argv
  set entryPath to quoted form of item 1 of argv
  set projectPath to quoted form of item 2 of argv
  set commandText to "/bin/zsh " & entryPath & " " & projectPath & " --terminal; jobsUpgradeStatus=$?; "
  set commandText to commandText & "if [ -t 1 ] && [ -z \"${NO_COLOR+x}\" ] && [ \"${TERM:-dumb}\" != dumb ] && [ \"${PLAIN_OUTPUT:-0}\" != 1 ]; then "
  set commandText to commandText & "if [ \"$jobsUpgradeStatus\" -eq 0 ]; then jobsUpgradeTone=32; else jobsUpgradeTone=31; fi; "
  set commandText to commandText & "printf '\\n依赖升级退出码 \\033[1;%sm%s\\033[0m\\n' \"$jobsUpgradeTone\" \"$jobsUpgradeStatus\"; "
  set commandText to commandText & "else printf '\\n依赖升级退出码 %s\\n' \"$jobsUpgradeStatus\"; fi; (exit \"$jobsUpgradeStatus\")"
  tell application "Terminal"
    do script commandText
    activate
  end tell
end run
APPLESCRIPT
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
  print -r -- '⬆️ 升级 Flutter 项目依赖'
  print -r -- "工程 $project"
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
