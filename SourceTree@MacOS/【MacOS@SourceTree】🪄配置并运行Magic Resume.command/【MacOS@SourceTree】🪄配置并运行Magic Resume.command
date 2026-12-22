#!/bin/zsh
# 脚本自述：
# - 脚本名称：【MacOS@SourceTree】🪄配置并运行Magic Resume.command
# - 核心用途：校验或同级拉取 JOYCEQL/magic-resume，安装依赖并后台启动开发服务器。
# - 影响范围：可能新建同级仓库目录、安装 Node.js / pnpm、写入 node_modules，并启动本地 3000 端口服务。
# - 运行提示：运行后会先打印内置自述；Sourcetree 模式无交互连续执行，终端模式确认后继续。

# >>> Jobs Homebrew regional downloads >>>
# 仅在已决定下载时查出口。响应只取地区码，不记录 IP。
jobs_brew_region() {
  local region="" trace=""
  trace="$(/usr/bin/curl -q -fsS --proto '=https' --connect-timeout 2 --max-time 3 --max-filesize 4096 \
    https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null)" || trace=""
  region="$(printf '%s\n' "$trace" | LC_ALL=C /usr/bin/awk '/^loc=/{n++; if ($0 ~ /^loc=[A-Z][A-Z]$/) code=substr($0,5)} END{if (n==1) print code}')"
  case "$region" in XX|T1|'') printf '%s\n' unknown ;; *) printf '%s\n' "$region" ;; esac
}

# 保留用户环境和 brew.env 中的源、认证、代理与空值，不转发凭据。
jobs_brew_pinned() {
  local prefix="$1" cfg base="${XDG_CONFIG_HOME:-${HOMEBREW_XDG_CONFIG_HOME:-}}"
  local keys='HOMEBREW_(API_DOMAIN|BOTTLE_DOMAIN|ARTIFACT_DOMAIN(_NO_FALLBACK)?|BREW_GIT_REMOTE|CORE_GIT_REMOTE|NO_INSTALL_FROM_API|CURLRC|CURL_PATH|CURL_SPEED_(TIME|LIMIT)|DOCKER_REGISTRY_(BASIC_AUTH_)?TOKEN|GITHUB_PACKAGES_AUTH)'
  [ -z "${HOMEBREW_API_DOMAIN+x}\
${HOMEBREW_BOTTLE_DOMAIN+x}\
${HOMEBREW_ARTIFACT_DOMAIN+x}\
${HOMEBREW_ARTIFACT_DOMAIN_NO_FALLBACK+x}\
${HOMEBREW_CURLRC+x}\
${HOMEBREW_CURL_PATH+x}\
${HOMEBREW_DOCKER_REGISTRY_TOKEN+x}\
${HOMEBREW_DOCKER_REGISTRY_BASIC_AUTH_TOKEN+x}\
${HOMEBREW_GITHUB_PACKAGES_AUTH+x}\
${HOMEBREW_BREW_GIT_REMOTE+x}\
${HOMEBREW_CORE_GIT_REMOTE+x}\
${HOMEBREW_NO_INSTALL_FROM_API+x}\
${HOMEBREW_CURL_SPEED_TIME+x}\
${HOMEBREW_CURL_SPEED_LIMIT+x}" ] || return 0
  if [ -n "$base" ]; then base="$base/homebrew"; else base="$HOME/.homebrew"; fi
  for cfg in /etc/homebrew/brew.env "$prefix/etc/homebrew/brew.env" "$base/brew.env"; do
    [ -e "$cfg" ] || continue
    [ -r "$cfg" ] || return 0
    /usr/bin/grep -Eiq "^[[:space:]]*(export[[:space:]]+)?($keys|(http|https|all|no)_proxy)[[:space:]]*(=|$)" "$cfg" && return 0
  done
  return 1
}

# 只采信完整的首段与文件类型。探测样本不写入 Homebrew 缓存。
jobs_brew_sample() {
  local url="$1" family="$2" sample="$3" stats magic
  shift 3
  case "$url" in
    https://ghcr.io/v2/homebrew/core/*) set -- -H 'Authorization: Bearer QQ==' ;;
    *) set -- ;;
  esac
  stats="$(/usr/bin/curl -q -fsSL --proto '=https' --proto-redir '=https' "--$family" "$@" \
    --connect-timeout 2 --max-time 4 --range 0-65535 --max-filesize 65536 \
    -D "$sample.headers" -o "$sample" -w '%{http_code} %{size_download} %{speed_download}' "$url" 2>/dev/null)" || return 1
  case "$stats" in '206 65536 '*) ;; *) return 1 ;; esac
  LC_ALL=C /usr/bin/grep -Eiq '^content-range:[[:space:]]*bytes 0-65535/[0-9]+[[:space:]]*$' "$sample.headers" || return 1
  magic="$(/usr/bin/od -An -tx1 -N2 "$sample" | /usr/bin/tr -d '[:space:]')"
  case "$url/$magic" in *.json/7b*|*.json/5b*|*.tar.gz/1f8b|*/blobs/sha256:*/1f8b) ;; *) return 1 ;; esac
  stats="${stats##* }"
  printf '%s\n' "${stats%%.*}"
}

# 从当前 brew 解析的实际包名和摘要构造等价探测。未识别时仅验证 API。
jobs_brew_object() {
  local binary="$1" action="$2" item="" filename="" tag="" blob="" cached
  local cache="${HOMEBREW_CACHE:-$HOME/Library/Caches/Homebrew}"
  shift 2
  for cached in "$cache"/api/internal/packages.*.jws.json; do
    [ -f "$cached" ] || continue
    cached="${cached##*/}"
    case "$cached" in *[!a-zA-Z0-9._-]*) continue ;; esac
    mirror_path="api/internal/$cached"
    direct="https://formulae.brew.sh/$mirror_path"
    break
  done
  case "$action" in install|upgrade|reinstall|fetch) ;; *) return 0 ;; esac
  for item in "$@"; do
    case "$item" in --cask|--build-from-source|-s) return 0 ;; -*) item=""; continue ;; *) break ;; esac
  done
  if [ -z "$item" ] && [ "$action" = upgrade ]; then
    item="$("$binary" outdated --formula --quiet 2>/dev/null | /usr/bin/sed -n '1p')" || return 0
  fi
  item="${item#homebrew/core/}"
  case "$item" in ''|-*|*[!a-zA-Z0-9_.@-]*) return 0 ;; esac
  filename="$("$binary" --cache --formula "$item" 2>/dev/null)" || return 0
  filename="${filename##*/}"
  case "$filename" in *[!a-zA-Z0-9_.@-]*) return 0 ;; *--"$item"--*.bottle*.tar.gz) ;; *) return 0 ;; esac
  filename="${filename#*--}"
  tag="${filename%.bottle*}"
  tag="${tag##*.}"
  [ -x /usr/bin/jq ] || return 0
  blob="$("$binary" info --formula --json=v2 "$item" 2>/dev/null | /usr/bin/jq -er --arg tag "$tag" --arg name "$item" '
    .formulae[0] | select(.tap=="homebrew/core" and .name==$name) | .bottle.stable.files[$tag] |
    select(.sha256 | test("^[a-f0-9]{64}$")) | select(.url==("https://ghcr.io/v2/homebrew/core/"+($name | gsub("@";"/"))+"/blobs/sha256:"+ .sha256)) | .url' 2>/dev/null)" || return 0
  direct="$blob"
  mirror_path="${item//@/%40}-${filename#*--}"
}

# 同一组 IPv4/IPv6 并行试取。仅明确大陆出口时探测境内镜像，重试也遵守地区限制。
jobs_brew_routes() (
  [ -z "${ZSH_VERSION:-}" ] || setopt LOCAL_OPTIONS NO_NOMATCH
  local IFS=" " url=""
  local binary="$1" prefix region group groups root family work speed best=0 pid pids="" n=0
  local mirror_path=api/formula.jws.json direct=https://formulae.brew.sh/api/formula.jws.json
  local tuna=https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles ustc=https://mirrors.ustc.edu.cn/homebrew-bottles
  export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_API_AUTO_UPDATE_SECS=86400
  prefix="$("$binary" --prefix 2>/dev/null)" || return 1
  case "$prefix" in /*) ;; *) return 1 ;; esac
  if jobs_brew_pinned "$prefix"; then printf '%s\n' pinned; return 0; fi
  for url in "$@"; do
    case "$url" in
      "$binary"|homebrew/core/*|homebrew/cask/*) ;;
      */*|--dry-run|--help) printf '%s\n' pinned; return 0 ;;
    esac
  done
  region="${JOBS_DOWNLOAD_REGION:-$(jobs_brew_region)}"
  groups=direct
  case "$region" in
    CN|cn)
      groups="mirror direct"
      [ -z "${JOBS_BREW_AVOID:-}" ] && [ "${JOBS_BREW_RETRY_ROUND:-1}" = 1 ] || groups=all ;;
  esac
  jobs_brew_object "$@" || return 1
  work="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/jobs-brew-probe.XXXXXXXX")" || return 1
  trap '/bin/rm -f -- "$work"/probe*; /bin/rmdir "$work" 2>/dev/null || :' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  printf 'Homebrew 出口 %s，探测 %s\n' "$region" "$mirror_path" >&2
  : > "$work/probe0.ok" || return 1
  for group in $(printf '%s\n' "$groups"); do
    pids=""
    for root in official "$tuna" "$ustc"; do
      case "$group/$root" in direct/https:*|mirror/official) continue ;; esac
      [ "$groups" = direct ] || [ "$root" != "${JOBS_BREW_AVOID:-}" ] || continue
      url="$root/$mirror_path"
      [ "$root" != official ] || url="$direct"
      for family in ipv4 ipv6; do
        n=$((n+1))
        (
          speed="$(jobs_brew_sample "$url" "$family" "$work/probe$n")" || exit 0
          case "$speed" in ''|*[!0-9]*|0) exit 0 ;; esac
          printf '%s %s %s\n' "$speed" "$root" "$family" > "$work/probe$n.ok"
        ) &
        pids="$pids $!"
      done
    done
    for pid in $(printf '%s\n' "$pids"); do wait "$pid" || :; done
    best="$(/usr/bin/awk '($1>m){m=$1} END{printf "%.0f",m+0}' "$work"/probe*.ok 2>/dev/null)" || best=0
    [ "$best" -lt 131072 ] || break
    [ "$group" != mirror ] || printf 'Homebrew 首选线路不可用或低于 128 KiB/s，检测备用源。\n' >&2
  done
  [ "$best" -gt 0 ] || return 1
  LC_ALL=C /usr/bin/sort -nr "$work"/probe*.ok
)
# 下载配置仅在这次调用有效。原执行器留在当前 Shell，保留停止标记和安装归属。
jobs_brew_via_route() {
  local jobs_routes="" jobs_family="" jobs_source="" jobs_bps="" jobs_rc="" jobs_result=0
  local jobs_round="${JOBS_BREW_RETRY_ROUND:-1}" jobs_limit=32768 jobs_seconds=25
  local -a jobs_invocation
  jobs_invocation=("$@")
  while [ "$#" -gt 0 ]; do
    case "${1##*/}" in brew) break ;; esac
    shift
  done
  case "${2:-}" in
    update|upgrade|install|fetch|reinstall)
      jobs_routes="$(jobs_brew_routes "$@")" || {
        jobs_result=$?
        case "$jobs_result" in 129|130|143) return "$jobs_result" ;; esac
        printf '%s\n' 'Homebrew 未取得有效样本，沿用原下载配置。' >&2
      }
      ;;
  esac
  if [ -z "$jobs_routes" ] || [ "$jobs_routes" = pinned ]; then
    "${jobs_invocation[@]}"
    return $?
  fi
  case "$jobs_round" in ''|*[!0-9]*) jobs_round=1 ;; esac
  if [ "$jobs_round" -ge 3 ] && [ "$((jobs_round%3))" -eq 0 ]; then
    printf '%s\n' 'Homebrew 本轮使用原下载路径和默认速度限制。' >&2
    "${jobs_invocation[@]}"
    return $?
  fi
  if [ "$jobs_round" -gt 1 ]; then
    jobs_limit=8192
    jobs_seconds=45
    case "$jobs_routes" in *$'\n'*) jobs_routes="${jobs_routes#*$'\n'}" ;; esac
  fi
  IFS=' ' read -r jobs_bps jobs_source jobs_family <<< "${jobs_routes%%$'\n'*}"
  case "$jobs_source" in
    https://mirrors.*)
      local -x HOMEBREW_API_DOMAIN="$jobs_source/api"
      case " $* " in *' --cask '*|*' update '*) ;; *) local -x HOMEBREW_BOTTLE_DOMAIN="$jobs_source" ;; esac
      ;;
  esac
  printf 'Homebrew %s → %s (%s, %s KiB/s)\n' "$2" "$jobs_source" "$jobs_family" "$((jobs_bps/1024))" >&2
  jobs_rc="$(/usr/bin/mktemp "${TMPDIR:-/tmp}/jobs-brew-curl.XXXXXXXX")" || return 1
  if ! printf '%s\n' "--$jobs_family" '--connect-timeout 10' "--speed-time $jobs_seconds" "--speed-limit $jobs_limit" > "$jobs_rc"; then
    /bin/rm -f -- "$jobs_rc"
    return 1
  fi
  local -x HOMEBREW_CURLRC="$jobs_rc"
  "${jobs_invocation[@]}" || jobs_result=$?
  /bin/rm -f -- "$jobs_rc"
  return "$jobs_result"
}
# 只在原调用方允许重试的单次获取内重新探测。
jobs_brew_retry_route() {
  JOBS_BREW_RETRY_ROUND="${attempt:-1}" jobs_brew_via_route "$@"
}
# 镜像安装器只在与独立官方内容逐字节一致后交给原安装路径。
jobs_brew_installer() (
  local download_status=0 dir official=https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh region
  dir="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/jobs-installer.XXXXXXXX")" || return 1
  trap '/bin/rm -f -- "$dir/main" "$dir/mirror"; /bin/rmdir "$dir" 2>/dev/null || :' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  region="${JOBS_DOWNLOAD_REGION:-$(jobs_brew_region)}"
  set -- -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 5 --max-time 15 --speed-limit 8192 --speed-time 6
  [ "$region" != cn ] || region=CN
  if [ "$region" != CN ]; then
    /usr/bin/curl "$@" "$official" -o "$dir/main" || {
      download_status=$?
      case "$download_status" in 129|130|143) return "$download_status" ;; esac
      /bin/rm -f -- "$dir/main"
    }
    if [ "$download_status" -eq 0 ] && [ ! -s "$dir/main" ]; then
      printf '%s\n' 'Homebrew 官方安装器响应为空，内容校验失败，未执行安装。' >&2
      return 65
    fi
  fi
  if [ ! -s "$dir/main" ]; then
    if [ "$region" = CN ]; then
      /usr/bin/curl "$@" https://mirrors.ustc.edu.cn/misc/brew-install.sh -o "$dir/mirror" || {
        download_status=$?
        case "$download_status" in 129|130|143) return "$download_status" ;; esac
        /bin/rm -f -- "$dir/mirror"
      }
    fi
    /usr/bin/curl "$@" -H 'Accept: application/vnd.github.raw+json' 'https://api.github.com/repos/Homebrew/install/contents/install.sh?ref=HEAD' -o "$dir/main" || {
      download_status=$?
      case "$download_status" in 129|130|143) return "$download_status" ;; esac
      /usr/bin/curl "$@" "$official" -o "$dir/main" || return $?
    }
    if [ -s "$dir/mirror" ] && /usr/bin/cmp -s "$dir/main" "$dir/mirror"; then
      /bin/mv "$dir/mirror" "$dir/main" || return 1
      printf '%s\n' 'Homebrew 中科大安装器已通过官方内容核对。' >&2
    fi
  fi
  if [ "$(/usr/bin/head -1 "$dir/main")" != '#!/bin/bash' ] || ! /bin/bash -n "$dir/main"; then
    printf '%s\n' 'Homebrew 官方安装器内容校验失败，未执行安装。' >&2
    return 65
  fi
  /bin/cat "$dir/main"
)
# 官方元数据只用于锁定标签。镜像只取对应对象，暂存仓的 origin 保持不变。
jobs_brew_release_route() {
  local version="$1" round="$2" revision="" region="" mirror=""
  [ -x /usr/bin/jq ] || return 0
  jobs_brew_pinned "${HOMEBREW_PREFIX:-/usr/local}" && return 0
  region="${JOBS_DOWNLOAD_REGION:-$(jobs_brew_region)}"
  case "$region" in CN|cn) ;; *) return 0 ;; esac
  case "$((round%3))" in
    1) mirror=https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/brew.git ;;
    2) mirror=https://mirrors.ustc.edu.cn/brew.git ;;
    *) return 0 ;;
  esac
  revision="$(/usr/bin/curl -q -fsS --max-time 5 --max-filesize 16384 "https://api.github.com/repos/Homebrew/brew/git/ref/tags/$version" 2>/dev/null |
    /usr/bin/jq -er --arg tag "$version" 'select(.ref=="refs/tags/"+$tag) | .object.sha | select(test("^[0-9a-f]{40}$"))' 2>/dev/null)" || return 0
  release_remote="$mirror"
  release_ref="$revision"
}
# <<< Jobs Homebrew regional downloads <<<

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

# >>> Jobs terminal style protection v1 >>>
# 临时保护当前终端配色，业务进程自行管理原有退出清理。
jobs_terminal_style_run() {
    # 无法可靠保存原色时，沿用脚本已有的纯文本约定。
    jobs_terminal_style_plain() {
        PLAIN_OUTPUT=1
        NO_COLOR=1
        FORCE_COLOR=0
        CLICOLOR=0
        ANSI_COLORS_DISABLED=1
        npm_config_color=false
        export PLAIN_OUTPUT NO_COLOR FORCE_COLOR CLICOLOR ANSI_COLORS_DISABLED npm_config_color
        if "$@"; then
            jobs_style_exit_status=0
        else
            jobs_style_exit_status=$?
        fi
        exit "$jobs_style_exit_status"
    }
    if [ ! -t 0 ] || [ ! -t 1 ] || [ -z "${TERM:-}" ] ||
       [ "${TERM:-}" = dumb ] || [ "${NO_COLOR+x}" = x ] ||
       [ "${PLAIN_OUTPUT:-0}" = 1 ] || [ "${IS_SOURCETREE_RUNTIME:-0}" = 1 ] ||
       env | LC_ALL=C grep -qiE '^(SOURCETREE|SOURCE_TREE)'; then
        if "$@"; then
            jobs_style_exit_status=0
        else
            jobs_style_exit_status=$?
        fi
        exit "$jobs_style_exit_status"
    fi
    if [ -n "${TMUX:-}${STY:-}" ]; then
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_tty=$(tty 2>/dev/null) || jobs_terminal_style_plain "$@"
    if ! ps -o pgid= -o tpgid= -p "$$" 2>/dev/null |
         LC_ALL=C awk 'NF == 2 && $1 == $2 && $1 > 0 { foreground = 1 } END { exit !foreground }'; then
        jobs_terminal_style_plain "$@"
    fi
    case ${JOBS_TERMINAL_STYLE_OWNER:-} in
        ''|*[!0-9]*) ;;
        *)
            if [ "${JOBS_TERMINAL_STYLE_TTY:-}" = "$jobs_style_tty" ] &&
               kill -0 "$JOBS_TERMINAL_STYLE_OWNER" 2>/dev/null; then
                if "$@"; then
                    jobs_style_exit_status=0
                else
                    jobs_style_exit_status=$?
                fi
                exit "$jobs_style_exit_status"
            fi
            ;;
    esac
    jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || jobs_terminal_style_plain "$@"
    jobs_style_saved=''
    jobs_style_saved_rows=''
    jobs_style_original_rows=''
    jobs_style_applied_rows=''
    jobs_style_changed=0
    jobs_style_applied_complete=0
    jobs_style_query_active=0
    jobs_style_recovery=''
    jobs_style_exit_status=0
    jobs_style_esc=$(printf '\033')
    jobs_style_bel=$(printf '\007')
    # 完整颜色帧有界重发；设置核验与退出恢复容忍帧外回车和明确方向键。
    jobs_terminal_style_query() {
        jobs_style_query_key=$1
        jobs_style_reply=''
        jobs_style_query_buffer=''
        jobs_style_query_target_reply=''
        jobs_style_query_target_normalized=''
        jobs_style_query_target_rgb=''
        jobs_style_query_st="${jobs_style_esc}\\"
        jobs_style_query_stale_count=0
        jobs_style_query_phase=${2:-strict}
        jobs_style_query_cr=$(printf '\r')
        jobs_style_query_lf=$(printf '\n.')
        jobs_style_query_lf=${jobs_style_query_lf%.}
        jobs_style_query_failure='未收到目标颜色的完整答复（最多 3 次查询，每次约 2 秒）'
        for jobs_style_query_round in 1 2 3; do
            printf '\033]%s;?\007' "$jobs_style_query_key" > /dev/tty || {
                jobs_style_query_failure='无法向原终端发送配色查询'
                return 1
            }
            for jobs_style_attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
                # 哨兵保留末尾换行，不能把只有回车的键盘输入误当成无答复。
                jobs_style_piece=$(dd bs=256 count=1 2>/dev/null < /dev/tty; printf '.')
                jobs_style_piece=${jobs_style_piece%.}
                jobs_style_query_buffer=$jobs_style_query_buffer$jobs_style_piece
                while [ -n "$jobs_style_query_buffer" ]; do
                    # 设置核验与退出恢复阶段允许帧外的明确控制键，普通文字仍然失败。
                    if [ "$jobs_style_query_phase" = cleanup ] || [ "$jobs_style_query_phase" = applied ]; then
                        jobs_style_query_control_sequence=''
                        jobs_style_query_control_partial=0
                        case $jobs_style_query_buffer in
                            "$jobs_style_query_cr"*) jobs_style_query_control_sequence=$jobs_style_query_cr ;;
                            "$jobs_style_query_lf"*) jobs_style_query_control_sequence=$jobs_style_query_lf ;;
                        esac
                        if [ -z "$jobs_style_query_control_sequence" ]; then
                            for jobs_style_query_direction in A B C D; do
                                for jobs_style_query_control_candidate in \
                                    "${jobs_style_esc}[${jobs_style_query_direction}" \
                                    "${jobs_style_esc}O${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;2${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;3${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;4${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;5${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;6${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;7${jobs_style_query_direction}" \
                                    "${jobs_style_esc}[1;8${jobs_style_query_direction}"; do
                                    case $jobs_style_query_buffer in
                                        "$jobs_style_query_control_candidate"*)
                                            jobs_style_query_control_sequence=$jobs_style_query_control_candidate
                                            break 2
                                            ;;
                                    esac
                                    case $jobs_style_query_control_candidate in
                                        "$jobs_style_query_buffer"*) jobs_style_query_control_partial=1 ;;
                                    esac
                                done
                            done
                        fi
                        if [ -n "$jobs_style_query_control_sequence" ]; then
                            jobs_style_phase_control_keys=$(( ${jobs_style_phase_control_keys:-0} + 1 ))
                            if [ "$jobs_style_phase_control_keys" -gt 64 ]; then
                                jobs_style_query_failure='本阶段已识别控制键超过 64 个，已停止自动恢复'
                                return 1
                            fi
                            jobs_style_query_buffer=${jobs_style_query_buffer#"$jobs_style_query_control_sequence"}
                            continue
                        fi
                        if [ "$jobs_style_query_control_partial" = 1 ]; then
                            break
                        fi
                    fi
                    case $jobs_style_query_buffer in
                        "$jobs_style_esc"|"$jobs_style_esc]") break ;;
                        "$jobs_style_esc]"*) ;;
                        *) jobs_style_query_failure='收到非配色查询输入，已停止读取'; return 1 ;;
                    esac
                    jobs_style_query_head=''
                    jobs_style_query_terminator=''
                    case $jobs_style_query_buffer in
                        *"$jobs_style_bel"*)
                            jobs_style_query_head=${jobs_style_query_buffer%%"$jobs_style_bel"*}
                            jobs_style_query_terminator=$jobs_style_bel
                            ;;
                    esac
                    case $jobs_style_query_buffer in
                        *"$jobs_style_query_st"*)
                            jobs_style_query_st_head=${jobs_style_query_buffer%%"$jobs_style_query_st"*}
                            if [ -z "$jobs_style_query_terminator" ] ||
                               [ "${#jobs_style_query_st_head}" -lt "${#jobs_style_query_head}" ]; then
                                jobs_style_query_head=$jobs_style_query_st_head
                                jobs_style_query_terminator=$jobs_style_query_st
                            fi
                            ;;
                    esac
                    [ -n "$jobs_style_query_terminator" ] || break
                    jobs_style_query_frame=$jobs_style_query_head$jobs_style_query_terminator
                    jobs_style_query_buffer=${jobs_style_query_buffer#"$jobs_style_query_frame"}
                    jobs_style_query_body=${jobs_style_query_head#"$jobs_style_esc]"}
                    case $jobs_style_query_body in
                        *';rgb:'*) ;;
                        *) jobs_style_query_failure='配色答复格式或 RGB 数据无效'; return 1 ;;
                    esac
                    jobs_style_query_frame_key=${jobs_style_query_body%%';rgb:'*}
                    case $jobs_style_query_frame_key in
                        10|11|12|'4;'[0-9]|'4;1'[0-5]) ;;
                        *) jobs_style_query_failure='收到不属于本次颜色协议的答复'; return 1 ;;
                    esac
                    jobs_style_query_frame_rgb=${jobs_style_query_body#"$jobs_style_query_frame_key;rgb:"}
                    jobs_style_query_frame_normalized=$(printf '%s\n' "$jobs_style_query_frame_rgb" | LC_ALL=C awk -F/ '
                        BEGIN { valid = 1 }
                        NR != 1 || NF != 3 { valid = 0; exit }
                        {
                            for (i = 1; i <= 3; i++) {
                                h = tolower($i)
                                if (length(h) < 1 || length(h) > 4 || h ~ /[^0-9a-f]/) {
                                    valid = 0
                                    exit
                                }
                                n = 0
                                for (j = 1; j <= length(h); j++) n = n * 16 + index("0123456789abcdef", substr(h, j, 1)) - 1
                                value[i] = int(n * 65535 / (16 ^ length(h) - 1) + 0.5)
                            }
                        }
                        END {
                            if (!valid || NR != 1) exit 1
                            printf "%d/%d/%d", value[1], value[2], value[3]
                        }
                    ')
                    if [ -z "$jobs_style_query_frame_normalized" ]; then
                        jobs_style_query_failure='配色答复格式或 RGB 数据无效'
                        return 1
                    fi
                    if [ "$jobs_style_query_frame_key" = "$jobs_style_query_key" ]; then
                        if [ -n "$jobs_style_query_target_reply" ] &&
                           [ "$jobs_style_query_target_normalized" != "$jobs_style_query_frame_normalized" ]; then
                            jobs_style_query_failure='同一颜色的重复答复不一致，已停止自动恢复'
                            return 1
                        fi
                        jobs_style_query_target_reply=$jobs_style_query_frame
                        jobs_style_query_target_normalized=$jobs_style_query_frame_normalized
                        jobs_style_query_target_rgb=$jobs_style_query_frame_rgb
                    else
                        jobs_style_query_stale_count=$((jobs_style_query_stale_count + 1))
                        if [ "$jobs_style_query_stale_count" -gt 128 ]; then
                            jobs_style_query_failure='收到过多旧颜色答复，已停止读取'
                            return 1
                        fi
                    fi
                done
                if [ -n "$jobs_style_query_target_reply" ] && [ -z "$jobs_style_query_buffer" ]; then
                    jobs_style_reply=$jobs_style_query_target_reply
                    jobs_style_normalized=$jobs_style_query_target_normalized
                    jobs_style_rgb=$jobs_style_query_target_rgb
                    return 0
                fi
            done
            # 残缺帧不能通过重发拼成另一个答复，更不能被当成键盘空输入。
            if [ -n "$jobs_style_query_buffer" ]; then
                jobs_style_query_failure='配色答复帧不完整，已停止自动恢复'
                return 1
            fi
        done
        return 1
    }
    # 查询可用不代表终端允许改色，按目标值核对实际生效结果。
    jobs_terminal_style_accepts_target() {
        jobs_style_requested_hex=''
        case $1 in
            10|12) jobs_style_requested_hex=ffffff ;;
            11) jobs_style_requested_hex=000000 ;;
            '4;'*)
                jobs_style_requested_index=0
                for jobs_style_requested_color in 000000 ff5f56 5fd787 ffd75f 5fafff d787ff 5fd7ff eeeeee 9e9e9e ff8787 87ffaf ffff87 87bfff ffafff afffff ffffff; do
                    if [ "4;$jobs_style_requested_index" = "$1" ]; then
                        jobs_style_requested_hex=$jobs_style_requested_color
                        break
                    fi
                    jobs_style_requested_index=$((jobs_style_requested_index + 1))
                done
                ;;
        esac
        [ -n "$jobs_style_requested_hex" ] || return 1
        printf '%s|%s\n' "$jobs_style_normalized" "$jobs_style_requested_hex" | LC_ALL=C awk -F'|' '
            function hexbyte(h) {
                return (index("0123456789abcdef", substr(h, 1, 1)) - 1) * 16 + index("0123456789abcdef", substr(h, 2, 1)) - 1
            }
            {
                if (split($1, actual, "/") != 3 || length($2) != 6) exit 1
                for (i = 1; i <= 3; i++) {
                    difference = actual[i] - hexbyte(substr($2, i * 2 - 1, 2)) * 257
                    if (difference < -255 || difference > 255) exit 1
                }
            }
        '
    }
    # 核验中断时重新读取当前值，只撤回仍等于本轮目标值的颜色。
    jobs_terminal_style_rollback() {
        jobs_style_rollback_issue='无法读取或设置原终端输入模式'
        jobs_style_rollback_safe=''
        jobs_style_rollback_conflicts=''
        jobs_style_phase_control_keys=0
        jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || jobs_style_stty=''
        if [ -n "$jobs_style_stty" ] && stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty; then
            jobs_style_query_active=1
            jobs_style_rollback_ok=1
            while IFS='|' read -r jobs_style_key jobs_style_original_normalized jobs_style_original; do
                [ -n "$jobs_style_key" ] || continue
                if ! jobs_terminal_style_query "$jobs_style_key" cleanup; then
                    jobs_style_rollback_ok=0
                    jobs_style_rollback_issue="回退颜色项 $jobs_style_key：$jobs_style_query_failure"
                    break
                fi
                if [ "$jobs_style_normalized" = "$jobs_style_original_normalized" ]; then
                    continue
                elif jobs_terminal_style_accepts_target "$jobs_style_key"; then
                    jobs_style_rollback_safe=$jobs_style_rollback_safe$jobs_style_original
                else
                    jobs_style_rollback_conflicts="$jobs_style_rollback_conflicts $jobs_style_key"
                fi
            done <<JOBS_STYLE_ROLLBACK
$jobs_style_original_rows
JOBS_STYLE_ROLLBACK
            stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_rollback_ok=0; jobs_style_rollback_issue='无法恢复原终端输入模式'; }
            jobs_style_query_active=0
            if [ "$jobs_style_rollback_ok" = 1 ] && printf '%s\033[0m' "$jobs_style_rollback_safe" > /dev/tty; then
                if [ -z "$jobs_style_rollback_conflicts" ]; then
                    rm -f "$jobs_style_recovery"
                    rmdir "${jobs_style_recovery%/*}" 2>/dev/null || :
                    return 0
                fi
                printf '检测到运行期间的配色变更，已保留这些项：%s\n' "$jobs_style_rollback_conflicts" >&2
                jobs_style_rollback_issue="核验中断后检测到其它配色变更：$jobs_style_rollback_conflicts"
            fi
        fi
        printf '终端配色未能安全自动恢复（%s）；确认覆盖当前配色后可运行：sh "%s"\n' "$jobs_style_rollback_issue" "$jobs_style_recovery" >&2
        return 1
    }
    # 检测到后续改色时只恢复仍由本次保护持有的项，保留独立恢复入口。
    jobs_terminal_style_cleanup() {
        jobs_style_result=$1
        trap '' HUP INT TERM
        if [ "$jobs_style_query_active" = 1 ]; then
            stty "$jobs_style_stty" 2>/dev/null < /dev/tty || :
            jobs_style_query_active=0
        fi
        if [ "$jobs_style_changed" = 1 ] && [ "$jobs_style_applied_complete" != 1 ]; then
            if jobs_terminal_style_rollback; then
                jobs_style_changed=0
            else
                [ "$jobs_style_result" -ne 0 ] || jobs_style_result=1
            fi
            if [ "${2:-}" = continue ]; then
                jobs_style_cleanup_status=$jobs_style_result
                return 0
            fi
            exit "$jobs_style_result"
        fi
        if [ "$jobs_style_changed" = 1 ]; then
            jobs_style_cleanup_ok=0
            jobs_style_cleanup_issue='无法读取或设置原终端输入模式，或临时配色未完成核验'
            jobs_style_conflicts=''
            jobs_style_restore_safe=''
            jobs_style_phase_control_keys=0
            if [ "$jobs_style_applied_complete" = 1 ]; then
                jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || jobs_style_stty=''
                if [ -n "$jobs_style_stty" ] && stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty; then
                    jobs_style_query_active=1
                    jobs_style_cleanup_ok=1
                    while IFS='|' read -r jobs_style_key jobs_style_expected jobs_style_original; do
                        [ -n "$jobs_style_key" ] || continue
                        if ! jobs_terminal_style_query "$jobs_style_key" cleanup; then
                            jobs_style_cleanup_ok=0
                            jobs_style_cleanup_issue="颜色项 $jobs_style_key：$jobs_style_query_failure"
                            break
                        fi
                        if [ "$jobs_style_normalized" = "$jobs_style_expected" ]; then
                            jobs_style_restore_safe=$jobs_style_restore_safe$jobs_style_original
                        else
                            jobs_style_conflicts="$jobs_style_conflicts $jobs_style_key"
                        fi
                    done <<JOBS_STYLE_APPLIED
$jobs_style_applied_rows
JOBS_STYLE_APPLIED
                    stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_cleanup_ok=0; jobs_style_cleanup_issue='无法恢复原终端输入模式'; }
                    jobs_style_query_active=0
                fi
            fi
            if [ "$jobs_style_cleanup_ok" = 1 ] && printf '%s\033[0m' "$jobs_style_restore_safe" > /dev/tty; then
                if [ -z "$jobs_style_conflicts" ]; then
                    rm -f "$jobs_style_recovery"
                    rmdir "${jobs_style_recovery%/*}" 2>/dev/null || :
                else
                    printf '检测到运行期间的配色变更，已保留这些项：%s\n' "$jobs_style_conflicts" >&2
                    printf '确认要覆盖后续改色时才使用恢复入口：sh "%s"\n' "$jobs_style_recovery" >&2
                    [ "$jobs_style_result" -ne 0 ] || jobs_style_result=1
                fi
            else
                printf '终端配色未能安全自动恢复（%s）；确认覆盖当前配色后可运行：sh "%s"\n' "$jobs_style_cleanup_issue" "$jobs_style_recovery" >&2
                [ "$jobs_style_result" -ne 0 ] || jobs_style_result=1
            fi
        fi
        if [ "${2:-}" = continue ]; then
            jobs_style_cleanup_status=$jobs_style_result
            return 0
        fi
        exit "$jobs_style_result"
    }
    trap 'jobs_terminal_style_cleanup "$jobs_style_exit_status"' 0
    trap 'jobs_style_exit_status=129; jobs_terminal_style_cleanup 129 continue; jobs_style_changed=0; exit 129' HUP
    trap 'jobs_style_exit_status=130; jobs_terminal_style_cleanup 130 continue; jobs_style_changed=0; exit 130' INT
    trap 'jobs_style_exit_status=143; jobs_terminal_style_cleanup 143 continue; jobs_style_changed=0; exit 143' TERM
    if ! stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty; then
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_query_active=1
    jobs_style_probe_ok=1
    for jobs_style_key in 10 11 12 '4;0' '4;1' '4;2' '4;3' '4;4' '4;5' '4;6' '4;7' '4;8' '4;9' '4;10' '4;11' '4;12' '4;13' '4;14' '4;15'; do
        if ! jobs_terminal_style_query "$jobs_style_key"; then
            jobs_style_probe_ok=0
            break
        fi
        jobs_style_saved=$jobs_style_saved$jobs_style_reply
        jobs_style_original_rows="$jobs_style_original_rows$jobs_style_key|$jobs_style_normalized|$jobs_style_reply
"
        jobs_style_saved_rows="$jobs_style_saved_rows$jobs_style_key|$jobs_style_reply
"
    done
    stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_exit_status=1; exit 1; }
    jobs_style_query_active=0
    if [ "$jobs_style_probe_ok" != 1 ]; then
        printf '%s\n' '终端不支持完整配色保存，或启动时收到其它输入；保留原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_recovery_dir=$(umask 077; mktemp -d "${TMPDIR:-/tmp}/jobs-terminal-style.XXXXXX") || jobs_terminal_style_plain "$@"
    jobs_style_recovery=$jobs_style_recovery_dir/restore.sh
    if ! (umask 077; {
        printf '#!/bin/sh\n'
        printf '[ -t 0 ] && [ "$(tty)" = '\''%s'\'' ] || { printf '\''请在原终端运行恢复入口。\\n'\'' >&2; exit 1; }\n' "$jobs_style_tty"
        printf 'printf '\''本操作会覆盖此终端当前配色。确认恢复脚本启动前的配色，请输入 YES：'\'' >&2\n'
        printf 'IFS= read -r jobs_restore_choice\n[ "$jobs_restore_choice" = YES ] || exit 1\n'
        printf 'printf '\''%%s\\033[0m'\'' '\''%s'\'' > /dev/tty\n' "$jobs_style_saved"
    } > "$jobs_style_recovery"); then
        printf '%s\n' '无法保存终端配色恢复入口；保留原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    printf '正在准备本次终端临时配色；强退后恢复入口：sh "%s"\n' "$jobs_style_recovery" >&2
    jobs_style_changed=1
    printf '\033]10;#ffffff\007\033]11;#000000\007\033]12;#ffffff\007' > /dev/tty
    jobs_style_index=0
    for jobs_style_color in 000000 ff5f56 5fd787 ffd75f 5fafff d787ff 5fd7ff eeeeee 9e9e9e ff8787 87ffaf ffff87 87bfff ffafff afffff ffffff; do
        printf '\033]4;%s;#%s\007' "$jobs_style_index" "$jobs_style_color" > /dev/tty
        jobs_style_index=$((jobs_style_index + 1))
    done
    printf '\033[0m' > /dev/tty
    jobs_style_stty=$(stty -g 2>/dev/null < /dev/tty) || { jobs_style_exit_status=1; exit 1; }
    stty -echo -icanon min 0 time 1 2>/dev/null < /dev/tty || { jobs_style_exit_status=1; exit 1; }
    jobs_style_query_active=1
    jobs_style_probe_ok=1
    jobs_style_targets_ok=1
    jobs_style_phase_control_keys=0
    while IFS='|' read -r jobs_style_key jobs_style_original; do
        [ -n "$jobs_style_key" ] || continue
        if ! jobs_terminal_style_query "$jobs_style_key" applied; then
            jobs_style_probe_ok=0
            break
        fi
        jobs_style_applied_rows="$jobs_style_applied_rows$jobs_style_key|$jobs_style_normalized|$jobs_style_original
"
        if ! jobs_terminal_style_accepts_target "$jobs_style_key"; then
            jobs_style_targets_ok=0
        fi
    done <<JOBS_STYLE_ORIGINAL
$jobs_style_saved_rows
JOBS_STYLE_ORIGINAL
    stty "$jobs_style_stty" 2>/dev/null < /dev/tty || { jobs_style_exit_status=1; exit 1; }
    jobs_style_query_active=0
    if [ "$jobs_style_probe_ok" != 1 ]; then
        printf '临时配色核验失败（颜色项 %s：%s），正在核对原色恢复。\n' "$jobs_style_key" "$jobs_style_query_failure" >&2
        jobs_terminal_style_cleanup 0 continue
        jobs_style_changed=0
        if [ "$jobs_style_cleanup_status" != 0 ]; then
            jobs_style_exit_status=1
            exit 1
        fi
        trap 'jobs_style_exit_status=129; jobs_terminal_style_cleanup 129 continue; jobs_style_changed=0; exit 129' HUP
        trap 'jobs_style_exit_status=130; jobs_terminal_style_cleanup 130 continue; jobs_style_changed=0; exit 130' INT
        trap 'jobs_style_exit_status=143; jobs_terminal_style_cleanup 143 continue; jobs_style_changed=0; exit 143' TERM
        printf '%s\n' '已恢复原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    if [ "$jobs_style_targets_ok" != 1 ]; then
        jobs_terminal_style_cleanup 0 continue
        jobs_style_changed=0
        if [ "$jobs_style_cleanup_status" != 0 ]; then
            jobs_style_exit_status=1
            exit 1
        fi
        trap 'jobs_style_exit_status=129; jobs_terminal_style_cleanup 129 continue; jobs_style_changed=0; exit 129' HUP
        trap 'jobs_style_exit_status=130; jobs_terminal_style_cleanup 130 continue; jobs_style_changed=0; exit 130' INT
        trap 'jobs_style_exit_status=143; jobs_terminal_style_cleanup 143 continue; jobs_style_changed=0; exit 143' TERM
        printf '%s\n' '终端未接受本次配色，已恢复原配色并使用纯文本。' >&2
        jobs_terminal_style_plain "$@"
    fi
    jobs_style_applied_complete=1
    printf '%s\n' '本次终端已临时使用黑底白字。' >&2
    JOBS_TERMINAL_STYLE_TTY=$jobs_style_tty
    JOBS_TERMINAL_STYLE_OWNER=$$
    export JOBS_TERMINAL_STYLE_TTY JOBS_TERMINAL_STYLE_OWNER
    if "$@"; then
        jobs_style_exit_status=0
    else
        jobs_style_exit_status=$?
    fi
    exit "$jobs_style_exit_status"
}
# 仅监督直接执行的入口；被 source 时不切换配色、不重新执行业务。
jobs_terminal_style_bootstrap() {
    jobs_style_bootstrap_script=$1
    shift
    if [ -n "${ZSH_VERSION:-}" ]; then
        case ${ZSH_EVAL_CONTEXT:-} in
            *:file|*:file:*) return 0 ;;
        esac
    elif [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE:-$jobs_style_bootstrap_script}" != "$jobs_style_bootstrap_script" ]; then
        return 0
    fi
    if [ "${JOBS_TERMINAL_STYLE_REEXEC:-}" = "$jobs_style_bootstrap_script" ]; then
        unset JOBS_TERMINAL_STYLE_REEXEC
        return 0
    fi
    if [ ! -t 0 ] || [ ! -t 1 ] || [ -z "${TERM:-}" ] ||
       [ "${TERM:-}" = dumb ] || [ "${NO_COLOR+x}" = x ] ||
       [ "${PLAIN_OUTPUT:-0}" = 1 ] || [ "${IS_SOURCETREE_RUNTIME:-0}" = 1 ] ||
       [ -n "${TMUX:-}${STY:-}" ] ||
       env | LC_ALL=C grep -qiE '^(SOURCETREE|SOURCE_TREE)'; then
        return 0
    fi
    # Apple 终端支持 ANSI 文字颜色，跳过可能失答并吞掉按键的调色板查询。
    [ "${TERM_PROGRAM:-}" = Apple_Terminal ] && return 0
    case ${JOBS_TERMINAL_STYLE_OWNER:-} in
        ''|*[!0-9]*) ;;
        *)
            if kill -0 "$JOBS_TERMINAL_STYLE_OWNER" 2>/dev/null &&
               [ "${JOBS_TERMINAL_STYLE_TTY:-}" = "$(tty 2>/dev/null)" ]; then
                return 0
            fi
            ;;
    esac
    JOBS_TERMINAL_STYLE_REEXEC=$jobs_style_bootstrap_script
    export JOBS_TERMINAL_STYLE_REEXEC
    jobs_terminal_style_run /bin/zsh "$jobs_style_bootstrap_script" "$@"
    jobs_style_bootstrap_result=$?
    exit "$jobs_style_bootstrap_result"
}
jobs_terminal_style_bootstrap "$0" "$@"
# <<< Jobs terminal style protection v1 <<<

# 仅渲染自述：标题和正文统一绿色；非彩色终端输出纯文本。
# >>> Jobs Homebrew install choice >>>
# 输出安装诊断，避免混入返回的命令路径。
# JOBS_INPUT_CHOICE_STYLE_BEGIN
# 只展示提示选项；不读取答案、不改变默认值、返回码或业务环境。
# URL仅供显示；纯文本日志传color=0。
jobs_url_format() {
  LC_ALL=en_US.UTF-8 /usr/bin/awk -v color="${1:-0}" -v lines="${2:-1}" '
    # URL 范围只在展示文本上识别；不会改写真实请求或输出数据。
    function urlInit() {
      urlPattern = "[A-Za-z][A-Za-z0-9+.-]*://[^[:space:]<>\"" sprintf("%c", 39) esc "]+"
      urlPunctuationCount = split("，|。|；|：|！|？|、|（|）|【|】|《|》|「|」|『|』|“|”|‘|’", urlPunctuation, "\\|")
    }
    function urlCount(value, token, total, idx) {
      total = 0
      for (idx = 1; idx <= length(value); idx++) if (substr(value, idx, 1) == token) total++
      return total
    }
    function urlTrim(value, idx, at, last) {
      for (idx = 1; idx <= urlPunctuationCount; idx++) {
        at = index(value, urlPunctuation[idx])
        if (at) value = substr(value, 1, at - 1)
      }
      while (length(value)) {
        last = substr(value, length(value), 1)
        if (index(".,;:!?", last) > 0 || (last == ")" && urlCount(value, ")") > urlCount(value, "(")) ||
            (last == "]" && urlCount(value, "]") > urlCount(value, "[")) || (last == "}" && urlCount(value, "}") > urlCount(value, "{"))) {
          value = substr(value, 1, length(value) - 1)
        } else break
      }
      return value
    }
    function urlClean(value, preserve, output, token, start, size) {
      gsub(esc "\\][^" esc sprintf("%c", 7) "]*(" sprintf("%c", 7) "|" esc "\\\\)", "", value)
      output = ""
      while (match(value, esc "\\[[0-?]*[ -/]*[@-~]")) {
        start = RSTART; size = RLENGTH; token = substr(value, start, size)
        output = output substr(value, 1, start - 1)
        if (preserve && token ~ /m$/) output = output token
        value = substr(value, start + size)
      }
      return output value
    }
    # 题干分段前临时遮蔽地址，地址里的 Enter、/、?、= 不参与选项识别。
    function urlProtect(value, output, at, size, token, marker, number, original) {
      urlProtectedCount = 0; output = ""; original = value; number = 0
      while (match(value, urlPattern)) {
        at = RSTART; size = RLENGTH; token = urlTrim(substr(value, at, size))
        do { marker = sprintf("%c", 2) "U" ++number sprintf("%c", 3) } while (index(original, marker))
        urlProtected[++urlProtectedCount] = token; urlMarkers[urlProtectedCount] = marker
        output = output substr(value, 1, at - 1) marker
        value = substr(value, at + length(token))
      }
      return output value
    }
    function urlRestore(value, idx, token, at) {
      for (idx = urlProtectedCount; idx > 0; idx--) {
        token = urlMarkers[idx]
        while ((at = index(value, token))) value = substr(value, 1, at - 1) urlProtected[idx] substr(value, at + length(token))
      }
      return value
    }
    # 保存原 SGR 的有效序列；RGB 中的零值不能误认为整体复位。
    function urlTrack(tokens, token, code, idx, total, reset, fields) {
      while (match(tokens, esc "\\[[0-9;:]*m")) {
        token = substr(tokens, RSTART, RLENGTH)
        tokens = substr(tokens, RSTART + RLENGTH)
        code = substr(token, 3, length(token) - 3); reset = (code == "")
        total = split(code, fields, ";")
        for (idx = 1; idx <= total; idx++) {
          if (fields[idx] == "0") reset = 1
          if ((fields[idx] == "38" || fields[idx] == "48" || fields[idx] == "58") && idx < total) {
            if (fields[idx + 1] == "2") idx += 4
            else if (fields[idx + 1] == "5") idx += 2
          }
        }
        if (reset) urlActive = ""
        urlActive = urlActive token
      }
    }
    # 按可见字符映射 SGR，下载出口链接用蓝下划线，其余链接用绿下划线。
    function urlRender(value, output, visible, rest, key, at, size, token, idx, offset, url, inURL) {
      value = urlClean(value, color)
      if (!color) return value
      for (key in urlStyles) delete urlStyles[key]
      for (key in urlStarts) delete urlStarts[key]
      for (key in urlEnds) delete urlEnds[key]
      visible = ""; rest = value
      while (match(rest, esc "\\[[0-9;:]*m")) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        visible = visible substr(rest, 1, at - 1)
        urlStyles[length(visible) + 1] = urlStyles[length(visible) + 1] token
        rest = substr(rest, at + size)
      }
      visible = visible rest; rest = visible; offset = 0
      while (match(rest, urlPattern)) {
        at = RSTART; size = RLENGTH; url = urlTrim(substr(rest, at, size))
        urlStarts[offset + at] = (substr(visible, 1, offset + at - 1) ~ /下载出口 [^[:space:]]+ · $/ ? "[34;4m" : "[32;4m")
        urlEnds[offset + at + length(url) - 1] = 1
        offset += at + length(url) - 1; rest = substr(visible, offset + 1)
      }
      for (key in exitStarts) delete exitStarts[key]
      for (key in exitEnds) delete exitEnds[key]
      rest = visible; offset = 0
      while (match(rest, /(退出码|退出状态码|[Ee]xit [Cc]ode|命令返回)[[:space:]:=：为]*-?[0-9]+/)) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        match(token, /-?[0-9]+$/); token = substr(token, RSTART)
        offset += at + size - 1
        exitStarts[offset - length(token) + 1] = (token + 0 == 0 ? "[1;32m" : "[1;31m")
        exitEnds[offset] = 1; rest = substr(visible, offset + 1)
      }
      output = ""; inURL = 0
      for (idx = 1; idx <= length(visible) + 1; idx++) {
        if (idx in urlStyles) {
          token = urlStyles[idx]; output = output token; urlTrack(token)
          if (inURL) output = output esc inURL
        }
        if (idx > length(visible)) break
        if (idx in urlStarts) { inURL = urlStarts[idx]; output = output esc inURL }
        if (!inURL && idx in exitStarts) output = output esc exitStarts[idx]
        output = output substr(visible, idx, 1)
        if (!inURL && idx in exitEnds) output = output esc "[0m" urlActive
        if (idx in urlEnds) { output = output esc "[0m" urlActive; inURL = 0 }
      }
      return output
    }
    BEGIN { esc = sprintf("%c", 27); first = 1; urlInit() }
    {
      if (lines == 2) {
        if (!first) printf "%s\n", urlRender(pending)
        pending = $0; first = 0
      } else {
        if (!lines && !first) printf "\n"
        printf "%s", urlRender($0)
        if (lines) printf "\n"
        first = 0
      }
    }
    END {
      if (lines == 2 && !first) {
        sub(sprintf("%c", 1) "$", "", pending)
        printf "%s", urlRender(pending)
      }
    }
  '
}
# URL仅供显示；纯文本日志传color=0。
jobs_url_stream() {
  local url_color=0
  if [ -t 1 ] && jobs_prompt_color_ready; then url_color=1; fi
  jobs_url_format "$url_color" "${1:-1}"
}
jobs_prompt_color_ready() {
  env | LC_ALL=C /usr/bin/grep -iE '^(SOURCETREE|SOURCE_TREE)' >/dev/null && return 1
  [ -z "${NO_COLOR+x}" ] && [ -n "${TERM:-}" ] && [ "${TERM:-}" != dumb ] &&
    [ "${PLAIN_OUTPUT:-0}" != 1 ] && [ "${IS_SOURCETREE_RUNTIME:-0}" != 1 ]
}
# 使用原生 awk 按实际输出类型显示提示与普通文本。
jobs_prompt_format() {
  # 中文字符类按UTF-8字符处理，仅约束此awk进程，保留调用者locale。
  LC_ALL=en_US.UTF-8 /usr/bin/awk -v color="${1:-0}" -v lines="${2:-0}" -v question="${3:-0}" '
    # URL 范围只在展示文本上识别；不会改写真实请求或输出数据。
    function urlInit() {
      urlPattern = "[A-Za-z][A-Za-z0-9+.-]*://[^[:space:]<>\"" sprintf("%c", 39) esc "]+"
      urlPunctuationCount = split("，|。|；|：|！|？|、|（|）|【|】|《|》|「|」|『|』|“|”|‘|’", urlPunctuation, "\\|")
    }
    function urlCount(value, token, total, idx) {
      total = 0
      for (idx = 1; idx <= length(value); idx++) if (substr(value, idx, 1) == token) total++
      return total
    }
    function urlTrim(value, idx, at, last) {
      for (idx = 1; idx <= urlPunctuationCount; idx++) {
        at = index(value, urlPunctuation[idx])
        if (at) value = substr(value, 1, at - 1)
      }
      while (length(value)) {
        last = substr(value, length(value), 1)
        if (index(".,;:!?", last) > 0 || (last == ")" && urlCount(value, ")") > urlCount(value, "(")) ||
            (last == "]" && urlCount(value, "]") > urlCount(value, "[")) || (last == "}" && urlCount(value, "}") > urlCount(value, "{"))) {
          value = substr(value, 1, length(value) - 1)
        } else break
      }
      return value
    }
    function urlClean(value, preserve, output, token, start, size) {
      gsub(esc "\\][^" esc sprintf("%c", 7) "]*(" sprintf("%c", 7) "|" esc "\\\\)", "", value)
      output = ""
      while (match(value, esc "\\[[0-?]*[ -/]*[@-~]")) {
        start = RSTART; size = RLENGTH; token = substr(value, start, size)
        output = output substr(value, 1, start - 1)
        if (preserve && token ~ /m$/) output = output token
        value = substr(value, start + size)
      }
      return output value
    }
    # 保存原 SGR 的有效序列；RGB 中的零值不能误认为整体复位。
    function urlTrack(tokens, token, code, idx, total, reset, fields) {
      while (match(tokens, esc "\\[[0-9;:]*m")) {
        token = substr(tokens, RSTART, RLENGTH)
        tokens = substr(tokens, RSTART + RLENGTH)
        code = substr(token, 3, length(token) - 3); reset = (code == "")
        total = split(code, fields, ";")
        for (idx = 1; idx <= total; idx++) {
          if (fields[idx] == "0") reset = 1
          if ((fields[idx] == "38" || fields[idx] == "48" || fields[idx] == "58") && idx < total) {
            if (fields[idx + 1] == "2") idx += 4
            else if (fields[idx + 1] == "5") idx += 2
          }
        }
        if (reset) urlActive = ""
        urlActive = urlActive token
      }
    }
    # 按可见字符映射 SGR，下载出口链接用蓝下划线，其余链接用绿下划线。
    function urlRender(value, output, visible, rest, key, at, size, token, idx, offset, url, inURL) {
      value = urlClean(value, color)
      if (!color) return value
      for (key in urlStyles) delete urlStyles[key]
      for (key in urlStarts) delete urlStarts[key]
      for (key in urlEnds) delete urlEnds[key]
      visible = ""; rest = value
      while (match(rest, esc "\\[[0-9;:]*m")) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        visible = visible substr(rest, 1, at - 1)
        urlStyles[length(visible) + 1] = urlStyles[length(visible) + 1] token
        rest = substr(rest, at + size)
      }
      visible = visible rest; rest = visible; offset = 0
      while (match(rest, urlPattern)) {
        at = RSTART; size = RLENGTH; url = urlTrim(substr(rest, at, size))
        urlStarts[offset + at] = (substr(visible, 1, offset + at - 1) ~ /下载出口 [^[:space:]]+ · $/ ? "[34;4m" : "[32;4m")
        urlEnds[offset + at + length(url) - 1] = 1
        offset += at + length(url) - 1; rest = substr(visible, offset + 1)
      }
      for (key in exitStarts) delete exitStarts[key]
      for (key in exitEnds) delete exitEnds[key]
      rest = visible; offset = 0
      while (match(rest, /(退出码|退出状态码|[Ee]xit [Cc]ode|命令返回)[[:space:]:=：为]*-?[0-9]+/)) {
        at = RSTART; size = RLENGTH; token = substr(rest, at, size)
        match(token, /-?[0-9]+$/); token = substr(token, RSTART)
        offset += at + size - 1
        exitStarts[offset - length(token) + 1] = (token + 0 == 0 ? "[1;32m" : "[1;31m")
        exitEnds[offset] = 1; rest = substr(visible, offset + 1)
      }
      output = ""; inURL = 0
      for (idx = 1; idx <= length(visible) + 1; idx++) {
        if (idx in urlStyles) {
          token = urlStyles[idx]; output = output token; urlTrack(token)
          if (inURL) output = output esc inURL
        }
        if (idx > length(visible)) break
        if (idx in urlStarts) { inURL = urlStarts[idx]; output = output esc inURL }
        if (!inURL && idx in exitStarts) output = output esc exitStarts[idx]
        output = output substr(visible, idx, 1)
        if (!inURL && idx in exitEnds) output = output esc "[0m" urlActive
        if (idx in urlEnds) { output = output esc "[0m" urlActive; inURL = 0 }
      }
      return output
    }
    # 明确等待输入的提示覆盖原样式，普通输出保留原样式和 URL 高亮。
    function render(value) {
      if (!question) return urlRender(value)
      value = urlClean(value, 0)
      return color && value != "" ? esc "[1;31m" value esc "[0m" : value
    }
    BEGIN { esc = sprintf("%c", 27); first = 1; urlInit() }
    {
      if (lines == 2) {
        if (!first) printf "%s\n", render(pending)
        pending = $0
        first = 0
        next
      }
      if (!lines && !first) printf "\n"
      printf "%s", render($0)
      if (lines) printf "\n"
      first = 0
    }
    END {
      if (lines == 2 && !first) {
        sub(sprintf("%c", 1) "$", "", pending)
        printf "%s", render(pending)
      }
    }
  '
}
# read 的命令替换会使 stdout 成为管道，按输入与提示所在 stderr 判断终端。
jobs_prompt_render() {
  local jobs_prompt_color=0
  if [ -t 0 ] && [ -t 2 ] && jobs_prompt_color_ready; then jobs_prompt_color=1; fi
  printf "%s" "$1" | jobs_prompt_format "$jobs_prompt_color" 0 1
}
# 仅放在显示链末端；tee 在此函数之前接收纯文本，不把 ANSI 写入日志。
jobs_prompt_stream() {
  local jobs_prompt_color=0
  if [ -t 1 ] && jobs_prompt_color_ready; then jobs_prompt_color=1; fi
  jobs_prompt_format "$jobs_prompt_color" 1
}
# 显示管道保留原末尾换行；只删除本轮追加的最后一个结束标记。
jobs_prompt_filter() {
  local jobs_prompt_color=0 jobs_prompt_question=0
  case "${1:-0}" in 1|2|--question) jobs_prompt_question=1 ;; esac
  if [ "${1:-0}" != 2 ] && [ -t 1 ] && jobs_prompt_color_ready; then jobs_prompt_color=1; fi
  { /bin/cat; printf '\001'; } | jobs_prompt_format "$jobs_prompt_color" 2 "$jobs_prompt_question"
}
# 仅包装原 printf/echo/print 展示，原参数、尾换行与显示命令退出码保持不变。
jobs_prompt_output() {
  local jobs_prompt_status=0 jobs_prompt_stderr=0 jobs_prompt_arg="" jobs_prompt_previous="" jobs_prompt_question=0
  if [ "${1:-}" = --question ]; then
    jobs_prompt_question=1
    if [ ! -t 0 ]; then jobs_prompt_question=2; fi
    shift
  fi
  if [ "${1:-}" = print ]; then
    for jobs_prompt_arg in "$@"; do
      case "$jobs_prompt_arg" in -?*u2*|-u2) jobs_prompt_stderr=1 ;; esac
      if [ "$jobs_prompt_previous" = -u ] && [ "$jobs_prompt_arg" = 2 ]; then jobs_prompt_stderr=1; fi
      jobs_prompt_previous="$jobs_prompt_arg"
      [ "$jobs_prompt_arg" != -- ] || break
    done
  fi
  if [ -n "${ZSH_VERSION:-}" ]; then
    if [ "$jobs_prompt_stderr" = 1 ]; then
      "$@" 2>&1 | jobs_prompt_filter "$jobs_prompt_question" >&2
      jobs_prompt_status=$(( ${pipestatus[1]} != 0 ? ${pipestatus[1]} : ${pipestatus[2]} ))
    else
      "$@" | jobs_prompt_filter "$jobs_prompt_question"
      jobs_prompt_status=$(( ${pipestatus[1]} != 0 ? ${pipestatus[1]} : ${pipestatus[2]} ))
    fi
  elif [ -n "${BASH_VERSION:-}" ]; then
    "$@" | jobs_prompt_filter "$jobs_prompt_question"
    jobs_prompt_status=$(( ${PIPESTATUS[0]} != 0 ? ${PIPESTATUS[0]} : ${PIPESTATUS[1]} ))
  else
    "$@" | jobs_prompt_filter "$jobs_prompt_question"
    jobs_prompt_status=$?
  fi
  return "$jobs_prompt_status"
}
# 仅替换日志 primitive 的 tee：磁盘同步追加纯文，终端保留非选项原色。
jobs_prompt_tee() {
  local jobs_prompt_log="$1" jobs_prompt_line="" jobs_prompt_newline=0
  while :; do
    jobs_prompt_line=""
    if IFS= read -r jobs_prompt_line; then jobs_prompt_newline=1; else jobs_prompt_newline=0; [ -n "$jobs_prompt_line" ] || break; fi
    if [ "$jobs_prompt_newline" = 1 ]; then
      { printf '%s\n' "$jobs_prompt_line"; printf '\001'; } | jobs_prompt_format 0 2 >> "$jobs_prompt_log" || return $?
      # 仅给动作窗口的状态行加图标，文件仍保留上方写入的原文。
      if [[ "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]]; then
        case "$jobs_prompt_line" in
          '✔ '*|'✓ '*|'[OK] '*) print -rn -- '🟢 ' ;;
          '⚠ '*|'[WARN] '*) print -rn -- '🟡 ' ;;
          '✖ '*|'[ERROR] '*) print -rn -- '🔴 ' ;;
        esac
      fi
      printf '%s\n' "$jobs_prompt_line" | jobs_prompt_filter || return $?
    else
      { printf '%s' "$jobs_prompt_line"; printf '\001'; } | jobs_prompt_format 0 2 >> "$jobs_prompt_log" || return $?
      printf '%s' "$jobs_prompt_line" | jobs_prompt_filter || return $?
    fi
  done
}
# JOBS_INPUT_CHOICE_STYLE_END

# 验证候选能够执行；共享安装只读不代表未安装。
# 发现既有健康安装，不以目录可写性决定是否重新安装。
# 计算官方系统目录；实际支持范围和授权交由官方安装器处理。
# 缺失时强提示选择安装路径；YES 只表示选择系统目录，不验证密码或权限。
# 将官方系统安装器下载到临时文件后执行，失败不自动改装到用户目录。
# 克隆官方稳定版本到用户目录；不覆盖非空目录，不调用 sudo。
# 只更新本模块的 shellenv 配置块，并保留配置文件的符号链接和权限。
jobs_brew_save_shellenv() {
  local profile_file="$HOME/.zprofile" profile_stage shellenv_line current_shell="${SHELL:-/bin/zsh}"
  [[ "${current_shell##*/}" != bash ]] || profile_file="$HOME/.bash_profile"
  shellenv_line='eval "$('"${(q)JOBS_HOMEBREW_BIN}"' shellenv)"'
  profile_stage="$(mktemp "${TMPDIR:-/tmp}/jobs-homebrew-profile.XXXXXX")" || return 1
  if [[ -e "$profile_file" || -L "$profile_file" ]]; then
    awk '
      $0 == "# >>> Jobs Homebrew shellenv >>>" { inside = 1; block = $0 ORS; next }
      inside {
        block = block $0 ORS
        if ($0 == "# <<< Jobs Homebrew shellenv <<<") { inside = 0; block = "" }
        next
      }
      { print }
      END { if (inside) printf "%s", block }
    ' "$profile_file" > "$profile_stage" || { rm -- "$profile_stage"; return 1; }
  fi
  {
    print -r -- '# >>> Jobs Homebrew shellenv >>>'
    print -rl -- "$shellenv_line" '# <<< Jobs Homebrew shellenv <<<'
  } >> "$profile_stage"
  if ! cmp -s "$profile_stage" "$profile_file"; then
    cat "$profile_stage" > "$profile_file" || { rm -- "$profile_stage"; jobs_brew_note "无法写入用户配置：$profile_file"; return 1; }
  fi
  rm -- "$profile_stage"
}
# 激活当前进程并验证 Ruby 命令层；只有新安装才持久化 shellenv。
# 在原版安装位置复用或安装 Homebrew，安装失败必须终止外层业务。

# 持续获取必需官方文件，网络失败重试，确定错误及取消停止。

# 只停止当前获取器创建的子进程树，保留调用者陷阱。

# 持续获取明确官方稳定 tag，精确版本校验后才发布。

# 保留获取失败和取消的原始状态，阻止后续业务。
# <<< Jobs Homebrew install choice <<<
jobs_intro_style() {
  if [[ "${1:-}" == title && "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]]; then print -rn -- '🔵 '; fi
  setopt LOCAL_OPTIONS PIPE_FAIL
  local intro_color=0
  if [[ -t 1 ]] && jobs_prompt_color_ready; then
    intro_color=1
  fi
  /usr/bin/awk -v color="$intro_color" '
    BEGIN { esc = sprintf("%c", 27) }
    {
      gsub(esc "\\[[0-9;]*m", "")
      gsub(/\\(033|e|x1[bB])\[[0-9;]*m/, "")
      if (!color || $0 ~ /^[[:space:]]*$/) { print; next }
      printf "%s%s%s\n", esc "[0;32m", $0, esc "[0m"
    }
  ' | jobs_url_format "$intro_color" 1
}
EXPECTED_DISPLAY_SLUG="JOYCEQL/magic-resume"
EXPECTED_SLUG="joyceql/magic-resume"
EXPECTED_HTTPS_URL="https://github.com/JOYCEQL/magic-resume"
CLONE_URL="https://github.com/JOYCEQL/magic-resume.git"
LOCAL_URL="http://localhost:3000"
LOCAL_PORT="3000"

SCRIPT_ENTRY_SOURCE="$0"
SCRIPT_PATH=""
SCRIPT_DIR=""
SCRIPT_BASENAME=""
LOG_FILE=""
DEV_SERVER_LOG=""
DEV_SERVER_PID_FILE=""
IS_SOURCETREE_RUNTIME=0
PLAIN_OUTPUT=0
RUNTIME_INITIALIZED=0

INPUT_REPO_ROOT=""
REPO_ROOT=""
REPO_INPUT_SOURCE=""
MATCHED_REMOTE=""
SIBLING_TARGET=""
SIBLING_TARGET_REQUIRES_CLONE=0
SERVER_REUSED=0

BREW_BIN=""
NODE_BIN=""
NPM_BIN=""
PNPM_BIN=""
PACKAGE_MANAGER_SPEC="pnpm@latest"

# 从绝对路径、当前目录和两个固定脚本库中找回脚本真实路径。
resolve_script_path() {
  local script_source="$SCRIPT_ENTRY_SOURCE"
  local script_name="$(basename -- "$script_source")"
  local candidate=""

  for candidate in \
    "$script_source" \
    "${PWD}/${script_source}" \
    "${HOME}/SourceTree.command/SourceTree@MacOS/${script_name}/${script_name}" \
    "${HOME}/Documents/Github/JobsGenesis/JobsCommand@SourceTree/SourceTree@MacOS/${script_name}/${script_name}"; do
    [[ -n "$candidate" && -f "$candidate" ]] || continue
    (cd "$(dirname "$candidate")" 2>/dev/null && printf "%s/%s\n" "$(pwd -P)" "$(basename "$candidate")")
    return 0
  done

  printf "%s/%s\n" "$PWD" "$script_name"
}
# 准备仅用于首屏自述的脚本路径和日志名称，不提前写文件。
resolve_script_metadata() {
  local temp_root="${TMPDIR:-/tmp}"

  SCRIPT_PATH="$(resolve_script_path)"
  SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" 2>/dev/null && pwd -P)"
  SCRIPT_BASENAME="$(basename "$SCRIPT_PATH" | sed 's/\.[^.]*$//')"
  temp_root="${temp_root%/}"
  LOG_FILE="${temp_root}/${SCRIPT_BASENAME}.log"
  DEV_SERVER_LOG="${temp_root}/${SCRIPT_BASENAME}-dev.log"
  DEV_SERVER_PID_FILE="${temp_root}/${SCRIPT_BASENAME}-dev.pid"
}
# 组合环境变量、脚本解析路径和父进程链识别 Sourcetree 自定义动作。
is_sourcetree_runtime() {
  [[ "${JOBS_REQUIRED_TOOL_TERMINAL:-0}" != 1 || ! -t 0 || ! -t 1 ]] || return 1
  env | grep -Eqi '^SOURCETREE|^SOURCE_TREE' && return 0

  local pid="$PPID"
  local command_name=""
  local guard=0
  while [[ -n "$pid" && "$pid" != "0" && "$guard" -lt 8 ]]; do
    command_name="$(ps -o comm= -p "$pid" 2>/dev/null || true)"
    [[ "$command_name" == *SourceTree* || "$command_name" == *Sourcetree* ]] && return 0
    pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ' || true)"
    guard=$((guard + 1))
  done

  return 1
}
# 去除 ANSI 控制字符，避免 Sourcetree 输出窗口和日志出现乱码。
strip_ansi_stream() {
  if command -v perl >/dev/null 2>&1; then
    perl -pe 's/\e\[[0-9;?]*[ -\/]*[@-~]//g; s/\e\][^\a]*(?:\a|\e\\)//g; s/\e[()][A-Za-z0-9]//g'
  else
    cat
  fi
}
# 在任何首屏输出前配置 Sourcetree 和非 TTY 场景的纯文本环境。
prepare_plain_output_context() {
  [[ -n "${TERM:-}" ]] || export TERM="dumb"
  if [[ "$IS_SOURCETREE_RUNTIME" == "1" || ! -t 1 || "$TERM" == "dumb" || -n "${NO_COLOR+x}" || "${JOBS_PLAIN_OUTPUT:-0}" == "1" ]]; then
    PLAIN_OUTPUT=1
    export NO_COLOR=1
    export FORCE_COLOR=0
    export CLICOLOR=0
    export ANSI_COLORS_DISABLED=1
    export npm_config_color=false
  else
    PLAIN_OUTPUT=0
  fi
}
# 同步输出运行信息；确认前只写屏幕，运行态初始化后同时写入日志。
render_log_stream() {
  if [[ "$PLAIN_OUTPUT" == 1 ]]; then
    strip_ansi_stream
  else
    cat
  fi
}
# 确认前只输出屏幕，初始化后同时保存日志。
log() {
  local message="$1"
  if [[ "$RUNTIME_INITIALIZED" == 1 ]]; then
    printf "%s\n" "$message" | render_log_stream | jobs_prompt_tee "$LOG_FILE"
  else
    printf "%s\n" "$message" | render_log_stream
  fi
}
# 仅转换固定颜色码，路径和工具输出始终按原文字面值记录。
color_log() {
  local color="$1" message="$2"
  if [[ "$PLAIN_OUTPUT" == 1 ]]; then
    log "$message"
  else
    log "$(printf '\033[%sm%s\033[0m' "$color" "$message")"
  fi
}
# 输出正常信息。
color_echo() {
  color_log "1;32" "$1"
}
# 输出提示信息。
info_echo() {
  color_log "1;34" "ℹ $1"
}
# 输出成功信息。
success_echo() {
  color_log "1;32" "✔ $1"
}
# 输出警告信息。
warn_echo() {
  color_log "1;33" "⚠ $1"
}
# 输出温馨提示信息。
warm_echo() {
  color_log "1;33" "$1"
}
# 输出说明信息。
note_echo() {
  color_log "1;35" "➤ $1"
}
# 输出错误信息。
error_echo() {
  color_log "1;31" "✖ $1"
}
# 输出错误信息。
err_echo() {
  color_log "1;31" "$1"
}
# 输出调试信息。
debug_echo() {
  color_log "1;35" "🐞 $1"
}
# 输出高亮信息。
highlight_echo() {
  color_log "1;36" "🔹 $1"
}
# 输出次要信息。
gray_echo() {
  color_log "0;90" "$1"
}
# 输出加粗信息。
bold_echo() {
  color_log "1" "$1"
}
# 输出下划线信息。
underline_echo() {
  color_log "4" "$1"
}
# 打印内置自述，并按真实运行入口决定是否等待回车。
show_script_intro_and_wait() {
  resolve_script_metadata
  is_sourcetree_runtime && IS_SOURCETREE_RUNTIME=1
  prepare_plain_output_context

  if [[ -z "${NO_COLOR+x}" && "$IS_SOURCETREE_RUNTIME" != "1" && "$PLAIN_OUTPUT" != 1 && -t 1 && "$TERM" != "dumb" ]]; then
    clear
  fi

  note_echo "脚本名称：${SCRIPT_BASENAME}.command" | jobs_intro_style title
  note_echo "核心用途：校验当前仓库；不匹配时先扫描全部同级仓库，确实不存在 ${EXPECTED_DISPLAY_SLUG} 才创建目录并克隆。" | jobs_intro_style body
  note_echo "运行策略：开发服务器使用 nohup 脱离终端后台运行；3000 端口就绪后自动打开浏览器，脚本随即结束。" | jobs_intro_style body
  warn_echo "影响范围：可能创建同级目录、安装 Node.js / pnpm、写入 node_modules，并将当前仓库已有的前台 Vite 服务重启为后台服务。" | jobs_intro_style body
  gray_echo "仓库地址：${EXPECTED_HTTPS_URL}" | jobs_intro_style body
  gray_echo "业务日志：${LOG_FILE}" | jobs_intro_style body
  gray_echo "服务日志：${DEV_SERVER_LOG}" | jobs_intro_style body
  gray_echo "取消方式：终端模式可在确认前按 Ctrl+C；Sourcetree 模式按自定义动作约定无交互连续执行。" | jobs_intro_style body
  log "" | jobs_intro_style body

  if [[ "$IS_SOURCETREE_RUNTIME" == "1" ]]; then
    gray_echo "已识别为 Sourcetree 自定义动作，将跳过交互并连续执行。" | jobs_intro_style body
    return 0
  fi
  if [[ ! -t 0 ]]; then
    error_echo "当前不是 Sourcetree，且没有可交互输入；请在终端中重新运行。"
    exit 1
  fi
  local jobs_intro_reply
  while true; do
    IFS= read -r "jobs_intro_reply?$(jobs_prompt_render '直接按回车继续，Ctrl+C 取消：')" || exit 1
    [[ -z "$jobs_intro_reply" ]] && break
  done
}
# 在用户确认后初始化 Shell 选项、PATH、日志文件和输出环境。
initialize_script_runtime() {
  setopt NO_NOMATCH
  setopt PIPE_FAIL
  export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/local/sbin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
  : > "$LOG_FILE" || exit 74
  RUNTIME_INITIALIZED=1
  prepare_plain_output_context
  info_echo "运行环境初始化完成。"
  gray_echo "脚本路径：${SCRIPT_PATH}"
}
# 输出错误和日志位置后终止脚本。
die() {
  error_echo "$1"
  err_echo "业务日志：${LOG_FILE}"
  exit 1
}
# 执行外部命令并把去色后的输出同步写入业务日志。
run_cmd() {
  local title="$1"
  shift
  info_echo "$title"
  gray_echo "命令：$*"
  "$@" 2>&1 | strip_ansi_stream | tee -a "$LOG_FILE"
  local command_status="${pipestatus[1]}"
  if [[ "$command_status" -ne 0 ]]; then
    error_echo "命令执行失败：${title}"
    return "$command_status"
  fi
  success_echo "完成：${title}"
}
# 清理完整外围引号及末尾换行，保留文件名内部引号和反斜线。
strip_outer_quotes() {
  local value="$1"
  while [[ "$value" == *$'\r' || "$value" == *$'\n' ]]; do
    value="${value%?}"
  done
  if (( ${#value} >= 2 )) && [[ "$value" == \"*\" || "$value" == \'*\' ]]; then
    value="${value[2,-2]}"
  fi
  print -r -- "$value"
}
# 按字面解析 argv 路径，仅去除完整外围引号、换行并展开家目录缩写。
normalize_user_input_path() {
  local value="$(strip_outer_quotes "$1")"
  if [[ "$value" == "~" ]]; then
    value="$HOME"
  elif [[ "$value" == "~/"* ]]; then
    value="${HOME}/${value#\~/}"
  fi
  print -r -- "$value"
}
# 从目录或仓库内文件向上解析 Git 工作区根目录。
resolve_repo_root_from_candidate() {
  local candidate="$(normalize_user_input_path "$1")"
  local candidate_abs=""

  [[ -e "$candidate" ]] || return 1
  [[ -d "$candidate" ]] || candidate="${candidate:h}"
  candidate_abs="$(cd "$candidate" 2>/dev/null && pwd -P || true)"
  [[ -n "$candidate_abs" ]] || return 1
  git -C "$candidate_abs" rev-parse --show-toplevel 2>/dev/null
}
# 在终端独立运行时提示输入一个可识别的 Git 仓库路径。
prompt_input_repository() {
  local input_path=""
  local resolved=""

  while true; do
    read -r "input_path?$(jobs_prompt_render "👉 请输入或拖入当前 Git 仓库目录（Ctrl+C 取消）：")" input_path || die "路径输入已结束，停止执行。"
    input_path="$(normalize_user_input_path "$input_path")"
    if [[ ! -e "$input_path" ]]; then
      local unescaped_path="${(Q)input_path}"
      [[ ! -e "$unescaped_path" ]] || input_path="$unescaped_path"
    fi
    resolved="$(resolve_repo_root_from_candidate "$input_path" 2>/dev/null || true)"
    if [[ -n "$resolved" ]]; then
      INPUT_REPO_ROOT="$resolved"
      REPO_INPUT_SOURCE="手动输入/拖入路径"
      return 0
    fi
    warn_echo "无法从该路径识别 Git 仓库，请重新输入。"
  done
}
# 从 SourceTree 的 REPO 参数、命令行参数或当前目录确定运行仓库。
resolve_input_repository() {
  (( $# <= 1 )) || die "只接受一个仓库路径，请给含空格的路径加引号。"
  local candidate="${1:-${SOURCETREE_REPO_PATH:-${REPO:-$PWD}}}" resolved=""
  resolved="$(resolve_repo_root_from_candidate "$candidate" 2>/dev/null || true)"
  if [[ -n "$resolved" ]]; then
    INPUT_REPO_ROOT="$resolved"
    REPO_INPUT_SOURCE="参数 / 环境 / 当前目录"
  elif (( $# > 0 )) || [[ -n "${SOURCETREE_REPO_PATH:-}${REPO:-}" || "$IS_SOURCETREE_RUNTIME" == 1 || ! -t 0 ]]; then
    die "指定路径无法识别为 Git 仓库：$candidate；Sourcetree 参数请填 \$REPO。"
  else
    prompt_input_repository
  fi
  success_echo "已识别运行仓库：${INPUT_REPO_ROOT}"
  gray_echo "仓库来源：${REPO_INPUT_SOURCE}"
}
# 把 GitHub 的常见 HTTPS、SSH 和 git 协议地址归一化为小写 owner/repo。
normalize_github_remote() {
  local url="$1"
  local slug=""

  url="${url//$'\r'/}"
  url="${url//$'\n'/}"
  url="${url%/}"
  url="${url%.git}"

  case "$url" in
    https://github.com/*) slug="${url#https://github.com/}" ;;
    http://github.com/*) slug="${url#http://github.com/}" ;;
    git@github.com:*) slug="${url#git@github.com:}" ;;
    ssh://git@github.com/*) slug="${url#ssh://git@github.com/}" ;;
    git://github.com/*) slug="${url#git://github.com/}" ;;
    github.com:*) slug="${url#github.com:}" ;;
    github.com/*) slug="${url#github.com/}" ;;
    *) slug="" ;;
  esac

  slug="${slug%.git}"
  slug="${slug%/}"
  print -r -- "${(L)slug}"
}
# 检查目标目录的任意 remote 是否指向官方 magic-resume 仓库。
repository_matches_expected() {
  local repository="$1"
  local remotes_output="$(git -C "$repository" remote 2>/dev/null || true)"
  local urls_output=""
  local remote=""
  local url=""

  [[ -n "$remotes_output" ]] || return 1
  for remote in ${(f)remotes_output}; do
    urls_output="$(git -C "$repository" remote get-url --all "$remote" 2>/dev/null || true)"
    for url in ${(f)urls_output}; do
      if [[ "$(normalize_github_remote "$url")" == "$EXPECTED_SLUG" ]]; then
        MATCHED_REMOTE="${remote}:${url}"
        return 0
      fi
    done
  done
  return 1
}
# 判断候选文件夹是否存在且完全为空。
directory_is_empty() {
  local directory="$1" entries=""
  [[ -d "$directory" ]] || return 1
  entries="$(find "$directory" -mindepth 1 -maxdepth 1 -print -quit 2>&1)" || die "无法枚举候选目录，停止克隆：${directory}；${entries}"
  [[ -z "$entries" ]]
}
# 扫描父目录第一层的全部文件夹，寻找任意名称但 remote 匹配的同级仓库。
find_existing_expected_sibling_repository() {
  local parent_dir="${INPUT_REPO_ROOT:h}"
  local sibling=""
  local sibling_abs=""
  local repository_root=""

  info_echo "正在扫描当前仓库的全部同级目录：${parent_dir}"
  while IFS= read -r -d '' sibling; do
    [[ -d "$sibling" ]] || continue
    sibling_abs="$(cd "$sibling" 2>/dev/null && pwd -P || true)"
    [[ -n "$sibling_abs" && "$sibling_abs" != "$INPUT_REPO_ROOT" ]] || continue
    [[ -d "$sibling_abs/.git" || -f "$sibling_abs/.git" ]] || continue

    repository_root="$(git -C "$sibling_abs" rev-parse --show-toplevel 2>/dev/null || true)"
    [[ -n "$repository_root" ]] || continue
    repository_root="$(cd "$repository_root" 2>/dev/null && pwd -P || true)"
    [[ "$repository_root" == "$sibling_abs" ]] || continue

    if repository_matches_expected "$sibling_abs"; then
      SIBLING_TARGET="$sibling_abs"
      SIBLING_TARGET_REQUIRES_CLONE=0
      success_echo "已在同级目录找到官方仓库：${SIBLING_TARGET}"
      gray_echo "匹配 remote：${MATCHED_REMOTE}"
      return 0
    fi
  done < <(
    find "$parent_dir" -mindepth 1 -maxdepth 1 \( -type d -o -type l \) -print0 2>/dev/null
  )

  warn_echo "同级目录中没有找到 ${EXPECTED_DISPLAY_SLUG}，将选择安全的空目录用于克隆。"
  return 1
}
# 确认同级目录不存在官方仓库后，选择可安全克隆的空路径。
select_sibling_target() {
  local parent_dir="${INPUT_REPO_ROOT:h}"
  local -a candidate_names=("magic-resume" "magic-resume-JOYCEQL")
  local index=0
  local candidate_name=""
  local candidate=""

  find_existing_expected_sibling_repository && return 0

  for index in {2..20}; do
    candidate_names+=("magic-resume-JOYCEQL-${index}")
  done

  for candidate_name in "${candidate_names[@]}"; do
    candidate="${parent_dir}/${candidate_name}"
    [[ "$candidate" == "$INPUT_REPO_ROOT" ]] && continue

    if [[ ! -e "$candidate" ]]; then
      SIBLING_TARGET="$candidate"
      SIBLING_TARGET_REQUIRES_CLONE=1
      return 0
    fi
    if [[ -d "$candidate" ]] && repository_matches_expected "$candidate"; then
      SIBLING_TARGET="$candidate"
      SIBLING_TARGET_REQUIRES_CLONE=0
      return 0
    fi
    if directory_is_empty "$candidate"; then
      SIBLING_TARGET="$candidate"
      SIBLING_TARGET_REQUIRES_CLONE=1
      return 0
    fi

    warn_echo "同级候选已被其它内容占用，已跳过：${candidate}"
  done

  die "当前仓库同级目录中没有可安全创建或复用的 magic-resume 路径。"
}
# 在空的同级目录中克隆官方仓库，不覆盖任何既有非空内容。
clone_expected_repository() {
  local target_preexisted=0
  [[ -e "$SIBLING_TARGET" ]] && target_preexisted=1

  if [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" == "1" ]]; then
    success_echo "Dry-run：计划创建/复用空目录并克隆 ${CLONE_URL}"
    gray_echo "目标目录：${SIBLING_TARGET}"
    exit 0
  fi

  if [[ "$target_preexisted" == "0" ]]; then
    mkdir "$SIBLING_TARGET" || die "无法创建同级空目录：${SIBLING_TARGET}"
    success_echo "已创建同级空目录：${SIBLING_TARGET}"
  elif ! directory_is_empty "$SIBLING_TARGET"; then
    die "克隆目标不是空目录，已停止以避免覆盖：${SIBLING_TARGET}"
  fi

  run_cmd "克隆 ${EXPECTED_DISPLAY_SLUG}" git clone "$CLONE_URL" "$SIBLING_TARGET" || die "仓库克隆失败；已保留现场，请根据日志检查网络或 Git 凭据。"
  repository_matches_expected "$SIBLING_TARGET" || die "克隆完成后 remote 校验失败：${SIBLING_TARGET}"
}
# 使用当前正确仓库，或切换到同级已存在/新克隆的官方仓库。
select_magic_resume_repository() {
  if repository_matches_expected "$INPUT_REPO_ROOT"; then
    REPO_ROOT="$INPUT_REPO_ROOT"
    success_echo "当前仓库校验通过：${MATCHED_REMOTE}"
  else
    warn_echo "当前仓库不是 ${EXPECTED_HTTPS_URL}，开始处理同级目录。"
    select_sibling_target
    if [[ "$SIBLING_TARGET_REQUIRES_CLONE" == "1" ]]; then
      clone_expected_repository
    else
      success_echo "已找到同级官方仓库，将直接复用：${SIBLING_TARGET}"
    fi
    REPO_ROOT="$SIBLING_TARGET"
  fi

  cd "$REPO_ROOT" || die "无法进入 magic-resume 仓库：${REPO_ROOT}"
  success_echo "已切换到 magic-resume 仓库：${REPO_ROOT}"
}
# 检查 macOS、Git、curl、lsof、nohup 和浏览器打开命令。
check_base_environment() {
  [[ "$(uname -s)" == Darwin ]] || die '该脚本仅支持macOS。'
  (( $# <= 1 )) || { error_echo '只接受一个明确仓库路径，未准备依赖。'; return 2; }
  local tool='' candidate="$(whence -p git 2>/dev/null)" result=1
  for tool in curl lsof nohup open; do command -v "$tool" >/dev/null 2>&1 || die "缺少系统命令：$tool"; done
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    result=0;jobs_fzf_bounded_probe "$candidate" --version </dev/null >/dev/null 2>&1 || result=$?
    case "$result" in 129|130|131|137|143) return "$result" ;; esac
    (( result != 0 )) || return 0
  fi
  local requested="${1:-${SOURCETREE_REPO_PATH:-${REPO:-$PWD}}}"
  requested="$(normalize_user_input_path "$requested")" || return $?
  [[ ! -f "$requested" ]] || requested="${requested:h}"
  [[ -d "$requested" ]] || { error_echo '原目标路径不存在，未准备Git/CLT。'; return 2; }
  [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" != 1 ]] || { error_echo 'Dry-run不准备Git/CLT。'; return 1; }
  if [[ "${IS_SOURCETREE_RUNTIME:-0}" == 1 || ! -t 0 || ! -t 2 ]]; then jobs_magic_handoff_required "${1:-}" || return $?; fi
  jobs_required_clt_tool git || return $?
  export PATH="${JOBS_REQUIRED_COMMAND:h}:$PATH";rehash
  command git --version </dev/null >/dev/null 2>&1 || return $?
}
# 按 Apple Silicon、Intel 和当前 PATH 顺序寻找 Homebrew。
find_brew() {
  jobs_brew_find
}
# 激活已安装 Homebrew 的真实 shellenv 和可执行路径。
activate_brew() {
  JOBS_HOMEBREW_BIN="$BREW_BIN"
  jobs_brew_activate
}
# 确认 Node.js 与 npm 可用；缺失时仅通过已有 Homebrew 安装。
ensure_node_runtime() {
  local result=0 node_result=1 npm_result=1
  NODE_BIN="$(whence -p node 2>/dev/null)";NPM_BIN="$(whence -p npm 2>/dev/null)"
  if [[ -n "$NODE_BIN" ]]; then node_result=0;jobs_fzf_bounded_probe "$NODE_BIN" --version </dev/null >/dev/null 2>&1 || node_result=$?;fi
  case "$node_result" in 129|130|131|137|143) return "$node_result" ;; esac
  if [[ -n "$NPM_BIN" ]]; then npm_result=0;jobs_fzf_bounded_probe "$NPM_BIN" --version </dev/null >/dev/null 2>&1 || npm_result=$?;fi
  case "$npm_result" in 129|130|131|137|143) return "$npm_result" ;; esac
  if (( node_result == 0 && npm_result == 0 )); then return 0;fi
  [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" != 1 ]] || { error_echo 'Dry-run不安装或修复Node/npm。'; return 1; }
  if [[ "${IS_SOURCETREE_RUNTIME:-0}" == 1 || ! -t 0 || ! -t 2 ]]; then jobs_magic_handoff_required || return $?;fi
  jobs_required_clt_tool git || return $?
  jobs_required_brew_package node formula || return $?
  local prefix="$("$JOBS_HOMEBREW_BIN" --prefix node)" || return $?
  export PATH="$prefix/bin:$PATH";rehash
  NODE_BIN="$(whence -p node 2>/dev/null)";NPM_BIN="$(whence -p npm 2>/dev/null)"
  [[ -n "$NODE_BIN" && -n "$NPM_BIN" ]] || return 1
  jobs_fzf_bounded_probe "$NODE_BIN" --version </dev/null >/dev/null 2>&1 || return $?
  jobs_fzf_bounded_probe "$NPM_BIN" --version </dev/null >/dev/null 2>&1 || return $?
}
# 把 npm 全局可执行目录补入当前 PATH。
refresh_npm_global_path() {
  local npm_prefix="$($NPM_BIN prefix -g 2>/dev/null || true)"
  if [[ -n "$npm_prefix" && -d "${npm_prefix}/bin" ]]; then
    export PATH="${npm_prefix}/bin:$PATH"
  fi
  hash -r 2>/dev/null || true
}
# 仅解析公网出口地区，不输出或保存 IP。
jobs_download_region() {
  local trace code=0
  JOBS_ROUTE_REGION="${JOBS_DOWNLOAD_REGION:-}"
  if [ -z "$JOBS_ROUTE_REGION" ]; then
    trace="$(curl -q -fsS --proto '=https' --connect-timeout 2 --max-time 3 --max-filesize 4096 \
      https://www.cloudflare.com/cdn-cgi/trace 2>/dev/null)" || code=$?
    [ "$code" -lt 128 ] || return "$code"
    if [ "$code" -eq 0 ]; then
      JOBS_ROUTE_REGION="$(printf '%s\n' "$trace" | LC_ALL=C awk '/^loc=/{n++; if ($0 ~ /^loc=[A-Z][A-Z]$/) c=substr($0,5)} END{if (n==1) print c}')"
    fi
  fi
  case "$JOBS_ROUTE_REGION" in
    CN|cn) JOBS_ROUTE_REGION=CN ;;
    XX|T1|'') JOBS_ROUTE_REGION=unknown ;;
    [A-Z][A-Z]|overseas|OVERSEAS) JOBS_ROUTE_REGION=overseas ;;
    *) JOBS_ROUTE_REGION=unknown ;;
  esac
}
# 只查询公网出口地区。包索引做小流量传输探测，失败不重放安装命令。
jobs_package_source() {
  local official="$1" mirror="$2" probe="$3" region
  local origin rate best=0 code
  JOBS_PACKAGE_SOURCE=''
  command -v curl >/dev/null 2>&1 || return 0
  jobs_download_region || return $?
  region="$JOBS_ROUTE_REGION"
  case "$region" in CN) set -- "$mirror" "$official" ;; *) set -- "$official" ;; esac
  for origin in "$@"; do
    code=0
    rate="$( { curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 2 --max-time 4 \
      --max-filesize 1048576 --speed-limit 32768 --speed-time 3 \
      --write-out '\n%{http_code} %{size_download} %{speed_download} %{time_starttransfer}\n' \
      "$origin/$probe" 2>/dev/null || printf '\nFAILED %s\n' "$?"; } | LC_ALL=C awk '
        /"name"[[:space:]]*:/ || /<a [^>]*href=.*(whl|tar\.gz)/ || /^v[0-9]+\.[0-9]+\.[0-9]+/ {valid=1}
        END{if ($1=="FAILED") exit $2; if (valid && $1==200 && $2>0 && $3>0) print int(($2<16384 && $4<1) ? 65536 : $3)}')" || code=$?
    [ "$code" -lt 128 ] || return "$code"
    [ "$code" -eq 0 ] || continue
    case "$rate" in ''|*[!0-9]*) continue ;; esac
    if [ "$rate" -gt "$best" ]; then best="$rate"; JOBS_PACKAGE_SOURCE="$origin"; fi
    if [ "$rate" -ge 32768 ]; then break; fi
  done
  printf '下载出口 %s · %s\n' "$region" "${JOBS_PACKAGE_SOURCE:-未取得有效样本，沿用原配置}" | jobs_url_stream >&2
}
# 显式源、认证和离线设置留给包管理器处理。当前进程只传递已验证的公开源。
jobs_npm_source() {
  local package="$1" npm_cli="${2:-npm}" settings
  JOBS_PACKAGE_SOURCE=''
  [ -z "${npm_config_registry+x}${NPM_CONFIG_REGISTRY+x}${YARN_NPM_REGISTRY_SERVER+x}${COREPACK_NPM_REGISTRY+x}${NPM_TOKEN+x}${NODE_AUTH_TOKEN+x}" ] || return 0
  [ ! -f .yarnrc.yml ] && [ ! -f .yarnrc ] || return 0
  settings="$("$npm_cli" config list 2>/dev/null)" || return 0
  if printf '%s\n' "$settings" | LC_ALL=C grep -Ei '^[^;]*(registry|_auth|token|offline|proxy)[[:space:]]*=' >/dev/null; then return 0; fi
  jobs_package_source https://registry.npmjs.org https://registry.npmmirror.com "$package/latest"
}
jobs_npm_run() (
  local package="$1" npm_cli="${2:-npm}"
  shift
  case "$npm_cli" in sudo|*pnpm|*corepack|*npx) npm_cli=npm ;; esac
  jobs_npm_source "$package" "$npm_cli" || return $?
  if [ -n "$JOBS_PACKAGE_SOURCE" ]; then
    if [ "$1" = sudo ]; then "$@" --registry="$JOBS_PACKAGE_SOURCE/"; return $?; fi
    export npm_config_registry="$JOBS_PACKAGE_SOURCE/"
    case "$1" in *corepack) export COREPACK_NPM_REGISTRY="$JOBS_PACKAGE_SOURCE" ;; esac
  fi
  "$@"
)

# 读取项目声明并保证 pnpm 可用，避免 Sourcetree 的精简 PATH 找不到命令。
ensure_pnpm_runtime() {
  local wanted='' version='' result=0 corepack='' prefix='' registry=''
  PACKAGE_MANAGER_SPEC="$("$NODE_BIN" -e 'const fs=require("fs");const p=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));process.stdout.write(p.packageManager||"")' "$REPO_ROOT/package.json")" || return $?
  [[ "$PACKAGE_MANAGER_SPEC" == pnpm@* ]] || { error_echo 'packageManager未明确pnpm版本，未猜latest或改工程声明。'; return 2; }
  wanted="${PACKAGE_MANAGER_SPEC#pnpm@}";wanted="${wanted%%+*}"
  [[ "$wanted" =~ '^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]+)?$' ]] || { error_echo 'packageManager不是可验证的精确pnpm版本，未安装其它版本。'; return 2; }
  PNPM_BIN="$(whence -p pnpm 2>/dev/null)"
  if [[ -n "$PNPM_BIN" ]]; then
    version="$(jobs_fzf_bounded_probe "$PNPM_BIN" --version </dev/null 2>/dev/null)" || result=$?
    case "$result" in 129|130|131|137|143) return "$result" ;; esac
    if (( result == 0 )) && [[ "$version" == "$wanted" ]]; then return 0;fi
  fi
  [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" != 1 ]] || { error_echo "Dry-run未准备工程明确pnpm：$PACKAGE_MANAGER_SPEC"; return 1; }
  if [[ "${IS_SOURCETREE_RUNTIME:-0}" == 1 || ! -t 0 || ! -t 2 ]]; then jobs_magic_handoff_required || return $?;fi
  corepack="$(whence -p corepack 2>/dev/null)";result=1
  if [[ -n "$corepack" ]]; then result=0;jobs_fzf_bounded_probe "$corepack" --version </dev/null >/dev/null 2>&1 || result=$?;fi
  case "$result" in 129|130|131|137|143) return "$result" ;; esac
  prefix="${XDG_DATA_HOME:-$HOME/.local/share}/JobsMagicResume/tools"
  [[ "$prefix" == /* && "$prefix" != / ]] || return 2
  if (( result != 0 )); then
    registry="$("$NPM_BIN" config get registry)" || return $?
    jobs_fzf_note "Corepack来源：$(print -r -- "$registry" | jobs_required_sanitize)；仅工具目录：$prefix/corepack，不覆盖系统npm全局目录。" || return $?
    jobs_required_acquire '必要Corepack' jobs_npm_run corepack "$NPM_BIN" install --prefix "$prefix/corepack" corepack || return $?
    corepack="$prefix/corepack/node_modules/.bin/corepack"
    [[ -x "$corepack" ]] || return 1
    jobs_fzf_bounded_probe "$corepack" --version </dev/null >/dev/null 2>&1 || return $?
  fi
  jobs_required_acquire "工程精确pnpm：$PACKAGE_MANAGER_SPEC" jobs_npm_run pnpm "$corepack" prepare "$PACKAGE_MANAGER_SPEC" || return $?
  /bin/mkdir -p "$prefix/bin" || return $?
  "$corepack" enable --install-directory "$prefix/bin" pnpm || return $?
  PNPM_BIN="$prefix/bin/pnpm"
  [[ -x "$PNPM_BIN" ]] || return 1
  version="$(jobs_fzf_bounded_probe "$PNPM_BIN" --version </dev/null 2>/dev/null)" || return $?
  [[ "$version" == "$wanted" ]] || { error_echo 'Corepack准备后pnpm仍不匹配packageManager，未安装工程依赖或启动服务。'; return 1; }
  success_echo "pnpm已复检：$version；$PNPM_BIN"
}
# 核对仓库 remote 和快速开始所需的关键项目文件。
validate_magic_resume_project() {
  repository_matches_expected "$REPO_ROOT" || die "目标目录 remote 已变化，不再是 ${EXPECTED_HTTPS_URL}。"
  [[ -f "$REPO_ROOT/package.json" ]] || die "仓库缺少 package.json：${REPO_ROOT}"
  [[ -f "$REPO_ROOT/pnpm-lock.yaml" ]] || die "仓库缺少 pnpm-lock.yaml：${REPO_ROOT}"
  grep -Fq '"dev"' "$REPO_ROOT/package.json" || die "package.json 缺少 dev 脚本。"
  success_echo "magic-resume 项目结构检查通过。"
}
# 按官方 README 执行 pnpm install；Dry-run 只展示命令。
install_project_dependencies() {
  if [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" == "1" ]]; then
    success_echo "Dry-run：计划在 ${REPO_ROOT} 执行 pnpm install。"
    return 0
  fi
  run_cmd "安装 magic-resume 项目依赖" jobs_npm_run pnpm "$PNPM_BIN" install || die "pnpm install 执行失败。"
}
# 返回当前监听 3000 端口的进程 ID。
port_listener_pids() {
  lsof -nP -tiTCP:"$LOCAL_PORT" -sTCP:LISTEN 2>/dev/null || true
}
# 核验全部监听进程均为当前仓库 Vite dev，避免 IPv4 / IPv6 混合占用误判。
listener_belongs_to_repository() {
  local pids_output="$(port_listener_pids)"
  local listener_pid="" listener_cwd="" selected_pid=""

  [[ -n "$pids_output" ]] || return 1
  for listener_pid in ${(f)pids_output}; do
    [[ "$listener_pid" == <-> ]] || return 1
    listener_cwd="$(lsof -a -p "$listener_pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -n 1)"
    [[ -n "$listener_cwd" ]] || return 1
    listener_cwd="$(cd "$listener_cwd" 2>/dev/null && pwd -P || true)"
    [[ "$listener_cwd" == "$REPO_ROOT" ]] || return 1
    process_is_vite_dev_server "$listener_pid" || return 1
    [[ -n "$selected_pid" ]] || selected_pid="$listener_pid"
  done
  [[ -n "$selected_pid" ]] || return 1
  print -r -- "$selected_pid"
}
# 检查监听进程命令是否明确属于 Vite 开发服务器。
process_is_vite_dev_server() {
  local process_executable="$(ps -p "$1" -o comm= 2>/dev/null || true)"
  local process_command="$(ps -p "$1" -o command= 2>/dev/null || true)"
  local vite_entry="${REPO_ROOT}/node_modules/vite/bin/vite.js"
  local node_prefix="" candidate="" expected_prefix="" arguments="" subcommand=""
  local -a node_prefixes=("$process_executable" "${process_executable:t}")
  local -a vite_entries=("$vite_entry" "${vite_entry:A}" "${REPO_ROOT}/node_modules/.bin/../vite/bin/vite.js")

  [[ "${process_executable:t}" == node && -f "$vite_entry" ]] || return 1
  if [[ -n "$NODE_BIN" ]]; then
    node_prefixes+=("$NODE_BIN" "${NODE_BIN:A}")
  fi
  for node_prefix in "${node_prefixes[@]}"; do
    [[ -n "$node_prefix" ]] || continue
    for candidate in "${vite_entries[@]}"; do
      expected_prefix="${node_prefix} ${candidate} "
      [[ "$process_command" == "$expected_prefix"* ]] || continue
      arguments="${process_command#"$expected_prefix"}"
      subcommand="${arguments%%[[:space:]]*}"
      [[ "$subcommand" == dev || "$subcommand" == serve ]] && return 0
    done
  done
  return 1
}
# 读取脚本上次记录的实际监听进程 PID，并过滤过期或非法内容。
read_managed_server_pid() {
  local managed_pid=""
  [[ -f "$DEV_SERVER_PID_FILE" ]] || return 1
  managed_pid="$(sed -n '1p' "$DEV_SERVER_PID_FILE" 2>/dev/null | tr -d '[:space:]')"
  [[ "$managed_pid" == <-> ]] || return 1
  print -r -- "$managed_pid"
}
# 检查本地首页是否已经返回可接受的 HTTP 响应。
server_is_ready() {
  curl --silent --show-error --fail --max-time 2 --output /dev/null "$LOCAL_URL" 2>/dev/null
}
# 在限定时间内等待后台开发服务器就绪。
wait_for_development_server() {
  local max_seconds="${1:-60}"
  local elapsed=0

  while [[ "$elapsed" -lt "$max_seconds" ]]; do
    server_is_ready && return 0
    sleep 1
    elapsed=$((elapsed + 1))
  done
  return 1
}
# 停止当前仓库未由本脚本托管的前台 Vite 服务，为后台重启释放端口。
stop_unmanaged_vite_server() {
  local listener_pid="$1"
  local elapsed=0

  process_is_vite_dev_server "$listener_pid" || die "3000 端口进程属于当前仓库，但不是可确认的 Vite dev；脚本不会结束该进程。"
  warn_echo "检测到当前仓库的前台/未托管 Vite 服务：PID ${listener_pid}"
  warn_echo "将发送 TERM 并重新后台启动，保证关闭终端后服务仍可用。"
  kill "$listener_pid" 2>/dev/null || die "无法停止现有 Vite 服务：PID ${listener_pid}"

  while [[ "$elapsed" -lt 10 ]]; do
    [[ -z "$(port_listener_pids)" ]] && return 0
    sleep 1
    elapsed=$((elapsed + 1))
  done
  die "现有 Vite 服务在 10 秒内没有释放 3000 端口；脚本不会强制结束进程。"
}
# 判断 3000 端口能否启动；只复用本脚本记录的后台服务。
reuse_existing_server_if_possible() {
  local pids_output="$(port_listener_pids)"
  local owned_pid=""
  local managed_pid=""

  [[ -n "$pids_output" ]] || return 1
  owned_pid="$(listener_belongs_to_repository 2>/dev/null || true)"
  if [[ -n "$owned_pid" ]]; then
    managed_pid="$(read_managed_server_pid 2>/dev/null || true)"
    if [[ "$managed_pid" == "$owned_pid" ]]; then
      process_is_vite_dev_server "$owned_pid" || die "PID 文件对应的监听进程不是 Vite dev，停止复用。"
      info_echo "检测到本脚本托管的后台服务，正在确认可访问性：PID ${owned_pid}"
      wait_for_development_server 15 || die "已托管服务在 15 秒内未就绪。"
      SERVER_REUSED=1
      success_echo "已复用本脚本托管的 3000 端口服务。"
      return 0
    fi
    stop_unmanaged_vite_server "$owned_pid"
    return 1
  fi

  die "3000 端口已被其它目录的进程占用；为避免打开错误页面，脚本已停止。"
}
# 用 nohup、关闭标准输入和 zsh 作业脱离在后台启动 pnpm dev。
launch_development_server_in_background() {
  local dev_pid=""
  : > "$DEV_SERVER_LOG"

  cd "$REPO_ROOT" || die "无法进入项目目录启动服务：${REPO_ROOT}"
  NO_COLOR=1 FORCE_COLOR=0 CLICOLOR=0 ANSI_COLORS_DISABLED=1 npm_config_color=false \
    nohup "$PNPM_BIN" dev --port "$LOCAL_PORT" --strictPort </dev/null >"$DEV_SERVER_LOG" 2>&1 &!
  dev_pid="$!"
  [[ -n "$dev_pid" ]] || die "后台服务启动后未获得进程 ID。"
  print -r -- "$dev_pid" > "$DEV_SERVER_PID_FILE"
  success_echo "已在后台启动 pnpm dev：PID ${dev_pid}"
  gray_echo "关闭当前终端或 Sourcetree 输出窗口不会停止该服务。"
  gray_echo "PID 文件：${DEV_SERVER_PID_FILE}"
  gray_echo "服务日志：${DEV_SERVER_LOG}"
}
# 用真正监听 3000 端口的子进程 PID 更新停止服务所需的 PID 文件。
record_server_listener_pid() {
  local listener_pid="$(listener_belongs_to_repository 2>/dev/null || true)"
  [[ -n "$listener_pid" ]] && process_is_vite_dev_server "$listener_pid" || return 1
  print -r -- "$listener_pid" > "$DEV_SERVER_PID_FILE"
  success_echo "已记录 3000 端口监听进程：PID ${listener_pid}"
}
# 启动或复用开发服务器；Dry-run 不创建进程。
start_or_reuse_development_server() {
  if [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" == "1" ]]; then
    success_echo "Dry-run：计划后台执行 pnpm dev，并等待 ${LOCAL_URL}。"
    return 0
  fi
  reuse_existing_server_if_possible && return 0
  launch_development_server_in_background
  wait_for_development_server 60 || die "开发服务器在 60 秒内未就绪，请查看服务日志：${DEV_SERVER_LOG}"
  record_server_listener_pid || die "端口响应未归属于当前仓库的 Vite dev，停止打开页面；请查看服务日志。"
  success_echo "开发服务器已经就绪：${LOCAL_URL}"
}
# 使用系统默认浏览器打开 localhost；Dry-run 只展示地址。
open_magic_resume_in_browser() {
  if [[ "${JOBS_MAGIC_RESUME_DRY_RUN:-0}" == "1" ]]; then
    success_echo "Dry-run：计划使用默认浏览器打开 ${LOCAL_URL}。"
    return 0
  fi
  open "$LOCAL_URL" || die "无法使用默认浏览器打开 ${LOCAL_URL}。"
  success_echo "已使用默认浏览器打开：${LOCAL_URL}"
}
# 汇总仓库、后台进程和日志位置。
finish_script() {
  highlight_echo "============================== 执行完成 =============================="
  success_echo "magic-resume 仓库：${REPO_ROOT}"
  success_echo "访问地址：${LOCAL_URL}"
  [[ "$SERVER_REUSED" == "1" ]] && gray_echo "服务状态：复用当前仓库已有进程。"
  gray_echo "业务日志：${LOG_FILE}"
  gray_echo "服务日志：${DEV_SERVER_LOG}"
  highlight_echo "======================================================================"
}
# 编排脚本自述、仓库选择、环境配置、依赖安装和后台启动流程。
typeset -ga JOBS_MAGIC_ORIGINAL_ARGS=("$@")
# JOBS_MAGIC_REQUIRED_BEGIN
# Homebrew 条件准备，来源为本轮现行 Jobs 自维护实现。
jobs_brew_note() {
  jobs_prompt_output print -u2 -r -- "ℹ $*"
  if [[ "${_JOBS_ENV_LOG_READY:-0}" == 1 && -n "${LOG_FILE:-}" ]]; then
    print -r -- "ℹ $*" >> "$LOG_FILE"
  fi
  return 0
}
# 验证候选能够执行；共享安装只读不代表未安装。
jobs_brew_candidate_ok() {
  local candidate="$1" prefix
  [[ -n "$candidate" && -x "$candidate" ]] || return 1
  HOMEBREW_NO_AUTO_UPDATE=1 "$candidate" --version >/dev/null 2>&1 || return 1
  prefix="$("$candidate" --prefix 2>/dev/null)" || return 1
  [[ "$prefix" == /* && -d "$prefix" ]]
}
# 发现既有健康安装，不以目录可写性决定是否重新安装。
jobs_brew_find() {
  local candidate
  local -a candidates
  candidates=("${JOBS_HOMEBREW_BIN:-}" "$(command -v brew 2>/dev/null)" /opt/homebrew/bin/brew /usr/local/bin/brew
    "${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}/bin/brew" "$HOME/.homebrew/bin/brew")
  for candidate in "${candidates[@]}"; do
    if jobs_brew_candidate_ok "$candidate"; then
      print -r -- "$candidate"
      return 0
    fi
  done
  return 1
}
# 计算官方系统目录；实际支持范围和授权交由官方安装器处理。
jobs_brew_system_prefix() {
  case "$(/usr/bin/uname -m)" in
    arm64) print -r -- /opt/homebrew ;;
    *) print -r -- /usr/local ;;
  esac
}
# 缺失时强提示选择安装路径；YES 只表示选择系统目录，不验证密码或权限。
jobs_brew_choose_installation() {
  local answer="" system_prefix="$(jobs_brew_system_prefix)"
  if [[ ! -t 0 || ! -t 2 || "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]]; then
    jobs_brew_note "缺少 Homebrew，需要人工选择安装路径；请在可交互终端重新运行，未执行安装。"
    return 1
  fi
  print -u2 -r -- "⚠ Homebrew 尚未就绪，必须先选择安装路径："
  print -u2 -r -- "1、输入精确大写 YES：选择系统标准目录 $system_prefix（Apple Silicon：/opt/homebrew；Intel：/usr/local）。"
  print -u2 -r -- "   这表示你准备向系统目录安装；官方安装器可能随后要求管理员密码，并自行验证权限。"
  jobs_prompt_output print -u2 -r -- "2、其它输入或直接回车：选择用户目录 ${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}，不使用 sudo；有管理员权限也可选此路径。"
  print -u2 -r -- "本步骤只选择路径，不收集或验证密码；选定路径失败就停止，不自动切换。按 Ctrl+C 取消整个任务。"
  print -u2 -n -r -- "$(jobs_prompt_render "➤ 安装路径选择：")"
  if ! IFS= read -r answer; then
    jobs_brew_note "输入已取消或结束，停止安装。"
    return 1
  fi
  if [[ "$answer" == YES ]]; then
    typeset -g JOBS_HOMEBREW_INSTALL_MODE=system
  else
    typeset -g JOBS_HOMEBREW_INSTALL_MODE=user
  fi
}
# 持续获取临时网络失败；只尝试已声明官方地址，确定错误和取消立即停止。
jobs_brew_download_file() {
  local destination="$1" description="$2" download_url attempt download_result=1 http_code
  local retry_round=0 retry_delay=1 round_has_retryable=0
  local -a request_headers download_urls
  local -A blocked_urls
  shift 2
  download_urls=("$@")
  (( ${#download_urls} > 0 )) || { jobs_brew_note '没有已声明的官方获取地址。'; return 2; }
  while true; do
    (( retry_round += 1 ))
    round_has_retryable=0
    for download_url in "${download_urls[@]}"; do
      [[ -z "${blocked_urls[$download_url]:-}" ]] || continue
      request_headers=()
      if [[ "$download_url" == https://api.github.com/repos/Homebrew/install/contents/install.sh\?ref=HEAD ]]; then
        request_headers=(-H 'Accept: application/vnd.github.raw+json')
      fi
      for attempt in 1 2 3; do
        jobs_brew_note "下载${description}（第 $retry_round 轮，第 $attempt 次）：$download_url"
        download_result=0
        http_code="$(curl -q -fsSL --proto '=https' --proto-redir '=https' \
          --connect-timeout 10 --max-time 30 --speed-time 8 --speed-limit 4096 "${request_headers[@]}" \
          --write-out '%{http_code}' "$download_url" -o "$destination" \
          2> >(tee -a "${LOG_FILE:-/dev/null}" >&2))" || download_result=$?
        if (( download_result == 0 )); then
          return 0
        fi
        rm -f -- "$destination" || return 1
        jobs_brew_note "${description}下载失败：curl 退出码 $download_result，HTTP ${http_code:-未知}。"
        case "$download_result" in
          129|130|143) return "$download_result" ;;
          5|6|7|18|28|35|52|55|56) ;;
          22)
            if [[ "$http_code" != 408 && "$http_code" != 429 && "$http_code" != 5[0-9][0-9] ]]; then
              blocked_urls[$download_url]=1
              break
            fi
            ;;
          *) blocked_urls[$download_url]=1; break ;;
        esac
        if (( attempt < 3 )); then
          jobs_brew_note '临时连接失败，1 秒后重试同一官方地址；Ctrl+C 可取消。'
          sleep 1 || return $?
        fi
      done
      if [[ -z "${blocked_urls[$download_url]:-}" ]]; then
        round_has_retryable=1
      fi
      jobs_brew_note '当前地址尚未取得可用响应；如有下一已声明官方地址，将按原顺序尝试，安装目录不变。'
    done
    if (( round_has_retryable == 0 )); then
      jobs_brew_note "获取${description}遇到确定错误，停止；未执行安装。日志：${LOG_FILE:-终端输出}。"
      return "$download_result"
    fi
    jobs_brew_note "官方来源暂时不可用，${retry_delay} 秒后继续下一轮；不设总次数或总时长上限，按 Ctrl+C 取消。"
    sleep "$retry_delay" || return $?
    if (( retry_delay < 30 )); then
      retry_delay=$(( retry_delay * 2 ))
      (( retry_delay <= 30 )) || retry_delay=30
    fi
  done
}
# 校验官方安装脚本后仅执行一次，下载失败与安装失败分别报告。
jobs_brew_install_system() {
  local installer system_prefix="$(jobs_brew_system_prefix)" installer_result=0
  command -v curl >/dev/null 2>&1 || { jobs_brew_note "缺少 curl，无法获取官方安装器。"; return 1; }
  installer="$(mktemp "${TMPDIR:-/tmp}/jobs-homebrew-install.XXXXXX")" || return 1
  if jobs_brew_installer > "$installer" || {
    installer_result=$?
    case "$installer_result" in 65|129|130|143) /bin/rm -f -- "$installer"; return "$installer_result" ;; esac
    installer_result=0
    jobs_brew_download_file "$installer" 'Homebrew 官方安装器' \
      https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
      'https://api.github.com/repos/Homebrew/install/contents/install.sh?ref=HEAD'
  }; then
    if [[ ! -s "$installer" || "$(head -n 1 "$installer")" != '#!/bin/bash' ]] || ! /bin/bash -n "$installer"; then
      rm -f -- "$installer"
      jobs_brew_note '官方安装器响应为空或内容校验失败（可能是 HTML / JSON 错误页）；未执行安装。'
      return 1
    fi
  else
    installer_result=$?
    rm -f -- "$installer"
    jobs_brew_note "系统目录安装器下载失败（curl 退出码 $installer_result）；尚未执行安装，不自动切换安装路径。"
    return "$installer_result"
  fi
  /bin/bash "$installer" || installer_result=$?
  rm -- "$installer"
  if (( installer_result != 0 )); then
    jobs_brew_note "系统目录安装失败（退出码 $installer_result）；停止，不自动切换安装路径。"
    return "$installer_result"
  fi
  typeset -g JOBS_HOMEBREW_BIN="$system_prefix/bin/brew"
  jobs_brew_candidate_ok "$JOBS_HOMEBREW_BIN" || { jobs_brew_note "官方安装器结束后未找到健康 Homebrew：$JOBS_HOMEBREW_BIN"; return 1; }
}
# 只终止本次获取或等待创建的子进程树，不碰其它 SDK 写者。
jobs_brew_stop_acquisition_tree() {
  local root="$1" child=""
  for child in $(/usr/bin/pgrep -P "$root" 2>/dev/null); do
    jobs_brew_stop_acquisition_tree "$child"
  done
  /bin/kill -TERM "$root" 2>/dev/null || true
  /bin/kill -KILL "$root" 2>/dev/null || true
}
# 在本轮私有暂存目录持续获取固定官方 tag，复用已收对象；不重放安装。
jobs_brew_fetch_release() {
  setopt LOCAL_OPTIONS LOCAL_TRAPS NO_ERREXIT
  local git_bin="$1" release_tag="$2" stage="$3" target="${3}/brew"
  local attempt_log="${3}/git-fetch-attempt.log" history="${3}/git-fetch-history.log"
  local attempt=1 result=0 delay=1 task_pid="" interrupted=0 failure=""
  [[ "$release_tag" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' && "$stage" == /* &&
     "${stage:t}" == .jobs-homebrew.* && -d "$stage" && ! -L "$stage" && ! -e "$target" && ! -L "$target" ]] || {
    jobs_brew_note 'Homebrew 获取版本或私有暂存路径无效，未执行 Git 获取。'
    return 2
  }
  "$git_bin" init --quiet "$target" || { result=$?; jobs_brew_note "Homebrew 暂存仓初始化失败（$result）：$target"; return "$result"; }
  "$git_bin" -C "$target" remote add origin https://github.com/Homebrew/brew.git || return $?
  trap 'interrupted=130; [[ -z "$task_pid" ]] || jobs_brew_stop_acquisition_tree "$task_pid"' INT
  trap 'interrupted=143; [[ -z "$task_pid" ]] || jobs_brew_stop_acquisition_tree "$task_pid"' TERM
  trap 'interrupted=129; [[ -z "$task_pid" ]] || jobs_brew_stop_acquisition_tree "$task_pid"' HUP
  while true; do
    local release_remote=origin release_ref="refs/tags/$release_tag"
    jobs_brew_release_route "$release_tag" "$attempt"
    jobs_brew_note "获取 Homebrew 官方版本 $release_tag（第 $attempt 次）：$release_remote → $target；失败自动重试，Ctrl+C 取消。"
    : > "$attempt_log" || return 1
    print -r -- "━━ Homebrew $release_tag：第 $attempt 次 ━━" >> "$history" || return 1
    (
      local -a acquisition_statuses
      LC_ALL=C GIT_TERMINAL_PROMPT=0 "$git_bin" -C "$target" -c color.ui=false \
        -c http.lowSpeedLimit=32768 -c http.lowSpeedTime=25 fetch --progress --depth 1 "$release_remote" "$release_ref" 2>&1 |
        jobs_prompt_tee "$history" | jobs_prompt_tee "${LOG_FILE:-/dev/null}" | jobs_prompt_tee "$attempt_log" >&2
      acquisition_statuses=("${pipestatus[@]}")
      (( acquisition_statuses[2] == 0 && acquisition_statuses[3] == 0 && acquisition_statuses[4] == 0 )) || exit 74
      exit "${acquisition_statuses[1]}"
    ) <&0 &
    task_pid=$!
    result=0
    wait "$task_pid" || result=$?
    task_pid=""
    (( interrupted == 0 )) || return "$interrupted"
    jobs_brew_note "Homebrew $release_tag 获取第 $attempt 次退出码：$result。"
    if (( result == 0 )); then
      "$git_bin" -C "$target" checkout --quiet --detach FETCH_HEAD || return $?
      return 0
    fi
    case "$result" in
      74) jobs_brew_note "Homebrew 获取日志写入失败，停止；请检查磁盘空间、路径和权限。"; return 74 ;;
      129|130|131|137|143|126|127) return "$result" ;;
    esac
    failure="$(/usr/bin/tail -c 65536 "$attempt_log")" || return 1
    if [[ "$release_remote" != origin ]] && print -r -- "$failure" | /usr/bin/grep -Eqi "not our ref|couldn.t find remote ref|repository .* not found|returned error: (403|404)"; then
      jobs_brew_note '镜像未同步该版本，改用下一条来源。'
      (( attempt += 1 ))
      continue
    fi
    if print -r -- "$failure" | /usr/bin/grep -Eqi \
      'Permission denied|Operation not permitted|No space left on device|Read-only file system|File exists|already exists and is not an empty directory|Bad CPU type|Exec format error|unknown option|unrecognized option|invalid argument|couldn.t find remote ref|Remote branch .* not found|repository .* not found|Authentication failed|could not read Username|terminal prompts disabled|HTTP[^[:cntrl:]]*(401|403|404)|returned error: (401|403|404)|SSL certificate problem|certificate verify failed|unable to get local issuer certificate'; then
      jobs_brew_note "Homebrew 官方版本获取遇到本地、认证、证书或版本确定错误（$result），已停止；请核对日志：${LOG_FILE:-$history}。"
      return "$result"
    fi
    jobs_brew_note "Homebrew 网络获取尚未完成，保留本轮已收对象，${delay} 秒后继续；不设总次数或总时长上限，Ctrl+C 取消。"
    sleep "$delay" &
    task_pid=$!
    wait "$task_pid" || { result=$?; (( interrupted == 0 )) || return "$interrupted"; return "$result"; }
    task_pid=""
    (( interrupted == 0 )) || return "$interrupted"
    (( attempt += 1 ))
    (( delay >= 30 )) || delay=$(( delay * 2 ))
    (( delay <= 30 )) || delay=30
  done
}
# 获取固定官方稳定版本到用户目录；不覆盖非空目录，不调用 sudo。
jobs_brew_install_user() {
  local prefix="${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}" stage release_tag git_bin release_result=0
  [[ "$prefix" == /* && "$prefix" != / && "$prefix" != *[[:space:]:]* ]] || {
    jobs_brew_note "Homebrew 用户前缀须为不含空白或冒号的绝对目录：$prefix"
    return 1
  }
  if [[ -L "$prefix" || ( -e "$prefix" && ! -d "$prefix" ) || ( -d "$prefix" && -n "$(ls -A "$prefix" 2>/dev/null)" ) ]]; then
    jobs_brew_note "用户安装目标非空或不是普通目录，不覆盖：$prefix"
    return 1
  fi
  local git_health=1 locate_result=0 git_candidate="" selected_developer="" clt_result=0 clt_diagnostic=""
  git_bin="$(command -v git 2>/dev/null)"
  # /usr/bin/git 可能只是CLT占位器；先查询真实工具，避免健康检查自行弹出安装窗口。
  if [[ "$git_bin" == /usr/bin/git || -z "$git_bin" ]]; then
    git_bin="$(/usr/bin/xcrun --find git 2>/dev/null)" || locate_result=$?
    case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
  fi
  if [[ -n "$git_bin" && -x "$git_bin" ]]; then
    git_health=0;"$git_bin" --version >/dev/null 2>&1 || git_health=$?
    case "$git_health" in 129|130|131|137|143) return "$git_health" ;; esac
  fi
  if (( git_health != 0 )); then
    [[ -z "${DEVELOPER_DIR:-}" ]] || { jobs_brew_note '显式DEVELOPER_DIR没有健康Git，保留用户开发目录，未自动改全局选择。'; return 1; }
    locate_result=0
    selected_developer="$(/usr/bin/xcode-select -p 2>/dev/null)" || locate_result=$?
    case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
    if [[ -n "$selected_developer" && -d "$selected_developer" ]]; then
      jobs_brew_note "既有开发目录未提供健康Git：$selected_developer；可能是许可、版本或本地文件阻塞，未反复安装或改全局xcode-select。"
      return 1
    fi
    if [[ "${DRY_RUN:-0}" == 1 || "${CHECK_ONLY:-0}" == 1 || ! -t 0 || ! -t 2 || "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]] ||
       env | LC_ALL=C /usr/bin/grep -qiE '^(SOURCETREE|SOURCE_TREE)'; then
      jobs_brew_note '用户目录Homebrew需要健康Git；当前为只读或非交互入口，未打开CLT安装窗口或写安装目标。'
      return 1
    fi
    jobs_brew_note '当前已选用户目录Homebrew安装需要Apple Command Line Tools的Git；只打开一次原生安装窗口，许可由本人处理，当前流程持续复检，Ctrl+C停止。' || return $?
    clt_diagnostic="$(/usr/bin/xcode-select --install 2>&1)" || clt_result=$?
    jobs_brew_note "$clt_diagnostic" || return $?
    if (( clt_result != 0 )) && [[ "$clt_diagnostic" != *'already being installed'* && "$clt_diagnostic" != *'正在安装'* ]]; then return "$clt_result"; fi
    while true; do
      locate_result=0
      git_candidate="$(/usr/bin/xcrun --find git 2>/dev/null)" || locate_result=$?
      case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
      if [[ -n "$git_candidate" && -x "$git_candidate" ]]; then
        git_health=0;"$git_candidate" --version >/dev/null 2>&1 || git_health=$?
        case "$git_health" in 129|130|131|137|143) return "$git_health" ;; esac
        if (( git_health == 0 )); then git_bin="$git_candidate";break;fi
      fi
      jobs_brew_note '等待Apple CLT提供健康Git；不会重复打开窗口，Ctrl+C停止。' || return $?
      /bin/sleep 3 || return $?
    done
  fi
  command -v curl >/dev/null 2>&1 || { jobs_brew_note "缺少 curl，无法获取官方稳定版本。"; return 1; }
  export HOMEBREW_NO_SUDO=1
  mkdir -p "${prefix:h}" || return 1
  stage="$(mktemp -d "${prefix:h}/.jobs-homebrew.XXXXXX")" || return 1
  if jobs_brew_download_file "$stage/release.json" 'Homebrew 官方稳定版本' \
      https://api.github.com/repos/Homebrew/brew/releases/latest; then
    release_result=0
  else
    release_result=$?
    rm -r -- "$stage"
    jobs_brew_note "获取官方稳定版本已停止（退出码 $release_result），未执行安装。"
    return "$release_result"
  fi
  release_tag="$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([0-9][0-9.]*\)".*/\1/p' "$stage/release.json" | head -n 1)"
  if [[ ! "$release_tag" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    rm -r -- "$stage"
    jobs_brew_note '官方版本响应无有效 tag，停止；不重试版本解析或执行安装。'
    return 1
  fi
  if jobs_brew_fetch_release "$git_bin" "$release_tag" "$stage"; then
    release_result=0
  else
    release_result=$?
    rm -r -- "$stage"
    jobs_brew_note "Homebrew 官方版本获取已停止（退出码 $release_result），未执行安装。"
    return "$release_result"
  fi
  if ! "$git_bin" -C "$stage/brew" checkout -b stable ||
     ! "$git_bin" -C "$stage/brew" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' ||
     ! mkdir -p "$stage/brew/Cellar" "$stage/brew/Caskroom" "$stage/brew/etc" "$stage/brew/var"; then
    rm -r -- "$stage"
    jobs_brew_note "Homebrew 用户目录初始化失败，停止安装。"
    return 1
  fi
  # 空目录也只在下载成功后移除，避免提前改动用户的目标目录。
  if [[ -d "$prefix" ]] && ! rmdir -- "$prefix"; then
    rm -r -- "$stage"
    return 1
  fi
  if ! mv "$stage/brew" "$prefix"; then
    rm -r -- "$stage"
    return 1
  fi
  rm -r -- "$stage"
  typeset -g JOBS_HOMEBREW_BIN="$prefix/bin/brew"
  jobs_brew_candidate_ok "$JOBS_HOMEBREW_BIN" || { jobs_brew_note "用户目录安装后复检失败：$prefix"; return 1; }
}
# 激活当前进程并验证 Ruby 命令层；只有新安装才持久化 shellenv。
jobs_brew_activate() {
  local brew_env
  brew_env="$("$JOBS_HOMEBREW_BIN" shellenv)" || return 1
  eval "$brew_env" || return 1
  typeset -g JOBS_HOMEBREW_PREFIX="$("$JOBS_HOMEBREW_BIN" --prefix)"
  export PATH="$JOBS_HOMEBREW_PREFIX/bin:$JOBS_HOMEBREW_PREFIX/sbin:$PATH"
  rehash
  HOMEBREW_NO_AUTO_UPDATE=1 "$JOBS_HOMEBREW_BIN" config >/dev/null || { jobs_brew_note "Homebrew 命令层复检失败，停止后续业务。"; return 1; }
  if [[ "${1:-}" == installed ]]; then
    if [[ "${JOBS_HOMEBREW_INSTALL_MODE:-}" == user && -z "${HOMEBREW_CASK_OPTS:-}" ]]; then
      export HOMEBREW_CASK_OPTS="--appdir=$HOME/Applications"
    fi
    # 只刷新本次进程，不向用户 Shell 启动文件写入持久配置。
    :
  fi
}
# 用户取消保持信号退出码，其它安装失败沿用原入口失败状态。
jobs_brew_stop_failed_install() {
  case "$1" in
    129|130|143) exit "$1" ;;
    *) exit 1 ;;
  esac
}
# 编排既有健康复用和已选安装路径，失败保留原生取消状态。
jobs_brew_install_or_exit() {
  local installed=""
  if [[ "${DRY_RUN:-0}" == 1 ]]; then
    jobs_brew_note "演练：Homebrew 系统路径 $(jobs_brew_system_prefix)；用户路径 ${JOBS_HOMEBREW_INSTALL_PREFIX:-$HOME/.local/homebrew}；未询问或执行安装。"
    return 0
  fi
  if ! JOBS_HOMEBREW_BIN="$(jobs_brew_find)"; then
    jobs_brew_choose_installation || exit 1
    case "$JOBS_HOMEBREW_INSTALL_MODE" in
      system) jobs_brew_install_system || jobs_brew_stop_failed_install $? ;;
      user) jobs_brew_install_user || jobs_brew_stop_failed_install $? ;;
      *) jobs_brew_note "安装路径选择无效，停止。"; exit 1 ;;
    esac
    installed=installed
  fi
  jobs_brew_activate "$installed" || exit 1
}
# 将依赖诊断写到人类展示流，避免混入选择结果。
jobs_fzf_note() {
  if (( ${+functions[jobs_prompt_output]} )); then
    jobs_prompt_output print -u2 -r -- "$*"
  else
    print -u2 -r -- "$*"
  fi
  if [[ -n "${LOG_FILE:-}" ]]; then print -r -- "$*" >> "$LOG_FILE"; fi
}
# 只给健康探针设置单次上限；下载获取仍由持续重试流程负责。
jobs_fzf_bounded_probe() {
  local child=0 watchdog=0 result=0
  "$@" <&0 &
  child=$!
  ( /bin/sleep 10; jobs_brew_stop_acquisition_tree "$child" ) >/dev/null 2>&1 &
  watchdog=$!
  wait "$child" || result=$?
  jobs_brew_stop_acquisition_tree "$watchdog"
  wait "$watchdog" 2>/dev/null || :
  return "$result"
}
# 对来源和命令日志脱敏，保留业务参数原文。
jobs_required_sanitize() {
  /usr/bin/perl -pe 's{([a-zA-Z][a-zA-Z0-9+.-]*://)[^/\s]*@}{$1***@}g; s{((?:https?|ssh|git|file)://[^\s?#]+)[?#][^\s]*}{$1?[REDACTED]}g'
}
# 可取消地重试暂态网络获取，确定阻断立即停止。
jobs_required_acquire() {
  local label="$1" result=0 log_result=0 attempt=0 delay=1 offset=0 output_log="${LOG_FILE:-${TMPDIR:-/tmp}/JobsRequired.$$.log}"
  shift
  local -a results
  while true; do
    (( attempt += 1 ))
    if [[ "$1" == jobs_npm_run ]]; then
      jobs_fzf_note "➤ $label｜安装仅执行一次，Ctrl+C 停止。日志：$output_log" || return $?
    else
      jobs_fzf_note "➤ $label｜第 $attempt 次；网络失败持续重试，Ctrl+C 停止。日志：$output_log" || return $?
    fi
    : >> "$output_log" || return $?
    offset="$(/usr/bin/wc -c < "$output_log")" || return $?
    "$@" 2>&1 | jobs_required_sanitize | jobs_prompt_tee "$output_log" >&2
    results=("${pipestatus[@]}")
    result=${results[1]}
    for log_result in "${results[@]:1}"; do (( log_result == 0 )) || { (( result == 0 )) && return "$log_result"; return "$result"; }; done
    (( result != 0 )) || return 0
    [[ "$1" != jobs_npm_run ]] || return "$result"
    case "$result" in 126|127|129|130|137|143) return "$result" ;; esac
    if /usr/bin/tail -c +$((offset + 1)) "$output_log" | /usr/bin/tail -c 65536 | /usr/bin/grep -Eqi 'Permission denied|Operation not permitted|No space left|No available formula|No formulae found|File exists|unsupported|not supported|requires Ruby version|Failed to build gem native extension|Gem::Ext::BuildError|cannot create executables|missing.*(header|compiler)|Xcode license|incompatible|Invalid option|Unknown command|No matching|Could not find.*gem|license.*(not accepted|rejected)|authentication failed|certificate.*(invalid|verify failed)'; then
      jobs_fzf_note "✖ $label 遇到确定的权限、版本、许可或本地阻塞，退出码 $result；未继续业务。" || return $?
      return "$result"
    fi
    jobs_fzf_note "⚠ $label 未完成，$delay 秒后重试；Ctrl+C 结束。" || return $?
    /bin/sleep "$delay" || return $?
    (( delay >= 30 )) || delay=$(( delay * 2 > 30 ? 30 : delay * 2 ))
  done
}
# 按需安装或修复明确包并复检，不全局升级。
jobs_required_brew_package() {
  local package="$1" kind="${2:-formula}" action=install
  jobs_brew_install_or_exit >&2 || return $?
  local brew="${JOBS_HOMEBREW_BIN:-}" prefix=""
  [[ -n "$brew" ]] || return 1
  prefix="$("$brew" --prefix)" || return $?
  export PATH="$prefix/bin:$prefix/sbin:$PATH"; rehash
  local list_result=0
  HOMEBREW_NO_AUTO_UPDATE=1 "$brew" list "--$kind" --versions "$package" >/dev/null 2>&1 || list_result=$?
  case "$list_result" in 129|130|131|137|143) return "$list_result" ;; esac
  (( list_result != 0 )) || action=reinstall
  jobs_fzf_note "来源：Homebrew 官方目录｜包：$package｜目标：$prefix；仅本次进程刷新 PATH，不执行全局升级。" || return $?
  jobs_required_acquire "必需工具 $package" jobs_brew_retry_route /usr/bin/env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 "$brew" "$action" "--$kind" "$package"
}
# 发现并验证工具，缺失时修复本层并刷新当前进程。
jobs_required_command() {
  local tool="$1" package="$2" kind="$3" candidate="" probe_result=0; shift 3
  candidate="$(command -v -- "$tool" 2>/dev/null)"
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    jobs_fzf_bounded_probe "$candidate" "$@" </dev/null >/dev/null 2>&1 || probe_result=$?
    (( probe_result != 0 )) || { JOBS_REQUIRED_COMMAND="${candidate:A}"; return 0; }
    case "$probe_result" in 129|130|131|137|143) return "$probe_result" ;; esac
  fi
  jobs_required_brew_package "$package" "$kind" || return $?
  if [[ "$kind" == formula ]]; then
    local package_prefix="$("$JOBS_HOMEBREW_BIN" --prefix "$package")" || return $?
    [[ "$package_prefix" != /* || ! -d "$package_prefix/bin" ]] || export PATH="$package_prefix/bin:$PATH"
  fi
  rehash; candidate="$(command -v -- "$tool" 2>/dev/null)"; probe_result=0
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    jobs_fzf_bounded_probe "$candidate" "$@" </dev/null >/dev/null 2>&1 || probe_result=$?
    (( probe_result != 0 )) || { JOBS_REQUIRED_COMMAND="${candidate:A}"; return 0; }
    case "$probe_result" in 129|130|131|137|143) return "$probe_result" ;; esac
  fi
  jobs_fzf_note "✖ $package 获取后 $tool 仍未通过当前进程健康检查，未继续业务。" || return $?
  return 1
}
# 验证原生开发工具，缺失 CLT 时只启动一次系统安装窗口并复检。
jobs_required_clt_tool() {
  local tool="$1" candidate="" selected="" install_result=0 diagnostic="" probe_result=0 locate_result=0
  locate_result=0
  candidate="$(/usr/bin/xcrun --find "$tool" 2>/dev/null)" || locate_result=$?
  case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
  if [[ -n "$candidate" && -x "$candidate" ]]; then
    probe_result=0;jobs_fzf_bounded_probe "$candidate" --version </dev/null >/dev/null 2>&1 || probe_result=$?
    case "$probe_result" in 129|130|131|137|143) return "$probe_result" ;; esac
    (( probe_result != 0 )) || { JOBS_REQUIRED_COMMAND="$candidate"; return 0; }
  fi
  if [[ -n "${DEVELOPER_DIR:-}" ]]; then jobs_fzf_note "✖ 显式 DEVELOPER_DIR 的 $tool 不可用；保留用户选择，未自动改变开发目录。"; return 1; fi
  locate_result=0;selected="$(/usr/bin/xcode-select -p 2>/dev/null)" || locate_result=$?
  case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
  if [[ -n "$selected" && -d "$selected" ]]; then
    jobs_fzf_note "✖ 已选择的开发目录 $selected 未提供健康 $tool；可能是版本、许可或本地文件阻塞。保留原选择，未反复安装或改全局 xcode-select。"
    return 1
  fi
  if [[ "${DRY_RUN:-0}" == 1 || "${CHECK_ONLY:-0}" == 1 ]]; then print -u2 -r -- "✖ $tool 尚未就绪；只读模式未打开安装界面。"; return 1; fi
  if [[ ! -t 0 || ! -t 2 || "${IS_SOURCETREE_RUNTIME:-0}" == 1 ]]; then print -u2 -r -- "✖ 缺少 $tool，当前不是可交互终端，未打开或等待原生安装界面。"; return 1; fi
  jobs_fzf_note "➤ $tool 需要 Apple Command Line Tools；将打开一次原生安装窗口，许可由本人确认，安装后当前流程自动复检，Ctrl+C 停止。" || return $?
  diagnostic="$(/usr/bin/xcode-select --install 2>&1)" || install_result=$?
  jobs_fzf_note "$diagnostic" || return $?
  if (( install_result != 0 )) && [[ "$diagnostic" != *'already being installed'* && "$diagnostic" != *'正在安装'* ]]; then return "$install_result"; fi
  while true; do
    locate_result=0
    candidate="$(/usr/bin/xcrun --find "$tool" 2>/dev/null)" || locate_result=$?
    case "$locate_result" in 129|130|131|137|143) return "$locate_result" ;; esac
    if [[ -n "$candidate" && -x "$candidate" ]]; then
      probe_result=0;jobs_fzf_bounded_probe "$candidate" --version </dev/null >/dev/null 2>&1 || probe_result=$?
      case "$probe_result" in 129|130|131|137|143) return "$probe_result" ;; esac
      (( probe_result != 0 )) || { JOBS_REQUIRED_COMMAND="$candidate"; rehash; return 0; }
    fi
    jobs_fzf_note "等待 Apple 原生安装完成并提供 $tool；不会重复打开窗口，Ctrl+C 取消。" || return $?
    /bin/sleep 3 || return $?
  done
}
# 缺少必要工具时才交给真实终端，原参数、工作目录和已解析目标均按数据传递。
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

jobs_required_terminal_handoff() {
  local entry="$1" target="$2" origin="$3" directory='' worker='' result=0 argument='' environment_key=''
  shift 3
  if [[ "${JOBS_REQUIRED_TOOL_TERMINAL:-0}" == 1 ]]; then
    print -u2 -r -- '✖ 工具准备终端不可交互，停止；未再次启动窗口。'
    return 1
  fi
  [[ -f "$entry" && -e "$target" && -d "$origin" ]] || return 2
  directory="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/JobsRequiredTerminal.XXXXXX")" || return $?
  worker="$directory/准备必要工具.command"
  {
    print -rl -- '#!/bin/zsh' 'umask 077'
    print -r -- 'worker_self="${0:A}"'
    print -r -- '/bin/rm -- "$worker_self" || exit 1'
    print -r -- '/bin/rmdir -- "${worker_self:h}" 2>/dev/null || :'
    print -r -- '[[ -t 0 && -t 1 ]] || { print -u2 "需要交互终端。"; exit 1; }'
    print -r -- 'export JOBS_REQUIRED_TOOL_TERMINAL=1 IS_SOURCETREE_RUNTIME=0'
    for environment_key in JAVA_HOME JENV_ROOT JENV_VERSION DEVELOPER_DIR JOBS_HOMEBREW_INSTALL_PREFIX GEM_HOME GEM_PATH GEMRC BUNDLE_GEMFILE RBENV_ROOT RBENV_VERSION RUBYOPT COREPACK_HOME PNPM_HOME NPM_CONFIG_REGISTRY npm_config_registry NPM_CONFIG_USERCONFIG npm_config_userconfig NPM_CONFIG_CACHE npm_config_cache FVM_CACHE_PATH FVM_FLUTTER_URL FVM_HOME FVM_USE_GIT_CACHE FLUTTER_STORAGE_BASE_URL PUB_HOSTED_URL HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy; do
      if (( ${+parameters[$environment_key]} )); then
        printf 'export %s=%q\n' "$environment_key" "${(P)environment_key}"
      fi
    done
    printf 'export REPO=%q\n' "$target"
    printf 'cd -- %q || exit $?\n' "$origin"
    printf '/bin/zsh %q' "$entry"
    for argument in "$@"; do printf ' %q' "$argument"; done
    print -rl -- '' 'worker_result=$?' 'exit "$worker_result"'
  } > "$worker" || result=74
  if (( result == 0 )); then /bin/chmod 700 "$worker" || result=$?; fi
  if (( result == 0 )); then
    jobs_st_open_worker "$worker" || result=$?
  fi
  if (( result != 0 )); then
    /bin/rm -f -- "$worker"
    /bin/rmdir -- "$directory" 2>/dev/null || :
    return "$result"
  fi
  print -u2 -r -- '已转交终端准备必要工具；原动作未安装或打开目标，最终结果请查看新终端。'
  return 20
}
# SourceTree必要工具准备转交原目标与参数，原动作不继续启动服务。
jobs_magic_handoff_required() {
  local target="${REPO_ROOT:-${INPUT_REPO_ROOT:-${1:-${SOURCETREE_REPO_PATH:-${REPO:-$PWD}}}}}" result=0
  target="$(normalize_user_input_path "$target")" || return $?
  [[ ! -f "$target" ]] || target="${target:h}"
  [[ -d "$target" ]] || { error_echo '必要工具准备的原目标无效，未启动终端或安装。'; return 2; }
  jobs_required_terminal_handoff "$SCRIPT_PATH" "$target" "$PWD" "${JOBS_MAGIC_ORIGINAL_ARGS[@]}" || result=$?
  (( result != 20 )) || exit 0
  return "$result"
}
# 首层必要工具失败立即保留原码退出，不让main继续仓库或服务动作。
prepare_magic_base_or_exit() {
  check_base_environment "$@" || exit $?
}
# 选定项目后准备Node和精确pnpm，任何失败都阻断安装依赖及服务器。
prepare_magic_package_tools_or_exit() {
  ensure_node_runtime || exit $?
  ensure_pnpm_runtime || exit $?
}
# JOBS_MAGIC_REQUIRED_END
# 保持原仓库、依赖、服务器生命周期和浏览器流程。
main() {
  show_script_intro_and_wait # 首先展示内置自述，并按 Sourcetree / 终端入口决定是否等待确认。
  initialize_script_runtime # 确认后初始化 Shell、PATH 和日志，保证后续输出可追踪。
  prepare_magic_base_or_exit "$@" # 检查 macOS 与 Git、网络、端口、后台运行所需的系统命令。
  resolve_input_repository "$@" # 从 REPO 参数、命令行参数或当前目录识别运行仓库。
  select_magic_resume_repository # 校验当前 remote；不匹配时先扫描全部同级仓库，确实不存在才创建并克隆。
  validate_magic_resume_project # 核对 remote、package.json、锁文件和 dev 入口。
  prepare_magic_package_tools_or_exit # 先复检Node/npm，再准备packageManager明确的pnpm；失败不启动服务。
  install_project_dependencies # 按官方 README 执行 pnpm install。
  start_or_reuse_development_server # 复用已托管服务，或把当前仓库前台 Vite 转为 nohup 后台服务。
  open_magic_resume_in_browser # 服务就绪后使用系统默认浏览器打开 localhost:3000。
  finish_script # 输出最终仓库、访问地址、PID 和日志位置。
}

main "$@"
