#requires -Version 5.1
# 🚀 一键配置 Flutter 项目 | Jobs Windows Sourcetree
# Created by Jobs on 2026年12月19日，星期六.
# 只向已安装的 Jobs Flutter 配置窗口派发当前工程，不在后台执行配置。
[CmdletBinding()]
param([Parameter(Position=0)][string]$Target, [switch]$SourceTree)
# Sourcetree 提供仓库路径，独立终端可粘贴项目根目录。
function Main {
    $ErrorActionPreference = 'Stop'
    try {
        Write-Host '🚀 一键配置 Flutter 项目 · 由 Jobs Flutter 工具窗口选择配置范围并显示结果。'
        if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw '此入口只适用于 Windows。' }
        if (-not $SourceTree) {
            if ([Console]::IsInputRedirected) { throw '请使用交互终端。' }
            if (-not $Target) { $Target = (Read-Host '请输入 Flutter 项目根目录').Trim('"') }
        }
        if (-not [IO.Directory]::Exists($Target) -or $Target -notmatch '^[A-Za-z]:[\\/]') {
            throw '请传入存在的本机 Flutter 仓库绝对路径。'
        }
        if (-not $SourceTree) {
            Write-Host "目标：$Target"
            do {
                [Console]::Write('按回车打开配置窗口，Ctrl+C 取消。')
                $value = [Console]::ReadLine()
                if ($null -eq $value) { throw '已取消。' }
            } until ($value.Length -eq 0)
        }
        Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'Scripts/SourceTree.psm1') -Force -DisableNameChecking
        Invoke-JobsSourceTreeAction -Action 'project-setup' -Target $Target -SourceTree:$SourceTree
    } catch {
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    }
}
Main
