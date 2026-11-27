#!/bin/zsh
# 脚本自述：
# - 脚本名称：【MacOS@SourceTree】🫘在Sourcetree中运行Pod Update.command
# - 核心用途：从 Sourcetree 直接调用同库 CocoaPods 更新流程并显示输出。
# - 影响范围：仅更新菜单传入的项目目录，可能写入 Pods、Podfile.lock 和 Xcode 工作区。
# - 运行提示：Sourcetree 菜单直接执行；从 Terminal 独立运行时按回车继续。

SCRIPT_SOURCE="$0"
# 定位同库唯一执行入口，并原样传递路径、流和退出码。
main() {
  local entry_path="${SCRIPT_SOURCE:A}"
  local script_name="${SCRIPT_SOURCE:t}"
  if [[ ! -f "$entry_path" ]]; then
    entry_path="$HOME/JobsCommand@SourceTree/SourceTree@MacOS/$script_name/$script_name"
  fi
  if [[ ! -f "$entry_path" ]]; then
    entry_path="$HOME/Documents/Github/JobsGenesis/JobsCommand@SourceTree/SourceTree@MacOS/$script_name/$script_name"
  fi
  if [[ ! -f "$entry_path" ]]; then
    print -u2 -r -- "[ERROR] 无法定位脚本：$script_name"
    return 1
  fi
  local platform_directory="${entry_path:A:h:h}"
  local runner_name='【MacOS@SourceTree】🫘打开终端运行Pod Update.command'
  local runner_directory="$platform_directory/$runner_name"
  local runner_path="$runner_directory/$runner_name"
  if [[ ! -d "$runner_directory" || -L "$runner_directory" || ! -f "$runner_path" || -L "$runner_path" || ! -r "$runner_path" ]]; then
    print -u2 -r -- "[ERROR] 同库 Pod Update 执行入口不可用：$runner_path"
    return 1
  fi
  exec /bin/zsh "$runner_path" --sourcetree "$@"
}

main "$@"
