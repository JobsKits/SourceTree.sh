#!/bin/zsh
# 脚本自述：
# - 脚本名称：【MacOS@SourceTree】➕新建Android模拟器.command
# - 用途：新建 Android 模拟器并启动，保留已有实例。仓库参数不参与设备命名。
# - 运行提示：由随包创建器显示绿色自述，回车进入选择，核对清单后确认。

jobs_st_prepare_color() {
  [[ "${JOBS_SOURCETREE_COLOR:-}" != never ]] || export NO_COLOR=1
}

warn_echo() { print -ru2 -- "$1"; }
error_echo() { print -ru2 -- "$1"; }
gray_echo() { print -r -- "$1"; }

write_simulator_launcher() {
  local launcher="$1" command_text="$2"
  {
    print -r -- '#!/bin/zsh -f'
    printf '/bin/rm -- %q || exit 1\n' "$launcher"
    printf '/bin/rmdir -- %q 2>/dev/null || :\n' "${launcher:h}"
    print -r -- '[[ -t 0 && -t 1 ]] || { print -u2 "需要在交互终端中创建模拟器。"; exit 1; }'
    print -r -- "$command_text"
  } > "$launcher" && /bin/chmod 700 "$launcher"
}

# 先创建独立会话。激活失败不影响已送达的命令，不能据此再开一个窗口。
dispatch_simulator_launcher() {
  local launcher="$1" detail="" result=0
  detail="$(/usr/bin/osascript - "$launcher" 2>&1 <<'APPLESCRIPT_EOF'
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
APPLESCRIPT_EOF
  )" || result=$?
  (( result == 0 )) && return 0

  warn_echo "Terminal 自动化调用失败（osascript 退出码 $result）${detail:+：$detail}"
  [[ -f "$launcher" ]] || return 0
  if [[ "$detail" == *'(-1712)'* ]]; then
    error_echo "等待 Terminal 回复超时。将清理尚未执行的启动文件，请检查已有窗口后再重试。"
    return "$result"
  fi

  gray_echo "改用系统 open 将启动文件交给 Terminal。"
  result=0
  detail="$(/usr/bin/open -b com.apple.Terminal "$launcher" 2>&1)" || result=$?
  if (( result != 0 )); then
    error_echo "打开系统 Terminal 失败（open 退出码 $result）${detail:+：$detail}"
    return "$result"
  fi
  return 0
}


main() {
  setopt localoptions no_nomatch
  local source_file="${(%):-%x}" launch_dir launcher command_text result=0
  local script="${source_file:A:h}/Scripts/CreateAndroidSimulator.zsh"
  if [[ "$source_file" != /* && ! -f "$script" ]]; then
    script="$HOME/SourceTree.command/SourceTree@MacOS/【MacOS@SourceTree】➕新建Android模拟器.command/Scripts/CreateAndroidSimulator.zsh"
  fi
  [[ -f "$script" ]] || { error_echo "缺少创建器：$script"; return 1; }
  case "${1:-}" in
    --help|--check) exec /bin/zsh "$script" "$1" ;;
  esac
  if [[ -t 0 && -t 1 && $# == 0 ]]; then
    jobs_st_prepare_color
    exec /bin/zsh "$script" --create
  fi
  print -r -- '新建 Android 模拟器。独立终端将显示自述，选择机型、系统与名称后再确认。'
  command_text="exec /bin/zsh ${(q)script} --create"
  [[ "${JOBS_SOURCETREE_SETUP_DRY_RUN:-0}" != 1 ]] || { print -r -- "$command_text"; return 0; }
  launch_dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/JobsSimulator.XXXXXXXX")" || return 1
  launcher="${launch_dir:A}/Launch.command"
  write_simulator_launcher "$launcher" "$command_text" && dispatch_simulator_launcher "$launcher" || result=$?
  if (( result )); then
    /bin/rm -f -- "$launcher"
    /bin/rmdir -- "$launch_dir" 2>/dev/null || :
  fi
  return "$result"
}

main "$@"
