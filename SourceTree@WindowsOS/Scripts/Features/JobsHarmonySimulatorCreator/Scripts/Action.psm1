# Action.psm1 | JobsHarmonySimulatorCreator
# Created by Jobs on 2026年10月23日，星期五.
# 通过 SDL 补齐工具，再由官方 Emulator 下载镜像；展示许可原文后由用户回车同意。

# Jobs enter-choice emphasis is display-only; input and business decisions stay with callers.

# 源包装与已发布 flat 布局共用路径，兼容旧收据且不跟随包装目录链接。
# JOBS_FZF_SELECTION_CORE_V1_BEGIN
# 将选择器诊断交给当前业务日志，先剥离控制码并脱敏展示地址。
function Write-JobsFzfStatus {
    [CmdletBinding()]
    param([string]$Text)
    $plain = $Text -replace '\x1b\][^\x07]*(?:\x07|\x1b\\)', '' -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
    $plain = $plain -replace '(?i)([a-z][a-z0-9+.-]*://)[^\s/@]+@', '$1***@' -replace '(?i)(https?://[^\s?#]+)[?#][^\s]*', '$1?[已省略]'
    foreach ($name in @('Write-JobsHarmonyMessage', 'Write-JobsPackagerMessage', 'Write-JobsFvmMessage', 'Write-JobsSetupMessage', 'Write-JobsMigrationMessage', 'Write-JobsRollbackMessage', 'Write-JobsLog', 'Write-JobsEnterChoiceText')) {
        $writer = Get-Command $name -CommandType Function -ErrorAction SilentlyContinue
        if ($writer) { & $writer $plain; return }
    }
    Write-Host $plain
}
# 复用现有 Windows argv 引号规则，不通过命令字符串求值。
function ConvertTo-JobsFzfArgument {
    param([AllowNull()][AllowEmptyString()][string]$Value)
    if ($null -eq $Value) { $Value = '' }
    if ($Value.IndexOf([char]0) -ge 0) { throw '参数不能包含空字符。' }
    $quoted = New-Object Text.StringBuilder
    [void]$quoted.Append('"')
    $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq [char]92) { $slashes++; continue }
        if ($character -eq [char]34) {
            [void]$quoted.Append([char]92, (2 * $slashes + 1))
            [void]$quoted.Append([char]34)
        } else {
            if ($slashes -gt 0) { [void]$quoted.Append([char]92, $slashes) }
            [void]$quoted.Append($character)
        }
        $slashes = 0
    }
    if ($slashes -gt 0) { [void]$quoted.Append([char]92, (2 * $slashes)) }
    [void]$quoted.Append('"')
    return $quoted.ToString()
}
# 仅清理本次启动的 fzf；探针有单次上限，交互沿原终端运行，不改父进程环境。
function Invoke-JobsFzfProcess {
    param([string]$Executable, [string[]]$NativeArguments, [string[]]$InputLines = @(), [switch]$Probe)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Executable
    $start.Arguments = (@($NativeArguments | ForEach-Object { ConvertTo-JobsFzfArgument $_ }) -join ' ')
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = [bool]$Probe
    $utf8 = New-Object Text.UTF8Encoding($false, $true)
    if ($Probe) { $start.StandardErrorEncoding = New-Object Text.UTF8Encoding($false) }
    foreach ($key in @('FZF_DEFAULT_OPTS', 'FZF_DEFAULT_OPTS_FILE', 'FZF_DEFAULT_COMMAND')) { [void]$start.EnvironmentVariables.Remove($key) }
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $start
    $reader = $null
    try {
        # Framework 在创建子进程时用当前控制台编码初始化 stdin，恢复后再写真实输入。
        if ($null -ne $start.PSObject.Properties['StandardInputEncoding']) {
            $start.StandardInputEncoding = $utf8
            [void]$process.Start()
        } else {
            $previousInputEncoding = [Console]::InputEncoding
            try {
                [Console]::InputEncoding = $utf8
                [void]$process.Start()
            } finally { [Console]::InputEncoding = $previousInputEncoding }
        }
        $reader = New-Object IO.StreamReader($process.StandardOutput.BaseStream, $utf8, $false)
        $outputTask = $reader.ReadToEndAsync()
        $errorTask = if ($Probe) { $process.StandardError.ReadToEndAsync() } else { $null }
        $input = $process.StandardInput.BaseStream
        $inputFailure = $null
        try {
            if ($InputLines.Count -gt 0) {
                $bytes = $utf8.GetBytes(($InputLines -join "`n") + "`n")
                $input.Write($bytes, 0, $bytes.Length)
            }
        } catch [IO.IOException] { $inputFailure = $_ }
        finally { $input.Close() }
        if ($Probe) {
            if (-not $process.WaitForExit(10000)) {
                $process.Kill(); $process.WaitForExit()
                return [pscustomobject]@{ Code = 124; Lines = @(); Error = 'fzf 健康探针超时（10 秒）。' }
            }
        } else { $process.WaitForExit() }
        $code = $process.ExitCode
        # 选择或取消可能早于 stdin 写完，已知结束码仍需交由选择器校验返回内容。
        if ($null -ne $inputFailure -and $code -notin @(0, 1, 130)) { throw $inputFailure }
        $output = $outputTask.GetAwaiter().GetResult()
        $errorText = if ($errorTask) { $errorTask.GetAwaiter().GetResult() } else { '' }
        $lines = @()
        if ($output.Length -gt 0) {
            $lines = @([regex]::Split($output, '\r?\n'))
            if ($output.EndsWith("`n")) { $lines = @($lines | Select-Object -First ($lines.Count - 1)) }
        }
        return [pscustomobject]@{ Code = $code; Lines = $lines; Error = $errorText }
    } finally {
        if ($null -ne $reader) { $reader.Dispose() }
        try { if ($process.Id -gt 0 -and -not $process.HasExited) { $process.Kill(); $process.WaitForExit() } } catch { }
        $process.Dispose()
    }
}
# 检验真实路径、版本及实际单选/复选面板选项；不打开界面或获取依赖。
function Test-JobsFzfPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.File]::Exists($Path)) { return $false }
    try {
        $version = Invoke-JobsFzfProcess $Path @('--version') -Probe
        if ($version.Code -ne 0) { return $false }
        $marker = '__JOBS_FZF_HEALTH__'
        $probe = Invoke-JobsFzfProcess $Path @('--filter', $marker, '--no-multi', '--sync', '--layout=reverse', '--height=60%', '--border', '--delimiter', "`t", '--with-nth=2..', '--print-query', '--expect=left,shift-left,alt-left,ctrl-left,alt-shift-left,ctrl-shift-left,ctrl-alt-left,ctrl-alt-shift-left,space,enter', '--bind=up:up,down:down,tab:down,shift-tab:up,start:pos(1)') @("P`t$marker") -Probe
        return ($probe.Code -eq 0 -and $probe.Lines.Count -gt 0 -and $probe.Lines[-1] -ceq "P`t$marker")
    } catch [Management.Automation.PipelineStoppedException] { throw } catch { return $false }
}
# 发现当前和常见用户级安装位置，不因别名或损坏路径误判已经就绪。
function Find-JobsFzf {
    $candidates = New-Object 'Collections.Generic.List[string]'
    foreach ($name in @('fzf.exe', 'fzf')) {
        $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { $candidates.Add($command.Source) }
    }
    if ($env:LOCALAPPDATA) {
        $candidates.Add((Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Links/fzf.exe'))
        $packages = Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Packages'
        if ([IO.Directory]::Exists($packages)) {
            foreach ($directory in @(Get-ChildItem -LiteralPath $packages -Directory -Filter 'junegunn.fzf*' -ErrorAction SilentlyContinue)) {
                foreach ($file in @(Get-ChildItem -LiteralPath $directory.FullName -File -Recurse -Filter 'fzf.exe' -ErrorAction SilentlyContinue)) { $candidates.Add($file.FullName) }
            }
        }
    }
    if ($env:USERPROFILE) { $candidates.Add((Join-Path $env:USERPROFILE 'scoop/shims/fzf.exe')) }
    if ($env:ChocolateyInstall) { $candidates.Add((Join-Path $env:ChocolateyInstall 'bin/fzf.exe')) }
    foreach ($candidate in @($candidates | Select-Object -Unique)) { if (Test-JobsFzfPath $candidate) { return $candidate } }
    return $null
}
# 只刷新本次进程的工具搜索路径，不改写用户或系统 PATH。
function Update-JobsProcessPath {
    param([string]$ExecutableDirectory)
    $parts = New-Object 'Collections.Generic.List[string]'
    $separator = [IO.Path]::PathSeparator
    foreach ($value in @($ExecutableDirectory, [Environment]::GetEnvironmentVariable('Path', 'User'), [Environment]::GetEnvironmentVariable('Path', 'Machine'), $env:Path)) {
        foreach ($part in @(([string]$value) -split [regex]::Escape([string]$separator))) {
            if (-not [string]::IsNullOrWhiteSpace($part) -and -not $parts.Contains($part)) { $parts.Add($part) }
        }
    }
    $env:Path = $parts -join [string]$separator
}
# 查找当前用户已就绪的原生包管理器；只读调用不注册或安装组件。
function Find-JobsWinget {
    $command = Get-Command 'winget.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $candidates = @()
    if ($command) { $candidates += $command.Source }
    if ($env:LOCALAPPDATA) { $candidates += Join-Path $env:LOCALAPPDATA 'Microsoft/WindowsApps/winget.exe' }
    foreach ($candidate in @($candidates | Select-Object -Unique)) {
        if (-not [IO.File]::Exists($candidate)) { continue }
        try { $probe = Invoke-JobsFzfProcess $candidate @('--version') -Probe; if ($probe.Code -eq 0) { return $candidate } } catch [Management.Automation.PipelineStoppedException] { throw } catch { }
    }
    return $null
}
# 必需依赖才恢复当前用户 App Installer 注册或打开一次官方安装界面，并在原流程等待就绪。
function Get-JobsRequiredWinget {
    $winget = Find-JobsWinget
    if ($winget) { return $winget }
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw '当前不是 Windows，未调用 App Installer 或安装 Windows 依赖。' }
    Write-JobsFzfStatus '本次需要 Windows 原生 App Installer/winget；仅注册当前用户已有组件，不接受许可或修改系统策略。'
    $registration = Get-Command Add-AppxPackage -ErrorAction SilentlyContinue
    if ($registration -and $registration.Parameters.ContainsKey('RegisterByFamilyName')) {
        try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop } catch { Write-JobsFzfStatus ('App Installer 注册未就绪：' + $_.Exception.Message) }
        $winget = Find-JobsWinget
        if ($winget) { Update-JobsProcessPath ([IO.Path]::GetDirectoryName($winget)); return $winget }
    }
    Write-JobsFzfStatus '官方 App Installer：https://apps.microsoft.com/detail/9NBLGGH4NNS1；将打开一次官方页面。请按系统要求完成安装/许可，本入口持续复检并续行，Ctrl+C 停止等待。'
    Start-Process -FilePath 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1' -ErrorAction Stop | Out-Null
    while ($true) {
        Update-JobsProcessPath
        $winget = Find-JobsWinget
        if ($winget) { return $winget }
        Write-JobsFzfStatus '等待官方 App Installer 安装和当前用户注册；不会重复打开窗口，Ctrl+C 取消。'
        Start-Sleep -Seconds 3
    }
}
# 调用原生包管理器处理精确包，保留许可交互；原输出仅经脱敏展示，不用作选择结果。
function Invoke-JobsWingetPackage {
    param([string]$Winget, [string]$Package, [ValidateSet('install','upgrade','repair')][string]$Mode = 'install')
    $arguments = @($Mode, '--id', $Package, '--exact', '--source', 'winget', '--interactive')
    if ($Package -ceq 'junegunn.fzf') { $arguments += @('--scope', 'user') }
    $text = New-Object 'Collections.Generic.List[string]'
    $previous = $ErrorActionPreference
    $logFailure = $null
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = -1
        & $Winget @arguments 2>&1 | ForEach-Object { $line = [string]$_; $text.Add($line); try { Write-JobsFzfStatus $line -ErrorAction Stop } catch { $logFailure = $_.Exception; throw } }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($logFailure) { throw $logFailure }
    return [pscustomobject]@{ Code = $code; Text = $text -join "`n" }
}
# 选择流程才获取必需 fzf；健康环境直接复用，只读与取消不启动安装。
function Ensure-JobsFzf {
    param([switch]$CheckOnly)
    $fzf = Find-JobsFzf
    if ($fzf) { if (-not $CheckOnly) { Update-JobsProcessPath ([IO.Path]::GetDirectoryName($fzf)) }; return $fzf }
    if ($CheckOnly) { throw 'fzf 路径、版本或所需选项尚未就绪；只读检查未安装或修复。' }
    if ([Console]::IsInputRedirected -or [Console]::IsErrorRedirected) { throw '键盘选择需要真实交互终端；未获取依赖或执行业务。' }
    Write-JobsFzfStatus '本次键盘选择需要健康 fzf；来源 https://github.com/microsoft/winget-pkgs（junegunn.fzf）。仅在缺失或损坏时获取，许可证仍由本人确认，Ctrl+C 可结束。'
    $winget = Get-JobsRequiredWinget
    $mode = 'install'
    $existing = Get-Command 'fzf.exe', 'fzf' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) { $mode = 'repair' }
    $attempt = 0; $delay = 1
    while ($true) {
        $attempt++
        Write-JobsFzfStatus ("必需 fzf：$mode，第 $attempt 次；网络失败持续重试，不设总次数，Ctrl+C 结束。")
        $result = Invoke-JobsWingetPackage $winget 'junegunn.fzf' $mode
        if ($result.Code -in @(130, 1223, 1602, -1073741510, -2147023673)) { throw (New-Object OperationCanceledException('已取消 fzf 获取。')) }
        if ($result.Code -eq 0) {
            Update-JobsProcessPath
            $fzf = Find-JobsFzf
            if ($fzf) { Update-JobsProcessPath ([IO.Path]::GetDirectoryName($fzf)); Write-JobsFzfStatus ('fzf 已通过当前进程复检：' + $fzf); return $fzf }
            if ($mode -eq 'install') { $mode = 'repair'; Write-JobsFzfStatus '安装返回成功但选项复检失败，在同一流程尝试官方精确修复。'; continue }
            throw 'fzf 安装及官方修复后仍未通过实际选项复检；保留原错误，未进入业务。'
        }
        if ($result.Text -match '(?i)permission|access.denied|no.space|disk.full|hash|checksum|certificate|unauthor|license|agreement|unsupported|not.supported|unknown.command|unrecognized|no.applicable|not.found|权限|拒绝|空间不足|许可|协议|不支持|未知命令|无法找到|无适用') {
            $safeFailure = $result.Text -replace '\x1b\][^\x07]*(?:\x07|\x1b\\)', '' -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
            $safeFailure = $safeFailure -replace '(?i)([a-z][a-z0-9+.-]*://)[^\s/@]+@', '$1***@' -replace '(?i)(https?://[^\s?#]+)[?#][^\s]*', '$1?[已省略]'
            throw ('必需 fzf 遇到确定的权限、许可、包或版本阻塞，退出码 ' + $result.Code + '；未继续业务。' + [Environment]::NewLine + $safeFailure)
        }
        Write-JobsFzfStatus ("fzf 获取失败，退出码 $($result.Code)；$delay 秒后继续本次流程。")
        Start-Sleep -Seconds $delay
        $delay = [Math]::Min(30, $delay * 2)
    }
}
# 单选与复选使用同一键盘表面；操作行独立解析，空选不回退为高亮对象。
function Select-JobsFzfItems {
    param([string]$Title, [object[]]$Items, [switch]$Multiple, [switch]$Child, [switch]$RequireConfirmation, [switch]$ConfirmWithSpace, [hashtable]$State = $null)
    if ($Items.Count -eq 0) { return [pscustomobject]@{ Action = 'empty'; Items = @() } }
    if ($Items.Count -eq 1 -and -not $Multiple -and -not $RequireConfirmation -and -not $ConfirmWithSpace) { return [pscustomobject]@{ Action = 'selected'; Items = @($Items[0]) } }
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected -or [Console]::IsErrorRedirected) { throw '键盘菜单需要完整交互终端；未安装依赖或继续业务。' }
    $environment = [Environment]::GetEnvironmentVariables('Process')
    foreach ($key in $environment.Keys) { if ([string]$key -match '^(?i:SOURCE_?TREE)') { throw 'Sourcetree 动作进程不能等待菜单；请按已声明的终端入口或明确参数执行。' } }
    $fzf = Ensure-JobsFzf
    $selected = New-Object 'Collections.Generic.HashSet[int]'
    $query = ''; $position = 1
    if ($null -ne $State) {
        if ($State.ContainsKey('Query')) { $query = [string]$State.Query }
        if ($State.ContainsKey('Position')) { $position = [Math]::Max(1, [int]$State.Position) }
        if ($State.ContainsKey('Checked')) {
            foreach ($savedIndex in @($State.Checked)) {
                if ([int]$savedIndex -ge 0 -and [int]$savedIndex -lt $Items.Count) { [void]$selected.Add([int]$savedIndex) }
            }
        }
    }
    while ($true) {
        $rows = New-Object 'Collections.Generic.List[string]'
        if ($Child) { $rows.Add("B`t← 返回上一层") }
        if ($Multiple) {
            $rows.Add("K`t确认已勾选（$($selected.Count) 项）")
            $rows.Add("A`t全选本轮全部项目")
            $rows.Add("Z`t清空已勾选")
        }
        for ($index = 0; $index -lt $Items.Count; $index++) {
            $display = ([string]$Items[$index]) -replace '[\r\n\t]', ' '
            if ($Multiple) { $display = $(if ($selected.Contains($index)) { '[✓] ' } else { '[ ] ' }) + $display }
            $rows.Add("D$index`t$display")
        }
        $navigation = if ($Child) { '← 返回上一层' } else { '← 取消' }
        $confirmKey = if ($ConfirmWithSpace) { '空格确认' } else { '回车确认' }
        $header = if ($Multiple) { "↑/↓ 或 Tab 导航；回车勾选/取消，空格确认；$navigation；操作行回车执行；Esc / Ctrl+C 取消" } else { "↑/↓ 或 Tab 导航；$confirmKey；$navigation；Esc / Ctrl+C 取消" }
        if ($Child -and -not $query -and -not $Multiple) { $position = 2 }
        $position = [Math]::Min($position, $rows.Count)
        $arguments = @('--no-multi', '--sync', '--layout=reverse', '--height=60%', '--border', '--delimiter', "`t", '--with-nth=2..', '--print-query', '--expect=left,shift-left,alt-left,ctrl-left,alt-shift-left,ctrl-shift-left,ctrl-alt-left,ctrl-alt-shift-left,space,enter', ('--bind=up:up,down:down,tab:down,shift-tab:up,start:pos(' + $position + ')'), ('--prompt=' + $Title + ' > '), ('--header=' + $header), ('--query=' + $query))
        if ($environment.Contains('NO_COLOR') -or $env:PLAIN_OUTPUT -eq '1' -or $env:TERM -ieq 'dumb') { $arguments += @('--color=bw', '--no-bold') }
        $result = Invoke-JobsFzfProcess $fzf $arguments @($rows)
        $lines = @($result.Lines)
        $query = if ($lines.Count -gt 0) { [string]$lines[0] } else { '' }
        $key = if ($lines.Count -gt 1) { [string]$lines[1] } else { '' }
        if ($null -ne $State) { $State.Query = $query; $State.Checked = @($selected) }
        if ($key -cmatch '^(?:left|shift-left|alt-left|ctrl-left|alt-shift-left|ctrl-shift-left|ctrl-alt-left|ctrl-alt-shift-left)$') {
            Clear-JobsHarmonyBackKeys
            return [pscustomobject]@{ Action = $(if ($Child) { 'back' } else { 'cancel' }); Items = @() }
        }
        if ($result.Code -in @(1, 130)) { return [pscustomobject]@{ Action = 'cancel'; Items = @() } }
        if ($result.Code -ne 0) { throw ('fzf 选择失败，退出码：' + $result.Code) }
        $record = if ($lines.Count -eq 3) { [string]$lines[2] } else { '' }
        if (-not $rows.Contains($record)) { throw '选择结果不属于本轮显示清单，未执行业务。' }
        $position = $rows.IndexOf($record) + 1
        if ($null -ne $State) { $State.Position = $position }
        $tag = ($record -split "`t", 2)[0]
        if ($tag -ceq 'B') { Clear-JobsHarmonyBackKeys; return [pscustomobject]@{ Action = 'back'; Items = @() } }
        if ($Multiple) {
            if ($tag -ceq 'K' -or $key -ceq 'space') {
                $chosen = @()
                for ($index = 0; $index -lt $Items.Count; $index++) { if ($selected.Contains($index)) { $chosen += $Items[$index] } }
                return [pscustomobject]@{ Action = $(if ($chosen.Count) { 'selected' } else { 'empty' }); Items = $chosen }
            }
            if ($tag -ceq 'A') { for ($index = 0; $index -lt $Items.Count; $index++) { [void]$selected.Add($index) }; if ($null -ne $State) { $State.Checked = @($selected) }; continue }
            if ($tag -ceq 'Z') { $selected.Clear(); if ($null -ne $State) { $State.Checked = @() }; continue }
        }
        if ($tag -notmatch '^D([0-9]+)$') { throw '选择器返回无效操作行。' }
        $index = [int]$Matches[1]
        if (-not $Multiple) {
            if ($ConfirmWithSpace -and $key -cne 'space') { continue }
            return [pscustomobject]@{ Action = 'selected'; Items = @($Items[$index]) }
        }
        if ($selected.Contains($index)) { [void]$selected.Remove($index) } else { [void]$selected.Add($index) }
        if ($null -ne $State) { $State.Checked = @($selected) }
    }
}
# JOBS_FZF_SELECTION_CORE_V1_END

function Resolve-JobsScriptLayoutPath {
    param([Parameter(Mandatory=$true)][string]$Path)
    if ([IO.Path]::GetExtension($Path) -notin @('.ps1','.cmd','.vbs')) { return $Path }
    if (Test-Path -LiteralPath $Path -PathType Container) {
        $directory = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if (($directory.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw ('脚本包装不能是链接：' + $Path) }
        return Join-Path $Path $directory.Name
    }
    return $Path
}
# 仅新源码包装压平到原发布名称；原有 SDK 资源包与 README 布局保持原意。
function Convert-JobsReleaseLayoutRelativePath {
    param([string]$Package, [string]$Relative)
    $parts = @($Relative -split '[\\/]')
    if ($parts.Count -lt 2) { return $Relative }
    $last = $parts[$parts.Count - 1]
    $parent = $parts[$parts.Count - 2]
    if ($last -ceq 'README.md' -and [IO.Path]::GetExtension($parent) -in @('.ps1','.cmd','.vbs')) {
        $sibling = Join-Path (Join-Path $Package (($parts[0..($parts.Count-2)]) -join '/')) $parent
        if ((Test-Path -LiteralPath $sibling -PathType Leaf) -and ([IO.File]::ReadAllText($sibling) -match '(?m)^(?:#|rem|\x27) JOBS_SOURCE_LAYOUT_ROOT_V1')) { return $null }
    }
    if ($last -ceq $parent -and [IO.Path]::GetExtension($last) -in @('.ps1','.cmd','.vbs')) {
        $source = Join-Path $Package $Relative
        if ((Test-Path -LiteralPath $source -PathType Leaf) -and ([IO.File]::ReadAllText($source) -match '(?m)^(?:#|rem|\x27) JOBS_SOURCE_LAYOUT_ROOT_V1')) {
            return (($parts[0..($parts.Count-2)]) -join '/')
        }
    }
    return $Relative
}
# 核验真实控制台和颜色约束，重定向或SourceTree统一使用纯文本。
function Test-JobsEnterChoiceColor {
    param([Collections.IDictionary]$Capabilities = $null)
    if ($null -eq $Capabilities) {
        try {
            $environment = [Environment]::GetEnvironmentVariables('Process')
            $Capabilities = @{ HostName = $Host.Name; InputRedirected = [Console]::IsInputRedirected; OutputRedirected = [Console]::IsOutputRedirected;
                               ErrorRedirected = [Console]::IsErrorRedirected; NoColorPresent = $environment.Contains('NO_COLOR');
                               PlainOutput = $env:PLAIN_OUTPUT; Term = $env:TERM; Windows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT); VirtualTerminal = $false; SourceTree = ($env:IS_SOURCETREE_RUNTIME -eq '1') }
            if ($null -ne $Host.UI.PSObject.Properties['SupportsVirtualTerminal']) { $Capabilities.VirtualTerminal = $Host.UI.SupportsVirtualTerminal }
            foreach ($key in $environment.Keys) { if ([string]$key -match '^(?i:SOURCE_?TREE)') { $Capabilities.SourceTree = $true; break } }
        } catch { return $false }
    }
    return ($Capabilities.HostName -eq 'ConsoleHost' -and -not $Capabilities.InputRedirected -and -not $Capabilities.OutputRedirected -and
            -not $Capabilities.ErrorRedirected -and -not $Capabilities.NoColorPresent -and $Capabilities.PlainOutput -ne '1' -and
            $Capabilities.Term -ine 'dumb' -and (-not [string]::IsNullOrEmpty($Capabilities.Term) -or ($Capabilities.Contains('Windows') -and $Capabilities.Windows)) -and -not $Capabilities.SourceTree -and $Capabilities.VirtualTerminal)
}
# Older hosts keep native colors without sending unsupported bold escape sequences.
function Test-JobsEnterChoiceBold {
    $property = $Host.UI.PSObject.Properties['SupportsVirtualTerminal']
    return ($null -ne $property -and [bool]$property.Value)
}
# 识别展示地址边界，保留查询、编码与配对括号。
function Get-JobsUrlRanges {
    param([string]$Text)
    $pattern = '[A-Za-z][A-Za-z0-9+.-]*://[^\s<>"''\x1b]+'
    $punctuation = '，。；：！？、（）【】《》「」『』“”‘’'
    $offset = 0
    while ($offset -lt $Text.Length) {
        $match = [regex]::Match($Text.Substring($offset), $pattern)
        if (-not $match.Success) { break }
        $start = $offset + $match.Index
        $url = $match.Value
        foreach ($mark in $punctuation.ToCharArray()) {
            $at = $url.IndexOf($mark)
            if ($at -ge 0) { $url = $url.Substring(0, $at) }
        }
        while ($url.Length) {
            $last = $url.Substring($url.Length - 1, 1)
            $unmatched = $false
            foreach ($pair in @(@('(', ')'), @('[', ']'), @('{', '}'))) {
                if ($last -eq $pair[1] -and ([regex]::Matches($url, [regex]::Escape($pair[1]))).Count -gt ([regex]::Matches($url, [regex]::Escape($pair[0]))).Count) { $unmatched = $true }
            }
            if ('. , ; : ! ?'.Split(' ') -contains $last -or $unmatched) { $url = $url.Substring(0, $url.Length - 1) }
            else { break }
        }
        [pscustomobject]@{ Start = $start; End = $start + $url.Length }
        $offset = $start + $url.Length
    }
}
# 给可见地址标绿下划线，并恢复原SGR上下文。
function Format-JobsUrlText {
    param([AllowEmptyString()][string]$Text, [switch]$Color)
    $control = '\x1b\][^\x1b\x07]*(?:\x07|\x1b\\)|\x1b\[[0-?]*[ -/]*[@-~]'
    $sgr = '\x1b\[[0-9;:]*m'
    $value = [regex]::Replace($Text, $control, {
        param($match)
        if ($Color -and $match.Value -match ('^' + $sgr + '$')) { return $match.Value }
        return ''
    })
    if (-not $Color) { return $value }
    $styles = @{}; $visible = New-Object Text.StringBuilder; $offset = 0
    foreach ($match in [regex]::Matches($value, $sgr)) {
        [void]$visible.Append($value.Substring($offset, $match.Index - $offset))
        $index = $visible.Length
        if (-not $styles.ContainsKey($index)) { $styles[$index] = '' }
        $styles[$index] += $match.Value
        $offset = $match.Index + $match.Length
    }
    [void]$visible.Append($value.Substring($offset))
    $plain = $visible.ToString(); $starts = @{}; $ends = @{}
    # 仅在显示层为退出码数字着色，保留原样式和纯文本日志。
    $exitStarts = @{}; $exitEnds = @{}
    foreach ($match in [regex]::Matches($plain, '(?i)(?:退出[码碼]|exit[ -]?code)[ \t]*(?:[：:=为][ \t]*)?([+-]?[0-9]+)(?![0-9]|\.[0-9]|[a-z_])')) {
        $number = $match.Groups[1]
        $exitStarts[$number.Index] = if ($number.Value -match '^[+-]?0+$') { '[1;32m' } else { '[1;31m' }
        $exitEnds[$number.Index + $number.Length - 1] = $true
    }
    foreach ($range in @(Get-JobsUrlRanges $plain)) { $starts[$range.Start] = $true; $ends[$range.End - 1] = $true }
    $escape = [string][char]27; $active = ''; $inUrl = $false; $output = New-Object Text.StringBuilder
    for ($index = 0; $index -le $plain.Length; $index++) {
        if ($styles.ContainsKey($index)) {
            $tokens = $styles[$index]; [void]$output.Append($tokens)
            foreach ($match in [regex]::Matches($tokens, $sgr)) {
                $token = $match.Value; $code = $token.Substring(2, $token.Length - 3)
                $fields = $code.Split(';'); $reset = $code -eq ''
                for ($item = 0; $item -lt $fields.Count; $item++) {
                    if ($fields[$item] -eq '0') { $reset = $true }
                    if (@('38', '48', '58') -contains $fields[$item] -and $item + 1 -lt $fields.Count) {
                        if ($fields[$item + 1] -eq '2') { $item += 4 }
                        elseif ($fields[$item + 1] -eq '5') { $item += 2 }
                    }
                }
                if ($reset) { $active = '' }
                $active += $token
            }
            if ($inUrl) { [void]$output.Append($escape + '[32;4m') }
        }
        if ($index -eq $plain.Length) { break }
        if ($starts.ContainsKey($index)) { [void]$output.Append($escape + '[32;4m'); $inUrl = $true }
        if (!$inUrl -and $exitStarts.ContainsKey($index)) { [void]$output.Append($escape + $exitStarts[$index]) }
        [void]$output.Append($plain[$index])
        if (!$inUrl -and $exitEnds.ContainsKey($index)) { [void]$output.Append($escape + '[0m' + $active) }
        if ($ends.ContainsKey($index)) { [void]$output.Append($escape + '[0m' + $active); $inUrl = $false }
    }
    return $output.ToString()
}
# 按现行询问规则合成展示字符串，保持输入原文。
function Format-JobsDisplayText {
    param([AllowEmptyString()][string]$Text, [switch]$Question, [switch]$Color, [string]$BaseStyle = '')
    if (-not $Color) { return (Format-JobsUrlText $Text) }

    $escape = [string][char]27
    if ($Question) {
        $plain = Format-JobsUrlText $Text
        if ($plain.Length -eq 0) { return $plain }
        if ($plain -match '(?i)(?:退出[码碼]|exit[ -]?code)[ \t]*(?:[：:=为][ \t]*)?([+-]?[0-9]+)(?![0-9]|\.[0-9]|[a-z_])') {
            return Format-JobsUrlText ($escape + '[1;31m' + $plain + $escape + '[0m') -Color
        }
        return ($escape + '[1;31m' + $plain + $escape + '[0m')
    }

    $rendered = Format-JobsUrlText ($BaseStyle + $Text) -Color
    if ($BaseStyle) { $rendered += $escape + '[0m' }
    return $rendered
}
# 按调用者明确指定的ConsoleColor计算临时展示色。
function Get-JobsDisplayBaseStyle {
    param([Collections.IDictionary]$Parameters)
    $codes = @{ Black=30; DarkBlue=34; DarkGreen=32; DarkCyan=36; DarkRed=31; DarkMagenta=35; DarkYellow=33; Gray=37; DarkGray=90; Blue=94; Green=92; Cyan=96; Red=91; Magenta=95; Yellow=93; White=97 }
    $style = ''; $escape = [string][char]27
    if ($Parameters.ContainsKey('ForegroundColor')) { $style += $escape + '[' + $codes[[string]$Parameters.ForegroundColor] + 'm' }
    if ($Parameters.ContainsKey('BackgroundColor')) { $style += $escape + '[' + ($codes[[string]$Parameters.BackgroundColor] + 10) + 'm' }
    return $style
}
# 只在人类控制台渲染问句与URL，信息流和日志保持纯文本。
function Write-JobsEnterChoiceText {
    [CmdletBinding()]
    param([Parameter(Position=0)][AllowNull()][object]$Object, [switch]$NoNewline, [ConsoleColor]$ForegroundColor, [ConsoleColor]$BackgroundColor, [object]$Separator = ' ', [switch]$Question)
    $text = if ($Object -is [array]) { $Object -join [string]$Separator } else { [string]$Object }
    $plain = Format-JobsUrlText $text
    if (-not (Test-JobsEnterChoiceColor)) { Write-Host $plain -NoNewline:$NoNewline; return }
    $baseStyle = Get-JobsDisplayBaseStyle $PSBoundParameters
    $rendered = Format-JobsDisplayText $text -Question:$Question -Color -BaseStyle $baseStyle
    $message = New-Object Management.Automation.HostInformationMessage
    $message.Message = $plain
    $message.NoNewLine = [bool]$NoNewline
    if ($PSBoundParameters.ContainsKey('ForegroundColor')) { $message.ForegroundColor = $ForegroundColor }
    if ($PSBoundParameters.ContainsKey('BackgroundColor')) { $message.BackgroundColor = $BackgroundColor }
    Write-Information -MessageData $message -Tags 'JobsDisplay' -InformationAction SilentlyContinue
    [Console]::Write($rendered)
    if (-not $NoNewline) { [Console]::WriteLine() }
}
# Delegate the original reader, including secure input and EOF behavior, after prompt display.
function Read-JobsEnterChoiceHost {
    [CmdletBinding()]
    param([Parameter(Position=0)][string]$Prompt, [switch]$AsSecureString, [switch]$MaskInput)
    if (-not (Test-JobsEnterChoiceColor)) {
        $plainArguments = @{}
        foreach ($key in $PSBoundParameters.Keys) { $plainArguments[$key] = $PSBoundParameters[$key] }
        if ($plainArguments.ContainsKey('Prompt')) { $plainArguments.Prompt = Format-JobsUrlText $Prompt }
        return (Read-Host @plainArguments)
    }
    Write-JobsEnterChoiceText ($Prompt + ': ') -NoNewline -Question
    $readerArguments = @{}
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -ne 'Prompt') { $readerArguments[$key] = $PSBoundParameters[$key] }
    }
    return (Read-Host @readerArguments)
}

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Common.psm1') -DisableNameChecking
. (Resolve-JobsScriptLayoutPath (Join-Path $PSScriptRoot 'SdkDownloadOutput.ps1'))
. (Resolve-JobsScriptLayoutPath (Join-Path $PSScriptRoot 'HarmonyTools.ps1'))

function ConvertTo-JobsHarmonyPlainText {
    param([string]$Text)
    $escape = [regex]::Escape([string][char]27)
    $plain = $Text -replace ($escape + '\][^\x07]*(?:\x07|' + $escape + '\\)'), ''
    return $plain -replace ($escape + '\[[0-?]*[ -/]*[@-~]'), ''
}
# 将鸿蒙工具诊断写入当前展示与纯文本日志，保持原颜色职责。
function Write-JobsHarmonyMessage {
    param([string]$Text, [ConsoleColor]$Color)
    $Text = $Text -replace '\x1b\][^\x07]*(?:\x07|\x1b\\)', '' -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
    $Text = $Text -replace '(?i)([a-z][a-z0-9+.-]*://)[^\s/@]+@', '$1***@' -replace '(?i)(https?://[^\s?#]+)[?#][^\s]*', '$1?[已省略]' -replace '(?im)((?:token|password|secret|authorization)\s*[:=]\s*)\S+', '$1[已省略]'
    $plain = ConvertTo-JobsHarmonyPlainText $Text
    if ($PSBoundParameters.ContainsKey('Color')) { Write-JobsEnterChoiceText $plain -ForegroundColor $Color }
    else { Write-JobsEnterChoiceText $plain }
    if (Get-Variable -Name HarmonyLog -Scope Script -ErrorAction SilentlyContinue) {
        [IO.File]::AppendAllText($script:HarmonyLog, $plain + [Environment]::NewLine, (New-Object Text.UTF8Encoding($true)))
    }
}
# 按原宿主输入协议显示询问并读取原文，不改变业务选择。
function Read-JobsHarmonyInput {
    param([string]$Prompt)
    Write-JobsEnterChoiceText ($Prompt + '：') -NoNewline -Question
    $answer = [Console]::ReadLine()
    if ($null -eq $answer) { throw '输入已结束，停止操作。' }
    return $answer
}
function Get-JobsHarmonyArchitecture {
    $architecture = $env:PROCESSOR_ARCHITEW6432
    if ([string]::IsNullOrWhiteSpace($architecture)) { $architecture = $env:PROCESSOR_ARCHITECTURE }
    if ($architecture -ine 'AMD64') { throw 'Harmony 本地模拟器只支持 x64 Windows 10 / 11；Windows ARM、32 位系统和虚拟机不在官方支持范围：https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-emulator-requirements' }
    return 'x86_64'
}
function Test-JobsHarmonyDesktop {
    param([string]$Target)
    $desktop = [Environment]::GetFolderPath('DesktopDirectory')
    if (-not $Target -or -not $desktop -or -not [IO.Directory]::Exists($Target)) { return $false }
    return [string]::Equals([IO.Path]::GetFullPath($Target).TrimEnd('\', '/'), [IO.Path]::GetFullPath($desktop).TrimEnd('\', '/'), [StringComparison]::OrdinalIgnoreCase)
}
function Get-JobsHarmonyEmulator {
    param([string]$EmulatorBin = $env:HARMONY_EMULATOR_BIN, [switch]$InstallMissing)
    if ($EmulatorBin) {
        if (-not [IO.Path]::IsPathRooted($EmulatorBin) -or $EmulatorBin -match '[\x00-\x1f]' -or [IO.Path]::GetExtension($EmulatorBin) -ine '.exe') { throw 'HARMONY_EMULATOR_BIN 必须是无控制字符的 Emulator.exe 绝对路径。' }
        if (-not [IO.File]::Exists($EmulatorBin)) { throw ('指定 Emulator 不存在，不会改用其它工具：' + $EmulatorBin) }
        return [IO.Path]::GetFullPath($EmulatorBin)
    }
    $toolHome = $env:DEVECO_STUDIO_HOME
    if (-not $toolHome) { $toolHome = $env:TOOL_HOME }
    if ($toolHome) {
        if (-not [IO.Path]::IsPathRooted($toolHome) -or $toolHome -match '[\x00-\x1f]') { throw 'DEVECO_STUDIO_HOME / TOOL_HOME 必须是无控制字符的绝对路径。' }
        foreach ($relative in @('tools/emulator/Emulator.exe', 'emulator/Emulator.exe')) {
            $file = Join-Path $toolHome $relative
            if ([IO.File]::Exists($file)) { return [IO.Path]::GetFullPath($file) }
        }
        throw ('指定 DevEco / Command Line Tools 中没有 Emulator.exe，不会静默切换：' + $toolHome)
    }
    $candidates = @()
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $base) { continue }
        foreach ($relative in @('Huawei/DevEco Studio/tools/emulator/Emulator.exe', 'Huawei/DevEcoStudio/tools/emulator/Emulator.exe')) {
            $file = Join-Path $base $relative
            if ([IO.File]::Exists($file)) { $candidates += [IO.Path]::GetFullPath($file) }
        }
    }
    $toolsHome = Get-JobsHarmonyToolsHome
    if ([IO.Directory]::Exists($toolsHome)) {
        foreach ($directory in @(Get-ChildItem -LiteralPath $toolsHome -Directory -Filter 'clt-*')) {
            $file = Join-Path $directory.FullName 'emulator/Emulator.exe'
            if ([IO.File]::Exists($file)) { $candidates += $file }
        }
    }
    foreach ($command in @(Get-Command -Name 'Emulator.exe', 'Emulator' -CommandType Application -All -ErrorAction SilentlyContinue)) {
        if ([IO.File]::Exists($command.Source)) { $candidates += $command.Source }
    }
    $compatible = @()
    foreach ($candidate in @($candidates | Select-Object -Unique)) {
        try { Assert-JobsHarmonyCapabilities $candidate; $compatible += $candidate }
        catch { Write-JobsHarmonyMessage ('已排除不兼容工具：' + $candidate) }
    }
    if ($compatible.Count -gt 1) { throw '发现多份兼容 DevEco Emulator，请用 HARMONY_EMULATOR_BIN 明确选择。' }
    if ($compatible.Count -eq 1) { return $compatible[0] }
    if ($InstallMissing) { return Install-JobsHarmonyTools }
    throw '未找到兼容 DevEco Emulator；正常桌面菜单入口确认后会从 SDL 免登录镜像安装工具。只读 Check 不安装。'

}
function Invoke-JobsHarmonyQuery {
    param([string]$Emulator, [string[]]$Arguments)
    $result = if (($Arguments -join ' ') -ceq '-imageList -downloaded false') {
        Invoke-JobsSdkAcquire -Label 'Harmony 可下载系统镜像清单' -Operation { Invoke-JobsProcess -FilePath $Emulator -Arguments $Arguments -TimeoutSeconds 60 }
    } else { Invoke-JobsProcess -FilePath $Emulator -Arguments $Arguments -TimeoutSeconds 60 }
    $output = ConvertTo-JobsHarmonyPlainText $result.StdOut
    if ($result.ExitCode -ne 0) { throw ('Emulator ' + ($Arguments -join ' ') + ' 失败，退出码 ' + $result.ExitCode + [Environment]::NewLine + $output + (ConvertTo-JobsHarmonyPlainText $result.StdErr)) }
    $output = $output.TrimStart([char]0xfeff).Trim()
    $errorText = (ConvertTo-JobsHarmonyPlainText $result.StdErr).Trim()
    # 6.1.1.200 实测空结果不是 JSON；仅精确匹配成功响应，不吞掉未知错误。
    if (($Arguments -join ' ') -match '^-imageList -downloaded (true|false)$' -and [string]::IsNullOrEmpty($output) -and $errorText -ceq 'No images matching the criteria were found.') { return '[]' }
    if (($Arguments -join ' ') -ceq '-list -details' -and $output -ceq '[Empty]' -and [string]::IsNullOrEmpty($errorText)) { return '[]' }
    return $output
}
function Assert-JobsHarmonyCapabilities {
    param([string]$Emulator)
    $help = Invoke-JobsHarmonyQuery $Emulator @('-help')
    foreach ($flag in @('-create', '-imageList', '-list', '-start')) {
        if ($help -notmatch ('(?<![A-Za-z0-9_-])' + [regex]::Escape($flag) + '(?![A-Za-z0-9_-])')) { throw ('当前工具未确认支持 ' + $flag + '；需要具备创建功能的 DevEco Emulator 6.1+，不会使用 Android Emulator 或只启动旧实例。') }
    }
}
function ConvertFrom-JobsHarmonyJson {
    param([string]$Text, [string]$Label)
    if ([string]::IsNullOrWhiteSpace($Text) -or $Text[0] -notin @('[', '{')) { throw ($Label + ' 未返回可识别的 JSON，停止；请核对当前官方 Emulator 输出。') }
    try { $result = $Text | ConvertFrom-Json -ErrorAction Stop }
    catch { throw ($Label + ' JSON 无法解析，停止；不会按日志文字判断成功。') }
    return $result
}
function Get-JobsHarmonyImages {
    param([string]$Emulator, [switch]$Available)
    $downloadedFilter = 'true'
    if ($Available) { $downloadedFilter = 'false' }
    $text = Invoke-JobsHarmonyQuery $Emulator @('-imageList', '-downloaded', $downloadedFilter)
    if (-not $text.StartsWith('[')) { throw '镜像清单必须为官方 JSON 数组；没有开始创建。' }
    $records = @(ConvertFrom-JobsHarmonyJson $text '镜像清单')
    $images = @()
    $seen = @{}
    foreach ($record in $records) {
        if ($null -eq $record) { continue }
        foreach ($field in @('SoftWareVersion', 'deviceType', 'osVersion', 'downloaded', 'releaseType', 'upgradable')) {
            if ($null -eq $record.PSObject.Properties[$field]) { throw ('镜像清单缺少字段：' + $field) }
        }
        foreach ($field in @('SoftWareVersion', 'deviceType', 'osVersion', 'releaseType')) {
            if ($record.$field -isnot [string] -or [string]::IsNullOrWhiteSpace($record.$field) -or $record.$field -match '[\x00-\x1f]') { throw ('镜像字段类型或内容不合法：' + $field) }
        }
        foreach ($field in @('downloaded', 'upgradable')) {
            if ($record.$field -isnot [bool] -and ($record.$field -isnot [string] -or $record.$field -cnotin @('true', 'false'))) { throw ('镜像布尔字段不合法：' + $field) }
        }
        if ($record.releaseType -ine 'Release') { continue }
        $downloaded = $record.downloaded -is [bool] -and $record.downloaded
        if ($record.downloaded -is [string]) { $downloaded = $record.downloaded -ceq 'true' }
        if ($downloaded -eq [bool]$Available) { continue }
        $type = [string]$record.deviceType
        $version = [string]$record.osVersion
        if ($type -cnotmatch '^(?:[A-Za-z][A-Za-z0-9_-]*|2in1(?: Foldable)?)$' -or [string]::IsNullOrWhiteSpace($version) -or $version.StartsWith('-') -or $version -match '[\x00-\x1f]') { throw '镜像元数据不合法，停止。' }
        $key = $type.ToLowerInvariant() + '|' + $version
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $images += [pscustomobject]@{ DeviceType = $type; OsVersion = $version; Label = $type + ' | ' + $version }
    }
    return @($images | Sort-Object @{ Expression = { if ($_.DeviceType -ieq 'phone') { 0 } else { 1 } } }, DeviceType,
        @{ Expression = { if ($_.OsVersion -match 'HarmonyOS ([0-9]+\.[0-9]+\.[0-9]+)') { [version]$Matches[1] } else { [version]'0.0.0' } }; Descending = $true },
        @{ Expression = { if ($_.OsVersion -match '\(([0-9]+)') { [int]$Matches[1] } else { 0 } }; Descending = $true })
}
function Get-JobsHarmonyInstances {
    param([string]$Emulator)
    $text = Invoke-JobsHarmonyQuery $Emulator @('-list', '-details')
    $records = @(ConvertFrom-JobsHarmonyJson $text '实例清单')
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($record in $records) {
        if ($null -eq $record -or $null -eq $record.PSObject.Properties['name'] -or $record.name -isnot [string] -or [string]::IsNullOrWhiteSpace($record.name) -or $record.name -match '[\x00-\x1f]') { throw '实例清单必须包含无控制字符的真实字符串 name；没有按文本猜测结果。' }
        if (-not $names.Add($record.name)) { throw ('实例清单存在重复或大小写冲突名称，停止：' + $record.name) }
    }
    return $records
}
# 按当前层级保留查询状态并返回明确的选择、返回或取消结果。
function Select-JobsHarmonyChoice {
    param([string]$Title, [string[]]$Choices, [switch]$Child)
    $result = Select-JobsFzfItems $Title $Choices -Child:$Child -RequireConfirmation:$Child
    if ($result.Action -ceq 'selected') { return $result.Items[0] }
    $errorValue = New-Object OperationCanceledException('选择已取消，未执行业务。')
    $errorValue.Data['JobsPickerAction'] = $result.Action
    throw $errorValue
}
function New-JobsHarmonyName {
    param([object[]]$Existing = @(), [string]$Name)
    if ($Name -and ($Name -cnotmatch '\A[A-Za-z][A-Za-z0-9_+ ]{0,63}\z' -or $Name.EndsWith(' '))) { throw '实例名须以英文字母开头，仅含英文字母、数字、空格、下划线或加号，不能以空格结尾，最多 64 字符，不支持连字符 -。' }
    if ($Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') { throw '实例名不能使用 Windows 保留名。' }
    $requested = -not [string]::IsNullOrEmpty($Name)
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        if (-not $requested) { $Name = 'JobsHarmony_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '_' + [guid]::NewGuid().ToString('N').Substring(0, 6) }
        $collision = @($Existing | Where-Object { $null -ne $_ -and $_.name -ieq $Name }).Count -gt 0
        if (-not $collision) { return $Name }
        if ($requested) { throw ('已存在同名实例，拒绝覆盖：' + $Name) }
    }
    throw '无法生成唯一实例名，没有开始创建。'
}
# 同一机型下只列出官方清单中实际配套的系统。
function Select-JobsHarmonyImage {
    param([object[]]$Images, [string]$Model = '', [switch]$Download)
    $models = @($Images | ForEach-Object { $_.DeviceType } | Select-Object -Unique)
    $title = if ($Download) { '选择要下载的鸿蒙系统（Release，可能数 GB）' } else { '选择已下载的鸿蒙系统（Release）' }
    while ($true) {
        if (-not $Model) { $Model = Select-JobsHarmonyChoice '选择鸿蒙机型' $models -Child }
        $matching = @($Images | Where-Object { $_.DeviceType -ceq $Model })
        try { $version = Select-JobsHarmonyChoice $title @($matching | ForEach-Object { $_.OsVersion }) -Child }
        catch [OperationCanceledException] {
            if ($_.Exception.Data['JobsPickerAction'] -cne 'back') { throw }
            $Model = ''
            continue
        }
        $image = @($matching | Where-Object { $_.OsVersion -ceq $version })
        if ($image.Count -ne 1) { throw '机型与镜像组合不唯一，停止。' }
        return $image[0]
    }
}
# 区分空回车和方向键。回退时清掉已排队的重复按键。
function Read-JobsHarmonyNameInput {
    param([string]$Prompt)
    if ([Console]::IsInputRedirected -or $Host.Name -ne 'ConsoleHost') { return Read-JobsHarmonyInput $Prompt }
    Write-JobsEnterChoiceText ($Prompt + '：') -NoNewline -Question
    $answer = ''
    while ($true) {
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'LeftArrow' {
                [Console]::WriteLine()
                Clear-JobsHarmonyBackKeys
                return $null
            }
            'Escape' { throw [OperationCanceledException]::new('已取消，未创建模拟器。') }
            'Enter' { [Console]::WriteLine(); return $answer }
            'Backspace' {
                if ($answer.Length) {
                    $answer = $answer.Substring(0, $answer.Length - 1)
                    [Console]::Write("`b `b")
                }
            }
            default {
                if ([int]$key.KeyChar -in @(3,4,26)) { throw [OperationCanceledException]::new('输入已结束，未创建模拟器。') }
                if (-not [char]::IsControl($key.KeyChar)) {
                    $answer += $key.KeyChar
                    [Console]::Write($key.KeyChar)
                }
            }
        }
    }
}
function Clear-JobsHarmonyBackKeys {
    if ([Console]::IsInputRedirected) { return }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt 120) {
        if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) }
        else { Start-Sleep -Milliseconds 10 }
    }
}
function Read-JobsHarmonyName {
    param([object[]]$Existing)
    $proposed = New-JobsHarmonyName -Existing $Existing
    while ($true) {
        $name = Read-JobsHarmonyNameInput "模拟器名称（回车使用 $proposed，← 返回系统选择，Ctrl+C 取消）"
        if ($null -eq $name) { return $null }
        if ($name.Length -eq 0) { return $proposed }
        try { return New-JobsHarmonyName -Existing $Existing -Name $name }
        catch { Write-Warning $_.Exception.Message }
    }
}
function Show-JobsHarmonyCreationIntro {
    Write-JobsEnterChoiceText ('Jobs 新建 Harmony 模拟器 · 来源：' + $PSScriptRoot) -ForegroundColor Green
    Write-JobsEnterChoiceText '仅支持 x64 Windows 10 / 11 物理机。回车授权从 SDL 下载缺失的 CLT（约 2.60 GB），校验后安装到独立目录。健康工具直接复用，按需准备 fzf。' -ForegroundColor Green
    Write-JobsEnterChoiceText '先选机型，再选系统。缺少镜像时从官方清单选择并下载 Release 镜像。输入模拟器名或直接回车用默认名，核对清单后回车确认创建。← 返回上一层，Esc / Ctrl+C 取消菜单。' -ForegroundColor Green
    Write-JobsEnterChoiceText '下载或启动前请阅读许可，回车表示本人同意，非空取消。手机等模拟器受官方区域限制，账号授权在 DevEco Studio 完成。保留已有实例，不修改系统代理或持久 PATH，日志在当前用户工具目录。' -ForegroundColor Green
    do {
        $introAnswer = Read-JobsHarmonyInput '按回车继续，Ctrl+C 取消'
        if ($null -eq $introAnswer) { throw [OperationCanceledException]::new('输入已结束，未执行。') }
    } until ($introAnswer.Length -eq 0)
}
function Confirm-JobsHarmonyCreation {
    param($Image, [string]$Name, [string]$Emulator, [string]$Action)
    Write-JobsHarmonyMessage '━━━━ 鸿蒙模拟器创建清单 ━━━━' -Color Green
    Write-JobsHarmonyMessage ('机型：' + $Image.DeviceType) -Color Green
    Write-JobsHarmonyMessage ('系统：' + $Image.OsVersion) -Color Green
    Write-JobsHarmonyMessage ('模拟器名：' + $Name) -Color Green
    Write-JobsHarmonyMessage ('来源：Huawei DevEco Emulator · ' + $Emulator) -Color Yellow
    Write-JobsHarmonyMessage '实例与镜像目录沿用 DevEco 配置，机型使用官方模板。只新增，不覆盖现有设备。' -Color Yellow
    Write-JobsHarmonyMessage ('日志：' + $script:HarmonyLog) -Color Yellow
    $result = Select-JobsFzfItems '确认创建' @($Action) -RequireConfirmation -Child
    if ($result.Action -ceq 'back') { return $false }
    if ($result.Action -cne 'selected' -or $result.Items[0] -cne $Action) { throw [OperationCanceledException]::new('已取消，未创建模拟器。') }
    return $true
}

function Invoke-JobsHarmonyInteractive {
    param([string]$Emulator, [string[]]$Arguments)
    Write-JobsHarmonyMessage ('执行官方工具：' + $Emulator + ' ' + ($Arguments -join ' '))
    # 保留 stdin 与官方退出码；许可仅在本人明确同意后接受，-force 仅用于确认后的镜像安装。
    $global:LASTEXITCODE = -1
    & $Emulator @Arguments | Out-Host
    $code = $LASTEXITCODE
    if ($code -in @(130,143,-1073741510)) { throw (New-Object Management.Automation.PipelineStoppedException) }
    if ($code -ne 0) { throw ('Emulator 操作失败，退出码 ' + $code + '；保留官方输出和已生成的现场。') }
}
# -start 可与模拟器窗口同寿命，集成运行只等待 HDC 就绪。
function Start-JobsHarmonyEmulator {
    param([string]$Emulator, [string[]]$Arguments, [string]$LogPrefix)
    $quotedArguments = @($Arguments | ForEach-Object { Quote-JobsArgument -Value $_ })
    $standardError = $LogPrefix + '.emulator.stderr.log'
    $process = Start-Process -FilePath $Emulator -ArgumentList $quotedArguments -PassThru `
        -RedirectStandardOutput ($LogPrefix + '.emulator.stdout.log') -RedirectStandardError $standardError
    return [pscustomobject]@{ Process = $process; StandardError = $standardError }
}
function Assert-JobsHarmonyEmulatorStarted {
    param($Startup)
    if ($Startup -and $Startup.Process.HasExited -and $Startup.Process.ExitCode -ne 0) {
        throw "DevEco 启动进程提前退出（退出码 $($Startup.Process.ExitCode)）。诊断：$($Startup.StandardError)"
    }
}
# 官方清单可能保留 notset。只使用该实例日志中由同一 DevEco 程序监听的回环端口。
function Get-JobsHarmonyAutoPort {
    param([string]$Emulator, [string]$InstancePath)
    if (-not [IO.Path]::IsPathRooted($InstancePath) -or $InstancePath -match '["\x00-\x1f]') { return }
    $log = Join-Path $InstancePath 'Log/qemu.log'
    if (-not [IO.File]::Exists($log)) { return }
    $match = Get-Content -LiteralPath $log -Tail 1024 -Encoding UTF8 -ErrorAction SilentlyContinue | Select-String 'listen bridge socket port ([0-9]{1,5})\s*$' | Select-Object -Last 1
    if (-not $match) { return }
    $port = [int]$match.Matches[0].Groups[1].Value
    if ($port -lt 1 -or $port -gt 65535) { return }
    foreach ($connection in @(Get-NetTCPConnection -LocalAddress '127.0.0.1' -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) {
        $process = Get-Process -Id $connection.OwningProcess -ErrorAction SilentlyContinue
        if ($process -and $process.Path -ieq $Emulator) { return [string]$port }
    }
}
# 展示随工具分发的许可原文；只有用户明确回车同意后才执行官方接受命令。
function Confirm-JobsHarmonyLicenses {
    param([string]$Emulator)
    if ($script:HarmonyLicensesConfirmed) { return }
    $directory = Join-Path (Split-Path -Parent $Emulator) 'agreement'
    $files = @('HarmonyOS_SDK_Agreement.txt', 'HarmonyOS_Software_Service_Agreement.txt') | ForEach-Object { Join-Path $directory $_ }
    foreach ($file in $files) {
        if (-not [IO.File]::Exists($file) -or (Get-Item -LiteralPath $file).Length -eq 0) { throw ('找不到可供阅读的官方许可，未接受：' + $file) }
    }
    foreach ($file in $files) {
        Write-JobsHarmonyMessage ('官方许可原文：' + $file)
        Write-Host ([IO.File]::ReadAllText($file, [Text.Encoding]::UTF8))
    }
    if ((Read-JobsHarmonyInput '阅读以上全部协议后，回车表示本人同意并继续；任意非空输入取消').Length -ne 0) { throw '已取消许可确认，未下载或启动。' }
    Invoke-JobsHarmonyInteractive $Emulator @('-license', 'accept')
    $script:HarmonyLicensesConfirmed = $true
}
function Install-JobsHarmonyImage {
    param([string]$Emulator, [switch]$RunAfterCreate)
    Write-JobsHarmonyMessage '没有本地 Release 镜像，正在读取官方可下载清单（最长 60 秒）…'
    $available = @(Get-JobsHarmonyImages $Emulator -Available)
    if ($available.Count -eq 0) { throw '官方没有返回可下载的 Release 镜像，请在 DevEco Device Manager 核对网络或账号要求。' }
    $image = @(Select-JobsHarmonyImage $available -Download)
    $selected = $image[0].Label
    Write-JobsHarmonyMessage ('官方 Emulator 下载：' + $selected + '；目录沿用 DevEco 既有配置。')
    Write-JobsHarmonyMessage '已选择镜像，自动补齐；失败持续重试，Ctrl+C 可停止。'
    Confirm-JobsHarmonyLicenses $Emulator
    # 仅对已明确确认的新镜像安装跳过重复提示；创建与启动不用 -force。
    [void](Invoke-JobsSdkAcquire -Label ('Harmony 系统镜像：' + $image[0].Label) -Operation {
    Invoke-JobsHarmonyInteractive $Emulator @('-install', '-deviceType', $image[0].DeviceType, '-osVersion', $image[0].OsVersion, '-force')
    $installed = @(Get-JobsHarmonyImages $Emulator | Where-Object { $_.DeviceType -ieq $image[0].DeviceType -and $_.OsVersion -ceq $image[0].OsVersion })
    if ($installed.Count -ne 1) { throw '所选镜像下载未完成，保留现场自动重试。' }
    })
    $installed = @(Get-JobsHarmonyImages $Emulator | Where-Object { $_.DeviceType -ieq $image[0].DeviceType -and $_.OsVersion -ceq $image[0].OsVersion })
    Write-JobsHarmonyMessage ('已验证下载镜像：' + $installed[0].Label)
    return $installed[0]
}
function Get-JobsHarmonyInstanceVersion {
    param($Instance)
    $flat = $null
    $nested = $null
    if ($null -ne $Instance.PSObject.Properties['os.osVersion']) { $flat = $Instance.'os.osVersion' }
    if ($null -ne $Instance.PSObject.Properties['os'] -and $null -ne $Instance.os -and $null -ne $Instance.os.PSObject.Properties['osVersion']) { $nested = $Instance.os.osVersion }
    foreach ($value in @($flat, $nested)) {
        if ($null -ne $value -and ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value) -or $value -match '[\x00-\x1f]')) { throw '实例系统版本字段类型或内容不合法。' }
    }
    if ($null -ne $flat -and $null -ne $nested -and $flat -cne $nested) { throw '实例详情的平铺 / 嵌套系统版本冲突，停止验证。' }
    if ($null -ne $flat) { return $flat }
    if ($null -ne $nested) { return $nested }
    return ''
}
function Get-JobsHarmonyCheck {
    param([string]$EmulatorBin = $env:HARMONY_EMULATOR_BIN, [switch]$InstallMissing)
    [void](Get-JobsHarmonyArchitecture)
    $emulator = Get-JobsHarmonyEmulator $EmulatorBin -InstallMissing:$InstallMissing
    Assert-JobsHarmonyCapabilities $emulator
    $images = @(Get-JobsHarmonyImages $emulator)
    $instances = @(Get-JobsHarmonyInstances $emulator)
    return [pscustomobject]@{ Emulator = $emulator; Images = $images; Instances = $instances }
}
# 独立 CLT 的 sdk 与 emulator 同级；只补本次已核验的新实例，保留官方已有路径。
function Set-JobsHarmonyCreatedSdk {
    param([string]$Emulator, $Instance)
    $sdk = Join-Path (Split-Path -Parent (Split-Path -Parent $Emulator)) 'sdk'
    if (-not [IO.File]::Exists((Join-Path $sdk 'default/openharmony/toolchains/hdc.exe'))) { return }
    if ($null -eq $Instance.PSObject.Properties['instancePath'] -or $Instance.instancePath -isnot [string] -or $Instance.instancePath -match '[\x00-\x1f]' -or -not [IO.Path]::IsPathRooted($Instance.instancePath)) { throw '新实例路径无效，未写入 SDK 配置。' }
    $directory = $Instance.instancePath
    $config = Join-Path $directory 'config.ini'
    if ((Split-Path -Leaf $directory) -cne $Instance.name -or -not [IO.Directory]::Exists($directory) -or -not [IO.File]::Exists($config) -or ((Get-Item -LiteralPath $directory).Attributes -band [IO.FileAttributes]::ReparsePoint) -or ((Get-Item -LiteralPath $config).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw '新实例配置不存在、名称不一致或是链接，未写入 SDK 配置。' }
    $text = [IO.File]::ReadAllText($config)
    $names = @([regex]::Matches($text, '(?m)^name=([^\r\n]*)\r?$'))
    if ($names.Count -ne 1 -or $names[0].Groups[1].Value -cne $Instance.name) { throw '新实例配置中的名称不一致，未写入 SDK 配置。' }
    if ($text -match '(?m)^(?:sdkPath|harmonyos\.sdk\.path)=[^\r\n]+') { return }
    $text = [regex]::Replace($text, '(?m)^(?:sdkPath|harmonyos\.sdk\.path)=\r?\n?', '')
    $newline = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    if (-not $text.EndsWith("`n")) { $text += $newline }
    $text += 'sdkPath=' + [IO.Path]::GetFullPath($sdk) + $newline
    $temporary = Join-Path $directory ('.jobs-sdk-' + [guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllText($temporary, $text, (New-Object Text.UTF8Encoding($false)))
        [IO.File]::Replace($temporary, $config, [NullString]::Value)
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
    }
    Write-JobsHarmonyMessage ('已为新实例配置 CLT SDK：' + $sdk)
}
# 兼容官方平铺或嵌套端口；冲突字段不能用于自动运行。
function Get-JobsHarmonyFlutterPort {
    param($Record)
    $port = ''
    if ($null -ne $Record.PSObject.Properties['hw.hdc.port']) { $port = [string]$Record.'hw.hdc.port' }
    if ($null -ne $Record.PSObject.Properties['hw'] -and $null -ne $Record.hw -and $null -ne $Record.hw.PSObject.Properties['hdc'] -and $null -ne $Record.hw.hdc -and $null -ne $Record.hw.hdc.PSObject.Properties['port']) {
        $nested = [string]$Record.hw.hdc.port
        if ($port -and $port -cne $nested) { throw '新实例 HDC 端口字段冲突；未返回 Flutter 目标。' }
        $port = $nested
    }
    if ($port -ieq 'notset') { return '' }
    if ($port -and ($port -cnotmatch '^[0-9]{1,5}$' -or [int]$port -lt 1 -or [int]$port -gt 65535)) { throw '新实例 HDC 端口无效；未返回 Flutter 目标。' }
    return $port
}
# SDK 身份只取实例详情或其自身配置，不能用其它安装的 HDC 猜测目标。
function Get-JobsHarmonyFlutterSdk {
    param($Record)
    $paths = @()
    if ($null -ne $Record.PSObject.Properties['sdkPath'] -and -not [string]::IsNullOrWhiteSpace([string]$Record.sdkPath)) { $paths += [string]$Record.sdkPath }
    if ($null -ne $Record.PSObject.Properties['instancePath'] -and [IO.Path]::IsPathRooted([string]$Record.instancePath)) {
        $config = Join-Path $Record.instancePath 'config.ini'
        if ([IO.File]::Exists($config)) {
            if (((Get-Item -LiteralPath $Record.instancePath).Attributes -band [IO.FileAttributes]::ReparsePoint) -or ((Get-Item -LiteralPath $config).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw '新实例 SDK 配置是链接；未返回 Flutter 目标。' }
            $text = [IO.File]::ReadAllText($config)
            $names = @([regex]::Matches($text, '(?m)^name=([^\r\n]*)\r?$'))
            if ($names.Count -ne 1 -or $names[0].Groups[1].Value -cne $Record.name) { throw '新实例 SDK 配置名称不一致；未返回 Flutter 目标。' }
            foreach ($match in [regex]::Matches($text, '(?m)^(?:sdkPath|harmonyos\.sdk\.path)=([^\r\n]+)\r?$')) { $paths += $match.Groups[1].Value }
        }
    }
    $normalized = @()
    foreach ($path in $paths) {
        if (-not [IO.Path]::IsPathRooted($path) -or $path -match '[\x00-\x1f]') { throw '新实例 SDK 路径无效；未返回 Flutter 目标。' }
        $normalized += [IO.Path]::GetFullPath($path).TrimEnd('\', '/')
    }
    $unique = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $normalized) { [void]$unique.Add($path) }
    if ($unique.Count -ne 1) { throw '新实例 SDK 路径缺失或冲突；未返回 Flutter 目标。' }
    return $normalized[0]
}
# 只向 Flutter 调用方返回本次实例经 HDC 实际发现的精确目标。
function Write-JobsHarmonyFlutterTarget {
    param([string]$Emulator, $Instance, [int]$TimeoutSeconds = 180, $Startup)
    if (-not $env:JOBS_FLUTTER_CREATED_DEVICE_FILE) { return }
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    do {
        Assert-JobsHarmonyEmulatorStarted $Startup
        $instances = @(Get-JobsHarmonyInstances $Emulator)
        $current = @($instances | Where-Object { $_.name -ceq $Instance.name })
        if ($current.Count -ne 1) { throw '新实例身份不唯一；保留模拟器，未返回 Flutter 目标。' }
        $record = $current[0]
        foreach ($field in @('instancePath', 'uuid')) {
            if ($null -ne $Instance.PSObject.Properties[$field] -and ($null -eq $record.PSObject.Properties[$field] -or $record.$field -cne $Instance.$field)) { throw '新实例身份已变化；未返回 Flutter 目标。' }
        }
        $port = Get-JobsHarmonyFlutterPort $record
        $running = $null -ne $record.PSObject.Properties['isRunning'] -and ([string]$record.isRunning -ieq 'true')
        $autoPort = -not $port
        if ($running -and $autoPort -and $null -ne $record.PSObject.Properties['instancePath']) {
            $port = Get-JobsHarmonyAutoPort $Emulator $record.instancePath
        }
        if ($port -and $running) {
            foreach ($peer in $instances) {
                if ($peer.name -cne $record.name -and $null -ne $peer.PSObject.Properties['isRunning'] -and ([string]$peer.isRunning -ieq 'true') -and (Get-JobsHarmonyFlutterPort $peer) -ceq $port) { throw '多个运行实例使用同一 HDC 端口；未返回 Flutter 目标。' }
            }
            $sdk = Get-JobsHarmonyFlutterSdk $record
            foreach ($relative in @('default/openharmony/toolchains/hdc.exe', 'openharmony/toolchains/hdc.exe', 'toolchains/hdc.exe')) {
                $hdc = Join-Path $sdk $relative
                if (-not [IO.File]::Exists($hdc)) { continue }
                $result = Invoke-JobsProcess -FilePath $hdc -Arguments @('list', 'targets') -TimeoutSeconds 10
                $id = '127.0.0.1:' + $port
                if ($autoPort) {
                    if ($result.ExitCode -ne 0 -or $id -cnotin @($result.StdOut -split '\r?\n' | ForEach-Object { $_.Trim() })) {
                        Invoke-JobsProcess -FilePath $hdc -Arguments @('tconn', $id) -TimeoutSeconds 6 | Out-Null
                        continue
                    }
                    $identity = Invoke-JobsProcess -FilePath $hdc -Arguments @('-t', $id, 'shell', 'param', 'get', 'ohos.qemu.hvd.name') -TimeoutSeconds 6
                    if ($identity.ExitCode -ne 0 -or $identity.StdOut.Trim() -cne $record.name) { continue }
                }
                if ($result.ExitCode -eq 0 -and $id -cin @($result.StdOut -split '\r?\n' | ForEach-Object { $_.Trim() })) {
                    [IO.File]::WriteAllText($env:JOBS_FLUTTER_CREATED_DEVICE_FILE, "Harmony`t$id`n", (New-Object Text.UTF8Encoding($false)))
                    Write-JobsHarmonyMessage ('已确认本次实例 HDC 目标：' + $id + '；继续等待 Flutter 识别。')
                    return
                }
            }
        }
        if ([DateTime]::UtcNow -ge $deadline) { break }
        Write-JobsHarmonyMessage ('等待新实例 HDC 就绪：' + $Instance.name + '；Ctrl+C 取消。')
        Start-Sleep -Seconds 2
    } while ([DateTime]::UtcNow -lt $deadline)
    $detail = if ($Startup) { "诊断：$($Startup.StandardError)" } else { '' }
    throw "新实例已保留，但未确认唯一 HDC 目标。请在 DevEco Device Manager 检查。$detail"
}
# 集成运行在提交名称后直接创建并启动，桌面入口保留确认。
function Invoke-JobsHarmonySimulatorAction {
    param([string]$Target, [string]$EmulatorBin = $env:HARMONY_EMULATOR_BIN, [string]$Name, [switch]$NoStart, [switch]$RunAfterCreate)
    if ($RunAfterCreate -and ($NoStart -or -not $env:JOBS_FLUTTER_CREATED_DEVICE_FILE)) { throw '缺少 Flutter 模拟器创建上下文或启动选项冲突。' }
    if (-not (Test-JobsHarmonyDesktop $Target)) { throw '此入口仅适用于系统桌面空白。' }
    Remove-Variable -Name HarmonyLog -Scope Script -ErrorAction SilentlyContinue
    $script:HarmonyLicensesConfirmed = $false
    $ReturnToCaller = $RunAfterCreate
    $creationAction = if ($RunAfterCreate) { '创建并启动' } else { '创建模拟器' }
    Show-JobsHarmonyCreationIntro
    $logDirectory = Join-Path (Get-JobsInstallRoot) 'logs'
    [void][IO.Directory]::CreateDirectory($logDirectory)
    $script:HarmonyLog = Join-Path $logDirectory ('create-' + (Get-Date -Format 'yyyy-MM-dd-HH-mm-ss') + '-' + [guid]::NewGuid().ToString('N') + '.log')
    Write-JobsHarmonyMessage ('日志：' + $script:HarmonyLog)
    $check = Get-JobsHarmonyCheck $EmulatorBin -InstallMissing
    $model = ''
    $image = @()
    while ($true) {
        if (-not $image.Count) {
            try {
                if ($check.Images.Count -eq 0) {
                    $check.Images = @(Install-JobsHarmonyImage $check.Emulator)
                    $image = @($check.Images)
                } else {
                    $image = @(Select-JobsHarmonyImage $check.Images -Model $model)
                }
            } catch [OperationCanceledException] {
                if ($_.Exception.Data['JobsPickerAction'] -cne 'back' -or $ReturnToCaller) { throw }
                Show-JobsHarmonyCreationIntro
                continue
            }
        }
        if ($image.Count -ne 1) { throw '选择器返回了无效镜像。' }
        $model = $image[0].DeviceType
        $nameValue = if ($Name) { New-JobsHarmonyName -Existing $check.Instances -Name $Name }
                     else { Read-JobsHarmonyName $check.Instances }
        if ($null -eq $nameValue) { $image = @(); continue }
        if (Confirm-JobsHarmonyCreation $image[0] $nameValue $check.Emulator $creationAction) { break }
        if ($Name) { $image = @() }
    }
    $arguments = @('-create', $nameValue, '-deviceType', $image[0].DeviceType, '-osVersion', $image[0].OsVersion)

    $latest = @(Get-JobsHarmonyInstances $check.Emulator)
    [void](New-JobsHarmonyName -Existing $latest -Name $nameValue)
    Invoke-JobsHarmonyInteractive $check.Emulator $arguments
    try { $created = @((Get-JobsHarmonyInstances $check.Emulator) | Where-Object { $_.name -ceq $nameValue }) }
    catch { throw ('创建命令已返回，但详情回读失败；请保留现场去 Device Manager 核对，不自动重试。' + [Environment]::NewLine + $_.Exception.Message) }
    if ($created.Count -ne 1 -or $null -eq $created[0].PSObject.Properties['deviceType'] -or $created[0].deviceType -ine $image[0].DeviceType -or (Get-JobsHarmonyInstanceVersion $created[0]) -cne $image[0].OsVersion) { throw '创建命令已返回，但回读没有验证唯一且匹配的实例；请保留现场在 DevEco Device Manager 核对，不要当作创建成功或自动重试。' }
    Set-JobsHarmonyCreatedSdk -Emulator $check.Emulator -Instance $created[0]
    Write-JobsHarmonyMessage ('已验证新实例：' + $nameValue)
    if (-not $NoStart -and ($RunAfterCreate -or (Select-JobsFzfItems '是否启动刚创建的实例（按空格确认）' @('启动刚创建的实例') -ConfirmWithSpace).Action -ceq 'selected')) {
        Confirm-JobsHarmonyLicenses $check.Emulator
        $startArguments = @('-start', $nameValue)
        if ($RunAfterCreate) {
            $startup = Start-JobsHarmonyEmulator $check.Emulator $startArguments $script:HarmonyLog
            try {
                Write-JobsHarmonyMessage ('正在等待新实例 HDC 就绪：' + $nameValue + '；Ctrl+C 取消。')
                Write-JobsHarmonyFlutterTarget $check.Emulator $created[0] -Startup $startup
            } finally { $startup.Process.Dispose() }
        } else {
            Invoke-JobsHarmonyInteractive $check.Emulator $startArguments
            Write-JobsHarmonyMessage '启动命令已成功执行；设备启动就绪情况请查看模拟器窗口。'
            Write-JobsHarmonyFlutterTarget $check.Emulator $created[0]
        }
    }
}
function Invoke-JobsFeature {
    param([Parameter(Mandatory = $true)][string]$Target)
    Invoke-JobsHarmonySimulatorAction -Target (Resolve-JobsTarget $Target)
}
Export-ModuleMember -Function Invoke-JobsFeature
