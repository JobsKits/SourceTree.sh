#!/bin/zsh
# shell: zsh
# 快捷入口：把选中的 Flutter 根目录交给 Finder 已安装的「Flutter 项目配置」窗口。
# 不运行项目脚本，不选择设备，也不代替用户确认窗口内的操作。

is_sourcetree_runtime() {
  [[ -n ${(k)parameters[(I)SOURCETREE*]} || -n ${(k)parameters[(I)SOURCE_TREE*]} ]] && return 0
  local pid="$PPID" process
  local -i depth=0
  while [[ "$pid" == <-> && "$pid" -gt 1 && "$depth" -lt 8 ]]; do
    process="$(/bin/ps -p "$pid" -o comm= 2>/dev/null)" || break
    [[ "${process:t}" == (Sourcetree|SourceTree) ]] && return 0
    pid="$(/bin/ps -p "$pid" -o ppid= 2>/dev/null)" || break
    pid="${pid// /}"
    (( ++depth ))
  done
  return 1
}

# 与升级入口一样，只认所选目录自身的 Flutter 生产依赖。路径作为一个 URL 参数传递。
setup_request() {
  local manifest="$1/pubspec.yaml"
  [[ -f "$manifest" && ! -L "$manifest" ]] || return 1
  /usr/bin/ruby -ryaml -ruri -e '
    begin
      file = File.binread(ARGV.first, 1_048_577)
      exit 1 if !file || file.bytesize > 1_048_576
      document = YAML.safe_load(file)
      deps = document["dependencies"] if document.is_a?(Hash)
      flutter = deps["flutter"] if deps.is_a?(Hash)
      exit 1 unless flutter.is_a?(Hash) && flutter["sdk"] == "flutter"
      encoded = URI.encode_www_form_component(ARGV.last).gsub("+", "%20")
      puts "jobsfluttertools://project-setup?path=" + encoded
    rescue Psych::Exception, SystemCallError, ArgumentError
      exit 1
    end
  ' "$manifest" "$1"
}

# 由系统定位宿主，兼容联合 App 和单独安装。不要把请求交给其它自称处理该协议的 App。
setup_host() {
  /usr/bin/osascript -l JavaScript - <<'JXA'
ObjC.import('AppKit');
var app = $.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier('com.jobs.JobsFlutterTools');
if (app && !app.isNil()) ObjC.unwrap(app.path);
JXA
}

dispatch_setup() {
  local project="$1" mode="$2" request host
  local features="$HOME/Library/Application Support/JobsFinderExtensions/flutter-tools-features.conf"
  [[ -d "$project" && ! -L "$project" ]] || {
    print -u2 -r -- '请选择真实的工程根目录。'
    return 66
  }
  request="$(setup_request "$project")" || {
    print -u2 -r -- '所选目录的 pubspec.yaml 缺失、无效或未声明 Flutter SDK 依赖。'
    return 65
  }
  host="$(setup_host)" || return 69
  if [[ "$host" != /* || ! -x "$host/Contents/MacOS/JobsFlutterTools" ||
        ! -f "$host/Contents/Resources/Tools/OpenSetupWindow.zsh" ||
        ! -f "$host/Contents/Resources/Tools/SetupFlutterProject.zsh" ]]; then
    print -u2 -r -- '找不到 Flutter 配置窗口。请通过 Jobs 右键菜单管理面板安装 Flutter 开发辅助工具。'
    return 69
  fi
  if [[ -e "$features" || -L "$features" ]]; then
    if [[ ! -f "$features" || -L "$features" ]] || ! /usr/bin/grep -Eq '(^|,)project-setup(,|$)' "$features"; then
      print -u2 -r -- '请在 Jobs 右键菜单管理面板中启用「一键配置 Flutter 项目」。'
      return 69
    fi
  fi
  if [[ "$mode" == --check ]]; then
    print -rl -- "宿主 ${(q)host}" "$request"
    return 0
  fi
  /usr/bin/open -a "$host" -u "$request" || return $?
  print -r -- '已发送请求，请在「Flutter 项目配置」窗口选择平台并查看结果。'
}

main() {
  setopt LOCAL_OPTIONS NO_NOMATCH
  local mode="${2:-}" answer
  if (( $# < 1 || $# > 2 )) || [[ "$1" != /* || ( -n "$mode" && "$mode" != --check ) ]]; then
    print -u2 -r -- '用法：一键配置Flutter项目 <工程绝对路径> [--check]'
    return 64
  fi
  if [[ "$mode" == --check ]] || is_sourcetree_runtime; then
    export PLAIN_OUTPUT=1 NO_COLOR=1 FORCE_COLOR=0 CLICOLOR=0 ANSI_COLORS_DISABLED=1 npm_config_color=false
  else
    [[ -t 0 && -t 1 ]] || { print -u2 -r -- '请从 Sourcetree 或交互终端打开。'; return 64; }
    local intro='🚀 一键配置 Flutter 项目。打开 Finder 的配置窗口，平台和依赖操作由你确认。'
    if [[ -n "${TERM:-}" && "$TERM" != dumb && -z "${NO_COLOR+x}" && "${PLAIN_OUTPUT:-0}" != 1 ]]; then
      print -r -- $'\033[32m'"$intro"$'\033[0m'
    else
      print -r -- "$intro"
    fi
    while true; do
      IFS= read -r "answer?按回车继续，Ctrl+C 取消。 " || return 130
      [[ -z "$answer" ]] && break
    done
  fi
  dispatch_setup "${1:a}" "$mode"
}

main "$@"
