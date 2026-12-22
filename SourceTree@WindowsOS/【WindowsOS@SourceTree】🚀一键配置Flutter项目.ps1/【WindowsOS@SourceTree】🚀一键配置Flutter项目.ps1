#requires -Version 5.1
# 🚀 一键配置 Flutter 项目 | Jobs Windows Sourcetree
# Created by Jobs on 2026年12月19日，星期六.
# 只向已安装的 Jobs Flutter 配置窗口派发当前工程，不在后台执行配置。
[CmdletBinding()]
param([Parameter(Position=0)][string]$Target, [switch]$SourceTree)
# 仅交互控制台着色，保留重定向、纯文本和 Sourcetree 的原始输出。
function Test-JobsSetupColor {
    if ($Host.Name -ne 'ConsoleHost' -or [Console]::IsInputRedirected -or [Console]::IsOutputRedirected -or
        (Test-Path Env:NO_COLOR) -or $env:PLAIN_OUTPUT -eq '1' -or $env:TERM -eq 'dumb' -or
        ($env:OS -ne 'Windows_NT' -and !$env:TERM) -or $env:IS_SOURCETREE_RUNTIME -eq '1' -or $SourceTree) { return $false }
    return -not ([Environment]::GetEnvironmentVariables().Keys -match '^SOURCE_?TREE')
}
# 仅渲染提示，输入仍由调用方读取；旧宿主使用原生红色。
function Write-JobsSetupPrompt([string]$Text) {
    if (!(Test-JobsSetupColor)) { [Console]::Write($Text); return }
    if ($Host.UI.PSObject.Properties['SupportsVirtualTerminal'] -and $Host.UI.SupportsVirtualTerminal) {
        [Console]::Write([string][char]27 + '[1;31m' + $Text + [char]27 + '[0m')
    } else {
        Write-Host $Text -ForegroundColor Red -NoNewline
    }
}
# Sourcetree 提供仓库路径，独立终端可粘贴项目根目录。
function Main {
    $ErrorActionPreference = 'Stop'
    try {
        $introStyle = @{}
        if (Test-JobsSetupColor) { $introStyle.ForegroundColor = 'Green' }
        Write-Host @introStyle '🚀 一键配置 Flutter 项目 · 由 Jobs Flutter 工具窗口选择配置范围并显示结果。'
        if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw '此入口只适用于 Windows。' }
        if (-not $SourceTree) {
            if ([Console]::IsInputRedirected) { throw '请使用交互终端。' }
            if (-not $Target) {
                Write-JobsSetupPrompt '请输入 Flutter 项目根目录: '
                $Target = (Read-Host).Trim('"')
            }
        }
        if (-not [IO.Directory]::Exists($Target) -or $Target -notmatch '^[A-Za-z]:[\\/]') {
            throw '请传入存在的本机 Flutter 仓库绝对路径。'
        }
        if (-not $SourceTree) {
            Write-Host @introStyle "目标：$Target"
            do {
                Write-JobsSetupPrompt '按回车打开配置窗口，Ctrl+C 取消。'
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
