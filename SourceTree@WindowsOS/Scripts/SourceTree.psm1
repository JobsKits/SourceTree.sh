# SourceTree.psm1 | Jobs Windows Sourcetree 动作
# Created by Jobs on 2026年10月23日，星期五.

# Jobs enter-choice emphasis is display-only; input and business decisions stay with callers.
# JOBS_WINGET_NECESSARY_NATIVE_V1_BEGIN
# 按Windows原生argv规则保留参数边界，不通过命令字符串求值。
function ConvertTo-JobsWingetNativeArgument {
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
# 隔离原生工具健康探针并限制单次时长，不改父进程环境。
function Invoke-JobsWingetNativeProbe {
    param([string]$Executable, [string[]]$NativeArguments, [string[]]$InputLines = @(), [switch]$Probe)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Executable
    $start.Arguments = (@($NativeArguments | ForEach-Object { ConvertTo-JobsWingetNativeArgument $_ }) -join ' ')
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = [bool]$Probe
    $start.StandardOutputEncoding = New-Object Text.UTF8Encoding($false)
    if ($Probe) { $start.StandardErrorEncoding = New-Object Text.UTF8Encoding($false) }
    foreach ($key in @('FZF_DEFAULT_OPTS', 'FZF_DEFAULT_OPTS_FILE', 'FZF_DEFAULT_COMMAND')) { [void]$start.EnvironmentVariables.Remove($key) }
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $start
    try {
        [void]$process.Start()
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $errorTask = if ($Probe) { $process.StandardError.ReadToEndAsync() } else { $null }
        $inputWriter = New-Object IO.StreamWriter($process.StandardInput.BaseStream, (New-Object Text.UTF8Encoding($false)))
        $inputWriter.NewLine = "`n"
        try { foreach ($line in $InputLines) { $inputWriter.WriteLine($line) } } finally { $inputWriter.Dispose() }
        if ($Probe) {
            if (-not $process.WaitForExit(10000)) {
                $process.Kill(); $process.WaitForExit()
                return [pscustomobject]@{ Code = 124; Lines = @(); Error = '原生工具健康探针超时（10 秒）。' }
            }
        } else { $process.WaitForExit() }
        $output = $outputTask.GetAwaiter().GetResult()
        $errorText = if ($errorTask) { $errorTask.GetAwaiter().GetResult() } else { '' }
        $lines = @()
        if ($output.Length -gt 0) { $lines = @($output.Replace("`r`n", "`n").TrimEnd([char]10) -split "`n") }
        return [pscustomobject]@{ Code = $process.ExitCode; Lines = $lines; Error = $errorText }
    } finally {
        try { if ($process.Id -gt 0 -and -not $process.HasExited) { $process.Kill(); $process.WaitForExit() } } catch { }
        $process.Dispose()
    }
}
# 只刷新当前进程的原生工具路径，不持久化环境变更。
function Update-JobsWingetNativePath {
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
# 只读发现当前用户已注册且能够运行的WinGet。
function Find-JobsNativeWinget {
    $command = Get-Command 'winget.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $candidates = @()
    if ($command) { $candidates += $command.Source }
    if ($env:LOCALAPPDATA) { $candidates += Join-Path $env:LOCALAPPDATA 'Microsoft/WindowsApps/winget.exe' }
    foreach ($candidate in @($candidates | Select-Object -Unique)) {
        if (-not [IO.File]::Exists($candidate)) { continue }
        try { $probe = Invoke-JobsWingetNativeProbe $candidate @('--version') -Probe; if ($probe.Code -eq 0) { return $candidate } } catch [Management.Automation.PipelineStoppedException] { throw } catch { }
    }
    return $null
}
# 仅必需安装分支准备当前用户App Installer，一次打开官方界面并等待复检。
function Get-JobsNativeRequiredWinget {
    $winget = Find-JobsNativeWinget
    if ($winget) { return $winget }
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw '当前不是 Windows，未调用 App Installer 或安装 Windows 依赖。' }
    Write-JobsWingetNativeStatus '本次需要 Windows 原生 App Installer/winget；仅注册当前用户已有组件，不接受许可或修改系统策略。'
    $registration = Get-Command Add-AppxPackage -ErrorAction SilentlyContinue
    if ($registration -and $registration.Parameters.ContainsKey('RegisterByFamilyName')) {
        try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop } catch { Write-JobsWingetNativeStatus ('App Installer 注册未就绪：' + $_.Exception.Message) }
        $winget = Find-JobsNativeWinget
        if ($winget) { Update-JobsWingetNativePath ([IO.Path]::GetDirectoryName($winget)); return $winget }
    }
    Write-JobsWingetNativeStatus '官方 App Installer：https://apps.microsoft.com/detail/9NBLGGH4NNS1；将打开一次官方页面。请按系统要求完成安装/许可，本入口持续复检并续行，Ctrl+C 停止等待。'
    Start-Process -FilePath 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1' -ErrorAction Stop | Out-Null
    while ($true) {
        Update-JobsWingetNativePath
        $winget = Find-JobsNativeWinget
        if ($winget) { return $winget }
        Write-JobsWingetNativeStatus '等待官方 App Installer 安装和当前用户注册；不会重复打开窗口，Ctrl+C 取消。'
        Start-Sleep -Seconds 3
    }
}
# 将原生包管理诊断安全送往业务展示与纯文本日志。
function Write-JobsWingetNativeStatus {
    [CmdletBinding()]
    param([string]$Text)
    $plain=$Text -replace '\x1b\][^\x07]*(?:\x07|\x1b\\)', '' -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
    $plain=$plain -replace '(?i)([a-z][a-z0-9+.-]*://)[^\s/@]+@', '$1***@' -replace '(?i)(https?://[^\s?#]+)[?#][^\s]*', '$1?[已省略]' -replace '(?im)((?:token|password|secret|authorization)\s*[:=]\s*)\S+', '$1[已省略]'
    foreach($name in @('Write-JobsFvmMessage','Write-JobsSetupMessage','Write-JobsWorkerMessage','Write-JobsStatus','Write-JobsLog')){
        $writer=Get-Command $name -CommandType Function -ErrorAction SilentlyContinue
        if($writer){&$writer $plain;return}
    }
    Write-Host $plain
}
# 捕获展示副本但保持原生stdin与许可交互；不传accept/disable，不自动接受许可或提升权限。
function Invoke-JobsNativeWinget {
    param([string]$Winget,[string[]]$Arguments)
    $text=New-Object Collections.Generic.List[string];$saved=$ErrorActionPreference;$failure=$null;$PSNativeCommandUseErrorActionPreference=$false
    try {
        $ErrorActionPreference='Continue';$global:LASTEXITCODE=-1
        &$Winget @Arguments 2>&1|ForEach-Object {$line=[string]$_;$text.Add($line);try{Write-JobsWingetNativeStatus $line -ErrorAction Stop}catch{$failure=$_.Exception;throw}}
        $code=$LASTEXITCODE
    }finally{$ErrorActionPreference=$saved}
    if($failure){throw $failure}
    return [pscustomobject]@{Code=$code;Text=($text-join"`n")}
}
# 只对必要工具的临时获取故障持续重试，取消和确定阻塞立即停止。
function Invoke-JobsNativeWingetRetry {
    param([string]$Winget,[string[]]$Arguments)
    $delay=1
    while($true){
        $result=Invoke-JobsNativeWinget $Winget $Arguments
        if($result.Code-in@(129,130,137,143,1223,1602,-1073741510,-2147023673)){throw(New-Object OperationCanceledException('本人已取消原生包管理操作。'))}
        if($result.Code-in@(3010,1641)){throw '包管理器要求重启，请本人处理后继续；不会自动重启。'}
        if($result.Code-eq0){return $result}
        $plain=$result.Text -replace '\x1b\][^\x07]*(?:\x07|\x1b\\)', '' -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
        $plain=$plain -replace '(?i)([a-z][a-z0-9+.-]*://)[^\s/@]+@', '$1***@' -replace '(?i)(https?://[^\s?#]+)[?#][^\s]*', '$1?[已省略]' -replace '(?im)((?:token|password|secret|authorization)\s*[:=]\s*)\S+', '$1[已省略]'
        if($plain-match'(?i)permission|access.denied|no.space|disk.full|hash|checksum|certificate|unauthor|license|agreement|unsupported|not.supported|unknown.command|unrecognized|no.applicable|no.package|no.installed.package|not.found|already.installed|no.available.upgrade|requires?.*reboot|权限|拒绝|空间不足|许可|协议|不支持|未知命令|无法找到|找不到|没有找到|不存在|无适用|已安装|需要重启') {throw ('原生包管理遇到明确阻塞，退出码 '+$result.Code+'：'+$plain)}
        Write-JobsWingetNativeStatus ('包管理网络获取失败；'+$delay+'秒后沿当前流程重试，Ctrl+C停止。')
        Start-Sleep -Seconds $delay;$delay=[Math]::Min(30,$delay*2)
    }
}
# JOBS_WINGET_NECESSARY_NATIVE_V1_END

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
. (Join-Path $PSScriptRoot 'SdkDownloadOutput.ps1/SdkDownloadOutput.ps1')
$script:LogFile = $null
# 清除展示中的认证信息，不修改业务参数。
function Protect-JobsText {
    param([string]$Text)
    $Text -replace '(?i)([a-z][a-z0-9+.-]*://)[^\s/@]+@','$1***@' -replace '(?i)(https?://[^\s?#]+)[?#][^\s]*','$1?[已省略]'
}
# 统一输出状态并保留纯文本日志。
function Write-JobsStatus {
    param([string]$Text)
    $safe = Protect-JobsText $Text
    Write-JobsEnterChoiceText $safe
    if ($script:LogFile) { Add-Content -LiteralPath $script:LogFile -Value $safe -Encoding UTF8 }
}
# 执行原生命令并保留失败退出码，参数始终以数组传递。
function Invoke-JobsTool {
    param([string]$Tool, [string[]]$Arguments, [string]$Directory, [switch]$Quiet, [switch]$AllowFailure)
    $command = Get-Command $Tool -ErrorAction Stop
    if ([IO.Path]::GetFileName($command.Source) -match '^(flutter|dart|fvm)(\.(bat|cmd|exe))?$') {
        Import-JobsSdkDownloadRoute
        $sdkResult = Invoke-JobsSdkRoutedCommand $command.Source $Arguments $Directory 1800
        if ($sdkResult.ExitCode -ne 0 -and -not $AllowFailure) { throw ('SDK/Flutter命令失败，退出码 '+$sdkResult.ExitCode) }
        return [pscustomobject]@{Code=$sdkResult.ExitCode;Text=($sdkResult.StdOut+[Environment]::NewLine+$sdkResult.StdErr)}
    }
    Push-Location -LiteralPath $Directory
    $previousPreference = $ErrorActionPreference
    $previousOutputEncoding = $OutputEncoding
    $previousConsoleEncoding = [Console]::OutputEncoding
    try {
        # Git 等工具输出 UTF8；系统 OEM 代码页会损坏中文仓库路径。
        $OutputEncoding = New-Object Text.UTF8Encoding($false)
        [Console]::OutputEncoding = $OutputEncoding
        $ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = 0
        $lines = @(& $command.Source @Arguments 2>&1 | ForEach-Object { $_.ToString() })
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousPreference
        $OutputEncoding = $previousOutputEncoding
        [Console]::OutputEncoding = $previousConsoleEncoding
        Pop-Location
    }
    $output = $lines -join "`n"
    if (-not $Quiet -and $output) { Write-JobsStatus $output }
    if ($code -ne 0 -and -not $AllowFailure) { throw "$Tool 执行失败，退出码 $code。" }
    [pscustomobject]@{ Code = $code; Text = $output }
}
# 将 Git 操作固定到明确工作树。
function Invoke-JobsGit {
    param([string]$Repository,[string[]]$Arguments,[switch]$AllowFailure,[switch]$Quiet)
    Invoke-JobsTool 'git' (@('-C',$Repository) + $Arguments) $Repository -AllowFailure:$AllowFailure -Quiet:$Quiet
}
# 拒绝目录联接，避免递归和写操作越过用户选定边界。
function Resolve-JobsDirectory {
    param([string]$Target)
    $item = Get-Item -LiteralPath $Target -Force
    if (-not $item.PSIsContainer) { $item = $item.Directory }
    $scan = $item
    while ($null -ne $scan) {
        if (($scan.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw '目标或上层目录是链接，停止。' }
        $scan = $scan.Parent
    }
    $item.FullName
}
# 仅返回实际仓库根，允许传入其内部普通路径。
function Resolve-JobsRepository {
    param([string]$Target)
    $dir = Resolve-JobsDirectory $Target
    $repository=(Invoke-JobsGit $dir @('rev-parse','--show-toplevel') -Quiet).Text.Trim()
    [IO.Path]::GetFullPath($repository)
}
# 危险动作必须精确输入 YES；没有输入时取消。
function Confirm-JobsDanger {
    param([string]$Message)
    Write-JobsStatus $Message
    $answer = Read-JobsEnterChoiceHost '输入全大写 YES（区分大小写） 执行；回车或其它输入取消'
    if ($answer -cne 'YES') { throw '已取消，未执行此危险操作。' }
}
# 只从资源管理器登记的 Jobs 宿主定位发布目录，兼容默认安装和本地构建。
function Get-JobsFlutterSetupRelease {
    $key = 'HKEY_CURRENT_USER\Software\Classes\CLSID\{55C8C7A9-8625-4AF0-8598-DFA975064F0C}'
    $owner = [Microsoft.Win32.Registry]::GetValue($key, 'JobsOwner', $null)
    $dll = [Microsoft.Win32.Registry]::GetValue($key + '\InprocServer32', '', $null)
    if ($owner -cne 'Jobs.WindowsExtension.v1' -or
        $dll -notmatch '^[A-Za-z]:\\.+\\extensions\\flutter-tools\\releases\\[^\\]+\\bin\\JobsFlutterToolsContextMenu\.dll$' -or
        -not [IO.File]::Exists($dll)) {
        throw '请先通过 Jobs 右键菜单管理面板安装 Flutter 开发工具并勾选「一键配置 Flutter 项目」。'
    }
    return [IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($dll))
}
# 仅为 Sourcetree 的窗口转发隔离环境。已有用户和系统配色约定仍交给独立控制台判断。
function Start-JobsFlutterSetupFromSourceTree {
    param([string]$Entry, [string]$Project)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = Join-Path $PSHOME 'powershell.exe'
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $arguments = @('-NoLogo', '-NoProfile', '-NonInteractive', '-File', $Entry, '-Target', $Project, '-Action', 'project-setup')
    $start.Arguments = ($arguments | ForEach-Object { ConvertTo-JobsWingetNativeArgument $_ }) -join ' '
    $environment = $start.EnvironmentVariables
    $flags = @('NO_COLOR', 'PLAIN_OUTPUT', 'FORCE_COLOR', 'CLICOLOR', 'ANSI_COLORS_DISABLED', 'npm_config_color')
    foreach ($name in @($environment.Keys)) {
        if ($name -match '^(SOURCE_?TREE|IS_SOURCETREE_RUNTIME$)') {
            [void]$environment.Remove($name)
        } elseif ($name -in $flags -or ($name -eq 'TERM' -and $environment[$name] -eq 'dumb')) {
            $value = [Environment]::GetEnvironmentVariable($name, 'User')
            if ($null -eq $value) { $value = [Environment]::GetEnvironmentVariable($name, 'Machine') }
            if ($null -eq $value) { [void]$environment.Remove($name) }
            else { $environment[$name] = $value }
        }
    }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw ('启动 Flutter 配置窗口失败，退出码 ' + $process.ExitCode) }
    } finally { $process.Dispose() }
}
# 核对当前发布版本和启用清单后，再把工程路径作为单独实参交给同一配置面板。
function Open-JobsFlutterSetup {
    param([string]$Project, [switch]$SourceTree)
    $runner = Import-Module (Join-Path $PSScriptRoot 'Features/JobsFlutterRunner/Scripts/Action.psm1') -Force -PassThru -DisableNameChecking
    & $runner { param($p) Assert-JobsFlutterProject $p } $Project
    $release = Get-JobsFlutterSetupRelease
    $root = [IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($release))
    $entry = Join-Path $release 'Scripts/OpenCmd.ps1'
    $state = Join-Path $root 'menu-state.txt'
    & $runner {
        param($entry, $state)
        [void](Assert-JobsRunnerDirectory ([IO.Path]::GetDirectoryName($entry)))
        Assert-JobsRunnerPlainFile $state
        Assert-JobsRunnerPlainFile $entry
        Assert-JobsRunnerPlainFile (Join-Path ([IO.Path]::GetDirectoryName($entry)) 'ProjectSetupDashboard.ps1')
    } $entry $state
    $menu = [IO.File]::ReadAllLines($state)
    if ($menu.Count -lt 3 -or $menu[0] -cne 'JobsFlutterTools-v1' -or $menu[1] -ne $release -or
        'project-setup' -cnotin $menu) {
        throw '当前 Flutter 右键工具未启用一键配置或发布目录失效，请在 Jobs 管理面板更新该功能。'
    }
    Write-JobsStatus "一键配置入口：$entry"
    if ($SourceTree) {
        Start-JobsFlutterSetupFromSourceTree $entry $Project
    } else {
        & $entry -Target $Project -Action 'project-setup'
        if (-not $?) { throw '启动 Flutter 配置窗口失败。' }
    }
    Write-JobsStatus '已转交 Flutter 项目配置窗口，请在窗口中选择平台并核对执行结果。'
}
# 复用随包携带的 Windows 业务模块，不要求安装右键扩展。
function Invoke-JobsFeatureModule {
    param([string]$Name,[string]$Target,[string]$Kind)
    $path = Join-Path $PSScriptRoot ('Features/' + $Name + '/Scripts/Action.psm1')
    $module = Import-Module $path -Force -DisableNameChecking -PassThru
    if ($Kind -eq 'android') { & $module { param($p) Invoke-JobsPackagerBuild -Project $p -Type 'all' } $Target }
    elseif ($Kind -eq 'ohos') {
        & $module {
            param($p, $log)
            if ($log) { $script:PackagerLog = $log }
            Invoke-JobsPackagerHarmonyBuild -Project $p -Type 'all'
        } $Target $script:LogFile
    }
    else { & $module { param($p) Invoke-JobsFeature -Target $p } $Target }
}
# 已确认的依赖拉取只准备本项目SDK，不进入代码生成或获取Protobuf工具。
function Invoke-JobsFlutterPubGet {
    param([string]$Project)
    $providerPath = Join-Path $PSScriptRoot 'Features/JobsFlutterCodegen/Scripts/Action.psm1'
    $provider = Import-Module $providerPath -Force -DisableNameChecking -PassThru
    $sdk = & $provider { param($p) Get-JobsCodegenRequiredSdk $p } $Project
    if ($null -eq $sdk -or $sdk -is [array] -or [string]::IsNullOrWhiteSpace([string]$sdk.Flutter)) { throw '本项目 SDK 准备没有返回唯一健康 Flutter；未执行 pub get。' }
    [void](Invoke-JobsTool ([string]$sdk.Flutter) @('pub','get') $Project)
}
# 项目锁定 FVM 时禁止静默使用全局 SDK。
function Get-JobsFlutter {
    param([string]$Project)
    if (-not (Test-Path -LiteralPath (Join-Path $Project 'pubspec.yaml') -PathType Leaf)) { throw '请指定 Flutter 根目录。' }
    $local = Join-Path $Project '.fvm/flutter_sdk/bin/flutter.bat'
    if ((Test-Path -LiteralPath (Join-Path $Project '.fvmrc')) -or (Test-Path -LiteralPath (Join-Path $Project '.fvm/fvm_config.json'))) {
        if (-not (Test-Path -LiteralPath $local -PathType Leaf)) { throw '工程锁定 FVM，但 SDK 不完整；请先初始化对应版本。' }
        return $local
    }
    if (Test-Path -LiteralPath $local -PathType Leaf) { return $local }
    (Get-Command flutter -ErrorAction Stop).Source
}
# 仅遍历自有源码，跳过链接、依赖、生成产物和嵌套仓库。
function Get-JobsSourceFiles {
    param([string]$Directory)
    foreach ($item in Get-ChildItem -LiteralPath $Directory -Force) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
        if ($item.PSIsContainer) {
            if ($item.Name -in @('.git','node_modules','Pods','.dart_tool','build','DerivedData','vendor','third_party','.import_backup','PodsManual')) { continue }
            if (Test-Path -LiteralPath (Join-Path $item.FullName '.git')) { continue }
            Get-JobsSourceFiles $item.FullName
        } else { $item }
    }
}
# 解码 package 指令内完整 UTF8 高位序列，ASCII 转义保持原样。
function Repair-JobsFlutterImports {
    param([string]$Project)
    $utf8 = New-Object Text.UTF8Encoding($false,$true)
    $backup = Join-Path $Project ('.import_backup/' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N'))
    $count = 0
    foreach ($sub in @('lib','test','integration_test')) {
        $dir = Join-Path $Project $sub
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
        foreach ($file in Get-JobsSourceFiles $dir) {
            if ($file.Extension -ne '.dart' -or $file.Name -match '\.(g|freezed|gr)\.dart$') { continue }
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            $text = $utf8.GetString($bytes)
            if ($text -match '(?im)Created by (?!Jobs\b)[^\r\n]+') { continue }
            $changed = [regex]::Replace($text,'(?m)^(\s*(?:import|export|part)\s+[''"]package:[^''"\r\n]+[''"])',{
                param($directive)
                [regex]::Replace($directive.Value,'(?:%[89a-fA-F][0-9a-fA-F])+',{
                    param($encoded)
                    try {
                        $values = [byte[]]@([regex]::Matches($encoded.Value,'%([0-9a-fA-F]{2})') | ForEach-Object { [Convert]::ToByte($_.Groups[1].Value,16) })
                        $utf8.GetString($values)
                    } catch { $encoded.Value }
                })
            })
            if ($changed -ceq $text) { continue }
            $relative = $file.FullName.Substring($Project.Length).TrimStart('\','/')
            $saved = Join-Path $backup $relative
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $saved))
            [IO.File]::WriteAllBytes($saved,$bytes)
            [IO.File]::WriteAllText($file.FullName,$changed,$utf8)
            $count++
        }
    }
    Write-JobsStatus "修复 $count 个自有 Dart 文件；备份：$backup"
}
# 读取回退目标和安全确认，返回与文本输入独立。
function Read-JobsResetConfiguration {
    param([string]$Prompt)
    if ([Console]::IsInputRedirected) {
        return @{ Action = 'selected'; Value = (Read-JobsEnterChoiceHost $Prompt) }
    }
    Write-JobsEnterChoiceText ($Prompt + '：') -NoNewline -Question
    $answer = New-Object Text.StringBuilder
    while ($true) {
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'LeftArrow' {
                while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) }
                [Console]::WriteLine()
                return @{ Action = 'back'; Value = '' }
            }
            'Escape' {
                [Console]::WriteLine()
                return @{ Action = 'cancel'; Value = '' }
            }
            'Enter' {
                [Console]::WriteLine()
                return @{ Action = 'selected'; Value = $answer.ToString() }
            }
            'Backspace' {
                if ($answer.Length -gt 0) {
                    $length = 1
                    if ($answer.Length -ge 2 -and [char]::IsSurrogatePair($answer[$answer.Length - 2], $answer[$answer.Length - 1])) {
                        $length = 2
                    }
                    [void]$answer.Remove($answer.Length - $length, $length)
                    [Console]::Write("`b `b")
                }
            }
            default {
                if (($key.Modifiers -band [ConsoleModifiers]::Control) -and $key.Key -in @('D', 'Z')) {
                    [Console]::WriteLine()
                    return @{ Action = 'cancel'; Value = '' }
                }
                if (-not [char]::IsControl($key.KeyChar)) {
                    [void]$answer.Append($key.KeyChar)
                    [Console]::Write($key.KeyChar)
                }
            }
        }
    }
}
# soft 校验 upstream；hard 固定提交号并输入精确 YES 才执行。
function Reset-JobsCommit {
    param([string]$Repository,[string]$Option,[string]$Value)
    $selectMode = -not $Option
    $selectTarget = -not $Value
    $stage = 'mode'
    while ($true) {
        switch ($stage) {
            'mode' {
                if ($selectMode) { $Option = Read-JobsEnterChoiceHost 'soft=回退未推送提交；hard=选择提交；回车取消' }
                if ($Option -eq 'soft') {
                    $upstream = (Invoke-JobsGit $Repository @('rev-parse','--verify','@{upstream}^{commit}') -Quiet).Text.Trim()
                    [void](Invoke-JobsGit $Repository @('merge-base','--is-ancestor',$upstream,'HEAD') -Quiet)
                    [void](Invoke-JobsGit $Repository @('reset','--soft',$upstream))
                    return
                }
                if ($Option -ne 'hard') { throw '已取消或不支持的回退模式。' }
                $stage = 'target'
            }
            'target' {
                if ($selectTarget) {
                    [void](Invoke-JobsGit $Repository @('log','-20','--format=%H %s'))
                    if ($selectMode) {
                        $selection = Read-JobsResetConfiguration '输入目标提交/tag/reflog 表达式；← 返回回退模式；Esc 取消'
                        if ($selection.Action -eq 'back') { $stage = 'mode'; continue }
                        if ($selection.Action -ne 'selected') { throw '已取消，未执行此危险操作。' }
                        $Value = $selection.Value
                    } else {
                        $Value = Read-JobsEnterChoiceHost '输入目标提交/tag/reflog 表达式'
                    }
                }
                $stage = 'confirm'
            }
            'confirm' {
                $commit = (Invoke-JobsGit $Repository @('rev-parse','--verify',($Value + '^{commit}')) -Quiet).Text.Trim()
                $message = "仓库：$Repository；hard 回退 $commit，舍弃本仓已跟踪修改，保留子模块工作树。"
                if ($selectTarget -or $selectMode) {
                    $backLabel = if ($selectTarget) { '回退目标' } else { '回退模式' }
                    Write-JobsStatus $message
                    $confirmation = Read-JobsResetConfiguration "输入全大写 YES（区分大小写）执行；← 返回$backLabel；其它输入取消"
                    if ($confirmation.Action -eq 'back') {
                        $stage = if ($selectTarget) { 'target' } else { 'mode' }
                        continue
                    }
                    if ($confirmation.Action -ne 'selected' -or $confirmation.Value -cne 'YES') { throw '已取消，未执行此危险操作。' }
                } else {
                    Confirm-JobsDanger $message
                }
                [void](Invoke-JobsGit $Repository @('-c','submodule.recurse=false','reset','--hard','--no-recurse-submodules',$commit))
                return
            }
        }
    }
}
# 只拉取使用明确 upstream，预检递归 gitlink 后按固定版本检出。
function Receive-JobsRepository {
    param([string]$Repository)
    $branch = (Invoke-JobsGit $Repository @('symbolic-ref','--quiet','--short','HEAD') -Quiet).Text.Trim()
    $remote = (Invoke-JobsGit $Repository @('config',('branch.'+$branch+'.remote')) -Quiet).Text.Trim()
    $merge = (Invoke-JobsGit $Repository @('config',('branch.'+$branch+'.merge')) -Quiet).Text.Trim()
    if ($remote -eq '.' -or $merge -notmatch '^refs/heads/' -or -not $remote) { throw '缺少明确远程 upstream。' }
    $url=(Invoke-JobsGit $Repository @('remote','get-url',$remote) -Quiet).Text
    Write-JobsStatus "来源：$remote $(Protect-JobsText $url)；目标：$Repository；分支：$merge"
    [void](Invoke-JobsGit $Repository @('fetch','--no-recurse-submodules',$remote,$merge))
    $target=(Invoke-JobsGit $Repository @('rev-parse','FETCH_HEAD^{commit}') -Quiet).Text.Trim()
    [void](Invoke-JobsGit $Repository @('merge-base','--is-ancestor','HEAD',$target) -Quiet)
    $dirty=(Invoke-JobsGit $Repository @('status','--porcelain','--untracked-files=all','--ignore-submodules=all') -Quiet).Text
    $children=@(Get-JobsRepositoryQueue $Repository)
    foreach ($child in $children) {
        if ($child -eq $Repository) { continue }
        if ((Invoke-JobsGit $child @('status','--porcelain','--untracked-files=all','--ignore-submodules=none') -Quiet).Text) { throw "子仓存在修改，保留并停止：$child" }
        $head=(Invoke-JobsGit $child @('rev-parse','HEAD') -Quiet).Text.Trim()
        if ((Invoke-JobsGit $child @('rev-list',$head,'--not','--remotes') -Quiet).Text) { throw "子仓有未发布的独有提交，保留并停止：$child" }
    }
    if ($dirty) {
        Write-JobsStatus $dirty
        Confirm-JobsDanger "本仓存在修改：$Repository。YES 仅舍弃本仓已跟踪内容；未跟踪文件保留，冲突时 Git 停止。"
        [void](Invoke-JobsGit $Repository @('-c','submodule.recurse=false','reset','--hard','--no-recurse-submodules','HEAD'))
    }
    [void](Invoke-JobsGit $Repository @('merge','--ff-only','--no-edit',$target))
    [void](Invoke-JobsGit $Repository @('submodule','sync','--recursive'))
    [void](Invoke-JobsGit $Repository @('submodule','update','--init','--recursive','--checkout'))
}
# 子仓先于父仓，未初始化子模块停止，避免误交空目录。
function Get-JobsRepositoryQueue {
    param([string]$Repository)
    $moduleFile=Join-Path $Repository '.gitmodules'
    if (Test-Path -LiteralPath $moduleFile -PathType Leaf) {
        $result=Invoke-JobsGit $Repository @('config','--file',$moduleFile,'--get-regexp','^submodule\..*\.path$') -Quiet -AllowFailure
        if ($result.Code -notin @(0,1)) { throw '无法读取子模块。' }
        foreach ($line in @($result.Text -split "`n")) {
            if (-not $line) { continue }
            $rel=($line -split '\s+',2)[1]
            $path=[IO.Path]::GetFullPath((Join-Path $Repository $rel))
            if (-not $path.StartsWith($Repository.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw '子模块越界。' }
            if (-not (Test-Path -LiteralPath (Join-Path $path '.git'))) { throw "子模块未初始化：$path" }
            $root=Resolve-JobsRepository $path
            if ($root.Replace('\','/').TrimEnd('/') -ine $path.Replace('\','/').TrimEnd('/')) { throw "子模块工作树错位：$path" }
            Get-JobsRepositoryQueue $path
        }
    }
    $Repository
}
# 保存队列阶段；失败仓复用同一提交，状态文件从不作为代码执行。
function Save-JobsPushCheckpoint {
    param([string]$Path,$State)
    $temporary=$Path+'.'+[guid]::NewGuid().ToString('N')
    [IO.File]::WriteAllText($temporary,($State|ConvertTo-Json -Depth 10),(New-Object Text.UTF8Encoding($true)))
    Move-Item -LiteralPath $temporary -Destination $Path -Force
}
# 配置只存摘要，续跑可识别远端/映射变化，不把凭据写入状态。
function Get-JobsPushConfigHash {
    param([string]$Repository)
    $text=(Invoke-JobsGit $Repository @('config','--null','--list','--show-origin') -Quiet).Text
    $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text))).Replace('-','') }
    finally { $sha.Dispose() }
}
# 拒绝未完成操作和锁，不能把未解决现场自动暂存成新提交。
function Assert-JobsGitReady {
    param([string]$Repository)
    $gitdir=(Invoke-JobsGit $Repository @('rev-parse','--absolute-git-dir') -Quiet).Text.Trim()
    foreach($entry in @('index.lock','MERGE_HEAD','CHERRY_PICK_HEAD','REVERT_HEAD','rebase-merge','rebase-apply','sequencer')) {
        if(Test-Path -LiteralPath (Join-Path $gitdir $entry)){throw "存在未完成 Git 操作/锁：$Repository / $entry"}
    }
    if((Invoke-JobsGit $Repository @('ls-files','--unmerged') -Quiet).Text){throw "存在未合并索引：$Repository"}
}
# 续跑只接受原分支、原提交、原配置；已完成线路按远端真值重新核验。
function Assert-JobsPushEntry {
    param($Entry,[switch]$Remote)
    Assert-JobsGitReady $Entry.Path
    $now=(Invoke-JobsGit $Entry.Path @('rev-parse','HEAD') -Quiet).Text.Trim()
    $branch=(Invoke-JobsGit $Entry.Path @('symbolic-ref','--quiet','--short','HEAD') -Quiet).Text.Trim()
    if($now -cne $Entry.Head -or $branch -cne $Entry.Branch -or (Get-JobsPushConfigHash $Entry.Path) -cne $Entry.ConfigHash -or (Invoke-JobsGit $Entry.Path @('status','--porcelain','--ignore-submodules=none') -Quiet).Text){throw '检查点之后仓库/配置发生变化；保留现场，请选择从头执行。'}
    if($Remote){
        foreach($target in @($Entry.Targets)){
            $actual=(Invoke-JobsGit $Entry.Path @('ls-remote','--heads',$target.Remote,('refs/heads/'+$target.Branch)) -Quiet).Text
            if(($actual -split '\s+')[0] -cne $Entry.Head){throw '已完成仓库的远端发生变化，请从头执行。'}
        }
    }
}
# 逐层使用现有分支，获取全部线路后整合并显式推送同一 HEAD。
function Invoke-JobsPushCore {
    param([string]$Repository)
    $queue=@(Get-JobsRepositoryQueue $Repository)
    $gitdir=(Invoke-JobsGit $Repository @('rev-parse','--absolute-git-dir') -Quiet).Text.Trim()
    $checkpoint=Join-Path $gitdir 'jobs-windows-push-checkpoint.json'
    $state=[pscustomobject]@{Version=2;Queue=$queue;Done=@();Active=$null}
    if(Test-Path -LiteralPath $checkpoint){
        $saved=Get-Content -LiteralPath $checkpoint -Raw -Encoding UTF8|ConvertFrom-Json
        if((Read-JobsEnterChoiceHost '已有中断检查点：R 从失败处继续；其它从头执行') -ceq 'R'){
            if($saved.Version -ne 2 -or ($saved.Queue -join "`n") -cne ($queue -join "`n")){throw '检查点版本或队列变化，不能继续旧状态。'}
            for($i=0;$i -lt @($saved.Done).Count;$i++){
                if($saved.Done[$i].Path -cne $queue[$i]){throw '完成队列不是连续前缀，停止。'}
                Assert-JobsPushEntry $saved.Done[$i] -Remote
            }
            if($null -ne $saved.Active){
                if($saved.Active.Path -cne $queue[@($saved.Done).Count]){throw '失败仓与队列不匹配。'}
                Assert-JobsPushEntry $saved.Active
            }
            $state=$saved
        }
    }
    Confirm-JobsDanger ("将对子仓到父仓依次暂存全部修改、空消息提交、推送各明确线路：`n"+($queue -join "`n"))
    Save-JobsPushCheckpoint $checkpoint $state
    foreach($repo in $queue){
        if(@($state.Done|Where-Object Path -eq $repo).Count){continue}
        Assert-JobsGitReady $repo
        if($null -eq $state.Active){
            if((Split-Path -Leaf $repo) -eq 'JobsOCBaseConfigDemo@ByPods' -or (Invoke-JobsGit $repo @('remote','-v') -Quiet).Text -match 'Gitee@snapshot'){throw '独立快照仓库必须使用专用流程。'}
            $branch=(Invoke-JobsGit $repo @('symbolic-ref','--short','--quiet','HEAD') -Quiet).Text.Trim()
            if(-not $branch){throw "游离 HEAD：$repo；先恢复明确的已有分支。"}
            $remotes=@(((Invoke-JobsGit $repo @('remote') -Quiet).Text -split "`n")|Where-Object{$_})
            if(-not $remotes.Count){throw "没有远端：$repo"}
            $targets=@()
            foreach($remote in $remotes){
                $override=Invoke-JobsGit $repo @('config','--local',('remote.'+$remote+'.jobsPushBranch')) -Quiet -AllowFailure
                if($override.Code -notin @(0,1)){throw '读取目标分支失败。'}
                $target=$override.Text.Trim()
                if(-not $target){
                    if($remote -eq 'gitee'){$target='gitee'}
                    else{
                        $upstreamRemote=(Invoke-JobsGit $repo @('config',('branch.'+$branch+'.remote')) -Quiet -AllowFailure).Text.Trim()
                        if($upstreamRemote -eq $remote){$target=(Invoke-JobsGit $repo @('config',('branch.'+$branch+'.merge')) -Quiet).Text.Trim() -replace '^refs/heads/',''}
                        else{throw "$repo 的 $remote 目标分支不明确；配置本仓 remote.$remote.jobsPushBranch 后重试。"}
                    }
                }
                [void](Invoke-JobsGit $repo @('check-ref-format','--branch',$target) -Quiet)
                $fetchUrls=@(((Invoke-JobsGit $repo @('remote','get-url','--all',$remote) -Quiet).Text -split "`n")|Where-Object{$_})
                $pushUrls=@(((Invoke-JobsGit $repo @('remote','get-url','--push','--all',$remote) -Quiet).Text -split "`n")|Where-Object{$_})
                if($fetchUrls.Count -ne 1 -or $pushUrls.Count -ne 1 -or $fetchUrls[0] -cne $pushUrls[0]){throw "$remote 存在不同或多个 pushurl；本动作在提交前停止，请使用明确单线路配置。"}
                Write-JobsStatus "来源：$remote $(Protect-JobsText $fetchUrls[0])；仓库：$repo；分支：$target"
                [void](Invoke-JobsGit $repo @('fetch','--no-recurse-submodules',$remote,('refs/heads/'+$target)))
                $commit=(Invoke-JobsGit $repo @('rev-parse','FETCH_HEAD^{commit}') -Quiet).Text.Trim()
                $targets+=[pscustomobject]@{Remote=$remote;Branch=$target;Commit=$commit}
            }
            [void](Invoke-JobsGit $repo @('add','--all'))
            $messageFile=Join-Path ([IO.Path]::GetTempPath()) ('jobs-empty-message-'+[guid]::NewGuid().ToString('N'))
            [IO.File]::WriteAllBytes($messageFile,[byte[]]@())
            try{[void](Invoke-JobsGit $repo @('commit','--allow-empty-message','--allow-empty','--file',$messageFile))}
            finally{Remove-Item -LiteralPath $messageFile}
            $state.Active=[pscustomobject]@{Path=$repo;Branch=$branch;Head=(Invoke-JobsGit $repo @('rev-parse','HEAD') -Quiet).Text.Trim();ConfigHash=(Get-JobsPushConfigHash $repo);Targets=$targets;Stage='committed'}
            Save-JobsPushCheckpoint $checkpoint $state
        }
        if($state.Active.Stage -eq 'committed'){
            foreach($target in @($state.Active.Targets)){
                [void](Invoke-JobsGit $repo @('merge','--no-edit',$target.Commit))
                $state.Active.Head=(Invoke-JobsGit $repo @('rev-parse','HEAD') -Quiet).Text.Trim()
                Save-JobsPushCheckpoint $checkpoint $state
            }
            $state.Active.Stage='ready'
            Save-JobsPushCheckpoint $checkpoint $state
        }
        if($state.Active.Stage -ne 'ready'){throw '未知检查点阶段。'}
        $head=$state.Active.Head
        foreach($target in @($state.Active.Targets)){
            [void](Invoke-JobsGit $repo @('push',$target.Remote,('HEAD:refs/heads/'+$target.Branch)))
            $actual=(Invoke-JobsGit $repo @('ls-remote','--heads',$target.Remote,('refs/heads/'+$target.Branch)) -Quiet).Text
            if(($actual -split '\s+')[0] -cne $head){throw '远端提交核验失败；保留当前仓检查点。'}
        }
        $state.Done=@($state.Done)+@($state.Active)
        $state.Active=$null
        Save-JobsPushCheckpoint $checkpoint $state
    }
    Remove-Item -LiteralPath $checkpoint
}
# 用操作系统排他锁保护整个推送队列，异常退出也会释放句柄。
function Push-JobsRepositoryTree {
    param([string]$Repository)
    $gitdir=(Invoke-JobsGit $Repository @('rev-parse','--absolute-git-dir') -Quiet).Text.Trim()
    $lease=[IO.File]::Open((Join-Path $gitdir 'jobs-windows-push.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try { Invoke-JobsPushCore $Repository }
    finally { $lease.Dispose() }
}
# 重新发现可直接执行的 Node，保留稳定入口而非解析到具体安装版本。
function Find-JobsCommitNode {
    param([string]$Repository)
    $candidates = New-Object 'System.Collections.Generic.List[string]'
    foreach ($name in @('node.exe', 'node')) {
        foreach ($command in @(Get-Command $name -CommandType Application -ErrorAction SilentlyContinue)) {
            if ($command.Source) { $candidates.Add($command.Source) }
        }
    }
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($base) { $candidates.Add((Join-Path $base 'nodejs/node.exe')) }
    }
    if ($env:LOCALAPPDATA) { $candidates.Add((Join-Path $env:LOCALAPPDATA 'Programs/nodejs/node.exe')) }
    if ($env:NVM_SYMLINK) { $candidates.Add((Join-Path $env:NVM_SYMLINK 'node.exe')) }
    foreach ($candidate in @($candidates | Select-Object -Unique)) {
        if (($candidate -replace '\\','/') -match '/Cellar/node(?:@[^/]+)?/|\.app/Contents/') { continue }
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $probe = 'process.exit(Number(process.versions.node.split(''.'')[0]) < 20 ? 1 : 0)'
        $result = Invoke-JobsTool $candidate @('--input-type=module','--eval',$probe) $Repository -Quiet -AllowFailure
        if ($result.Code -eq 0) { return $candidate }
    }
    throw '没有可用的 Node.js 20 或更新版本；请修复稳定入口后重试，已保留本仓过滤器配置。'
}
# 仅修复有自有安装记录的本仓驱动；嵌入与 MacOS 相同的受控检查和真实 Git 探针。
function Repair-JobsCommitMarkdownFilter {
    param([string]$Repository)
    $configured = Invoke-JobsGit $Repository @('config', '--get-regexp', '^filter\.jobs-markdown-toc\.') -Quiet -AllowFailure
    if ($configured.Code -eq 1) {
        Write-JobsStatus '本仓未配置 jobs-markdown-toc，跳过；不自动安装。'
        return
    }
    if ($configured.Code -ne 0) { throw ('读取目录过滤器配置失败：' + $configured.Text) }
    $node = Find-JobsCommitNode $Repository
    $source = @'
// Repair only a recorded repository-local Jobs driver; probe Git without touching its index.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { spawnSync } from 'node:child_process';

const [root, node] = process.argv.slice(2);
const driver = 'filter.jobs-markdown-toc';
const script = '.jobs-markdown-toc/MarkdownToc.mjs';
const keys = ['clean', 'smudge', 'required'].map(key => `${driver}.${key}`);
const quote = value => "'" + value.replaceAll("'", "'\\''") + "'";
// Execute Git with binary input/output and explicit accepted exit codes.
function git(args, input, env = process.env, allowed = [0]) {
  const result = spawnSync('git', ['-C', root, ...args], { input, env, maxBuffer: 64 * 1024 * 1024 });
  if (result.error || !allowed.includes(result.status)) {
    throw new Error(result.error?.message || result.stderr?.toString() || `Git 失败：${args[0]} (${result.status})`);
  }
  return result;
}
// Read all values so ownership checks can distinguish local records from overrides.
function values(key, local = false) {
  const result = git(['config', ...(local ? ['--local'] : []), '--null', '--get-all', key], undefined, process.env, [0, 1]);
  return result.status === 1 ? [] : result.stdout.toString().split('\0').slice(0, -1);
}
// Compare recorded configuration arrays without normalizing user values.
function same(left, right) { return JSON.stringify(left) === JSON.stringify(right); }
// Snapshot only this driver's repository-local fields.
function current() { return Object.fromEntries(keys.map(key => [key, values(key, true)])); }
// Permit missing manifest documents without following symlinks.
function regular(file, allowMissing = false) {
  let cursor = path.parse(file).root;
  let stats;
  for (const piece of file.slice(cursor.length).split(path.sep)) {
    cursor = path.join(cursor, piece);
    try {
      stats = fs.lstatSync(cursor);
    } catch (error) {
      if (allowMissing && ['ENOENT', 'ENOTDIR'].includes(error.code)) return false;
      throw error;
    }
    if (stats.isSymbolicLink()) throw new Error(`保留符号链接，停止修复：${cursor}`);
  }
  if (!stats?.isFile()) throw new Error(`不是普通文件：${file}`);
  return true;
}
// Recognize only the quoted command format emitted by the Jobs installer.
function executable(command, mode) {
  const suffix = ` ${quote(script)} ${mode}`;
  if (!command?.endsWith(suffix)) throw new Error('驱动不是本仓标准命令，保留配置。');
  const prefix = command.slice(0, -suffix.length);
  const candidate = prefix.slice(1, -1).replaceAll("'\\''", "'");
  if (prefix !== quote(candidate) || !/^(?:.*[/\\])?node(?:\.exe)?$/i.test(candidate)) {
    throw new Error('驱动不是可识别的 Node 命令，保留配置。');
  }
  return candidate;
}
// Replace a single owned value in one atomic Git configuration write.
function replace(key, entries) {
  if (entries.length !== 1) throw new Error('拒绝写入非单值驱动。');
  git(['config', '--local', '--replace-all', key, entries[0]]);
}
// Compare real filters against the same Git EOL/encoding pipeline with identity filters.
function probe(files, converter) {
  const directory = fs.mkdtempSync(path.join(path.resolve(root, git(['rev-parse', '--git-path', 'jobs-filter-probe']).stdout.toString().trim()) + '-'));
  fs.chmodSync(directory, 0o700);
  const objects = path.join(directory, 'objects');
  fs.mkdirSync(objects);
  const env = { ...process.env, GIT_OBJECT_DIRECTORY: objects };
  try {
    for (const file of files) {
      const source = fs.readFileSync(path.join(root, file));
      const text = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(source);
      const cleaned = Buffer.from(converter.cleanMarkdown(text));
      const expected = git(['-c', `${driver}.clean=cat`, 'hash-object', '-w', `--path=${file}`, '--stdin'], cleaned, env).stdout.toString().trim();
      const actual = git(['hash-object', `--path=${file}`, '--stdin'], source, env).stdout.toString().trim();
      if (actual !== expected) throw new Error(`Git clean 转换不符：${file}`);
      const checkout = git(['-c', `${driver}.smudge=cat`, 'cat-file', '--filters', `--path=${file}`, expected], undefined, env).stdout;
      const checkoutText = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(checkout);
      const smudged = git(['cat-file', '--filters', `--path=${file}`, expected], undefined, env).stdout;
      if (!smudged.equals(Buffer.from(converter.smudgeMarkdown(checkoutText)))) {
        throw new Error(`Git smudge 转换不符：${file}`);
      }
      if (converter.smudgeMarkdown(text) !== text) throw new Error(`本地目录尚未恢复为 [toc]，请先审查并运行仓内 restore：${file}`);
    }
  } finally {
    fs.rmSync(directory, { recursive: true, force: true });
  }
  console.log(`真实 Git clean / smudge 验证通过：${files.length} 份文档；业务索引与正文未修改。`);
}
// Validate ownership, repair stale runtime paths, and roll back this run on probe failure.
async function main() {
  for (const name of ['GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_INDEX_FILE', 'GIT_OBJECT_DIRECTORY', 'GIT_ALTERNATE_OBJECT_DIRECTORIES']) {
    if (process.env[name] !== undefined) throw new Error(`不接受 ${name} 覆盖，请在目标仓库正常环境运行。`);
  }
  if (values(`${driver}.process`).length) throw new Error('存在同名 process 过滤器，保留配置并停止。');
  const stateFile = path.resolve(root, git(['rev-parse', '--git-path', 'jobs-markdown-toc.json']).stdout.toString().trim());
  for (const file of [path.join(root, script), path.join(root, '.jobs-markdown-toc/manifest.json'), stateFile]) regular(file);
  const beforeState = fs.readFileSync(stateFile);
  const state = JSON.parse(beforeState);
  const before = current();
  if (state.version !== 1 || !same(before, state.installed)) throw new Error('安装记录与本仓配置不符，保留现场。');
  for (const key of keys) {
    if (before[key].length !== 1 || !same(values(key).slice(-1), before[key])) throw new Error(`配置有高优先级覆盖或重复本仓值，保留现场：${key}`);
  }
  if (before[keys[2]][0] !== 'true') throw new Error('required 不是标准 true，保留现场。');
  const oldNode = executable(before[keys[0]][0], 'clean');
  if (executable(before[keys[1]][0], 'smudge') !== oldNode) throw new Error('clean / smudge 的 Node 路径不一致。');
  const manifest = JSON.parse(fs.readFileSync(path.join(root, '.jobs-markdown-toc/manifest.json')));
  const listedFiles = manifest.files;
  if (manifest.version !== 1 || !Array.isArray(listedFiles) || !listedFiles.length || new Set(listedFiles).size !== listedFiles.length) throw new Error('目录清单无效。');
  const files = [];
  let missing = 0;
  let inactive = 0;
  for (const file of listedFiles) {
    if (typeof file !== 'string' || path.isAbsolute(file) || file.includes('\\') || file.split('/').some(part => !part || part === '.' || part === '..') || !/\.md$/i.test(file)) throw new Error('目录清单路径不安全。');
    const absolute = path.join(root, file);
    if (!regular(absolute, true)) {
      missing += 1;
      continue;
    }
    const nearest = git(['-C', path.dirname(absolute), 'rev-parse', '--show-toplevel']).stdout.toString().trim();
    if (fs.realpathSync(nearest) !== fs.realpathSync(root)) throw new Error(`清单越过独立 Git 边界：${file}`);
    const attributes = git(['check-attr', '-z', 'filter', '--', file]).stdout.toString().split('\0');
    const filter = attributes[2];
    if (filter === 'unspecified' || filter === 'unset') {
      inactive += 1;
      continue;
    }
    if (filter !== 'jobs-markdown-toc') throw new Error(`文档登记了其它 filter 属性，保留配置：${file}`);
    files.push(file);
  }
  if (missing) console.warn(`⚠ 目录清单有 ${missing} 个路径在工作区已缺失，跳过这些路径；清单保持原样。`);
  if (inactive) console.warn(`⚠ 目录清单有 ${inactive} 个路径当前未启用 filter 属性，跳过这些路径；属性和清单保持原样。`);
  if (!files.length) throw new Error('目录清单中没有现存且启用本过滤器的文档，无法验证 Git 过滤器。');
  const converter = await import(pathToFileURL(path.join(root, script)));
  const health = spawnSync(oldNode, ['--input-type=module', '--eval', 'process.exit(Number(process.versions.node.split(".")[0]) < 20 ? 1 : 0)'], { cwd: root, timeout: 10000 });
  // Replace version-specific paths even while they still work, using the discovered stable entry.
  const obsolete = /[/\\]Cellar[/\\]node(?:@[^/\\]+)?[/\\]/.test(oldNode) || /\.app[/\\]Contents[/\\]/.test(oldNode);
  if (!health.error && health.status === 0 && !obsolete) { probe(files, converter); return; }
  const after = { ...before, [keys[0]]: [`${quote(node.replaceAll('\\', '/'))} ${quote(script)} clean`], [keys[1]]: [`${quote(node.replaceAll('\\', '/'))} ${quote(script)} smudge`] };
  const backup = fs.mkdtempSync(path.resolve(root, git(['rev-parse', '--git-path', 'jobs-filter-backup']).stdout.toString().trim()) + '-');
  fs.chmodSync(backup, 0o700);
  fs.writeFileSync(path.join(backup, 'before.json'), JSON.stringify({ version: 1, before, after, state: beforeState.toString() }, null, 2) + '\n', { mode: 0o600 });
  console.log(`过滤器精确备份：${backup}`);
  console.log(`Node 入口：${oldNode} → ${node}`);
  if (!same(current(), before) || !fs.readFileSync(stateFile).equals(beforeState)) throw new Error('配置被并发修改，未写入。');
  const changed = [];
  const afterState = Buffer.from(JSON.stringify({ ...state, installed: after }, null, 2) + '\n');
  try {
    for (const key of keys.slice(0, 2)) { changed.push(key); replace(key, after[key]); }
    fs.writeFileSync(stateFile, afterState);
    for (const key of keys) if (!same(values(key).slice(-1), after[key])) throw new Error('修复后有效配置不符。');
    probe(files, converter);
  } catch (error) {
    for (const key of changed) {
      if (same(values(key, true), after[key])) replace(key, before[key]);
      else if (!same(values(key, true), before[key])) console.error(`配置已变化，未覆盖并发修改：${key}；恢复依据：${backup}`);
    }
    if (fs.readFileSync(stateFile).equals(afterState)) fs.writeFileSync(stateFile, beforeState);
    throw error;
  }
  console.log('已修复本仓过滤器及安装记录；未修改全局配置、未禁用过滤器。');
}
try { await main(); } catch (error) { console.error(error.message); process.exitCode = 1; }
'@
    $previousPreference = $ErrorActionPreference
    $previousOutputEncoding = $OutputEncoding
    $previousConsoleEncoding = [Console]::OutputEncoding
    try {
        # Windows PowerShell 5.1 的默认管道编码会损坏内嵌中文和仓库路径。
        $OutputEncoding = New-Object Text.UTF8Encoding($false)
        [Console]::OutputEncoding = $OutputEncoding
        $ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = 0
        $lines = @($source | & $node --input-type=module - $Repository $node 2>&1 | ForEach-Object { $_.ToString() })
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousPreference
        $OutputEncoding = $previousOutputEncoding
        [Console]::OutputEncoding = $previousConsoleEncoding
    }
    if ($lines.Count) { Write-JobsStatus ($lines -join "`n") }
    if ($code -ne 0) { throw ('目录过滤器检查/修复失败，退出码 ' + $code + '；保留索引与工作区，请按日志处理。') }
}

# 检查并备份残留锁；不删除正在使用的 Git 元数据。
function Repair-JobsCommit {
    param([string]$Repository)
    $gitdir=(Invoke-JobsGit $Repository @('rev-parse','--absolute-git-dir') -Quiet).Text.Trim()
    $lock=Join-Path $gitdir 'index.lock'
    [void](Invoke-JobsGit $Repository @('fsck','--no-reflogs','--connectivity-only'))
    if (Test-Path -LiteralPath $lock) {
        if (@(Get-Process -Name git,git-remote-https,SourceTree -ErrorAction SilentlyContinue).Count) { throw '存在 Git/Sourcetree 进程，请关闭后在独立终端重试，不移动锁。' }
        $handle=[IO.File]::Open($lock,'Open','ReadWrite','None');$handle.Dispose()
        Confirm-JobsDanger "确认已排除在途任务，归档锁文件：$lock"
        Move-Item -LiteralPath $lock -Destination ($lock+'.backup.'+(Get-Date -Format 'yyyyMMddHHmmss'))
    }
    Repair-JobsCommitMarkdownFilter $Repository
    [void](Invoke-JobsGit $Repository @('status','--porcelain=v1'))
    [void](Invoke-JobsGit $Repository @('submodule','status','--recursive'))
    [void](Invoke-JobsGit $Repository @('add','--dry-run','--all'))
    Write-JobsStatus '提交入口与目录过滤器已检查；未真实暂存、提交、覆盖 gitlink 或重建索引。路径错位/缺失子仓请按诊断修复。'
}
# 先 fetch/prune，失败仅整理 Git 自身引用，不处理网络与凭据。
function Repair-JobsFetch {
    param([string]$Repository)
    $remotes=@(((Invoke-JobsGit $Repository @('remote') -Quiet).Text -split "`n") | Where-Object { $_ })
    foreach ($remote in $remotes) {
        $url=(Invoke-JobsGit $Repository @('remote','get-url',$remote) -Quiet).Text
        Write-JobsStatus "来源：$remote $(Protect-JobsText $url)；目标：$Repository"
        $result=Invoke-JobsGit $Repository @('fetch','--prune',$remote) -AllowFailure
        if ($result.Code -eq 0) { continue }
        if ($result.Text -notmatch '(cannot lock ref|not a directory|exists; cannot create|unable to resolve reference)') { throw 'Fetch 为网络/认证/其它错误，保留引用现场。' }
        [void](Invoke-JobsGit $Repository @('remote','prune',$remote))
        $result=Invoke-JobsGit $Repository @('fetch','--prune',$remote) -AllowFailure
        if ($result.Code -eq 0) { continue }
        Confirm-JobsDanger '仍有引用路径冲突，将用 git pack-refs 保存有效引用并释放 loose ref 路径。'
        [void](Invoke-JobsGit $Repository @('pack-refs','--all'))
        [void](Invoke-JobsGit $Repository @('fetch','--prune',$remote))
    }
}
# 查找常见 Windows IDE 安装路径，工具缺失时明确停止。
function Find-JobsEditor {
    param([string]$Name)
    $candidates=switch ($Name) {
        'code' { @('code', (Join-Path $env:LOCALAPPDATA 'Programs/Microsoft VS Code/Code.exe')) }
        'trae' { @('trae',(Join-Path $env:LOCALAPPDATA 'Programs/Trae/Trae.exe')) }
        'studio' { @('studio64.exe',(Join-Path $env:ProgramFiles 'Android/Android Studio/bin/studio64.exe')) }
        'typora' { @('typora',(Join-Path $env:ProgramFiles 'Typora/Typora.exe')) }
    }
    foreach ($candidate in $candidates) { $cmd=Get-Command $candidate -ErrorAction SilentlyContinue; if($cmd){ return $cmd.Source } }
    throw "找不到 $Name，请安装对应 Windows 工具或加入 PATH。"
}
# 打开编辑器时可指定 Java17，仅影响新进程及其后代。
function Open-JobsEditor {
    param([string]$Name,[string]$Directory,[switch]$Java17)
    $editor=Find-JobsEditor $Name
    $old=$env:JAVA_HOME
    try {
        if ($Java17) {
            $jdk=Read-JobsEnterChoiceHost '输入已安装 JDK17 的目录，仅供本次新进程使用'
            $jdk=Resolve-JobsDirectory $jdk
            [void](Invoke-JobsTool (Join-Path $jdk 'bin/java.exe') @('-version') $Directory)
            $version=Invoke-JobsTool (Join-Path $jdk 'bin/java.exe') @('-version') $Directory -Quiet
            if ($version.Text -notmatch 'version "17\.') { throw '需要 JDK17。' }
            $env:JAVA_HOME=$jdk
        }
        $quoted='"'+$Directory.Replace('"','\"')+'"'
        $working=$Directory
        if(Test-Path -LiteralPath $Directory -PathType Leaf){$working=Split-Path -Parent $Directory}
        Start-Process -FilePath $editor -ArgumentList $quoted -WorkingDirectory $working | Out-Null
    } finally { $env:JAVA_HOME=$old }
}
# 启动 pnpm 项目；窗口保留构建日志，关闭窗口即可停止开发服务。
function Start-JobsWebProject {
    param([string]$Directory,[switch]$Magic)
    if ($Magic) {
        $match=$false
        if (Test-Path -LiteralPath (Join-Path $Directory '.git')) { $match=(Invoke-JobsGit $Directory @('remote','-v') -Quiet).Text -match 'github\.com[:/]JOYCEQL/magic-resume(?:\.git)?(?:\s|$)' }
        if (-not $match) {
            foreach ($sibling in Get-ChildItem -LiteralPath (Split-Path -Parent $Directory) -Directory) {
                if (($sibling.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $sibling.FullName '.git'))) { continue }
                if ((Invoke-JobsGit $sibling.FullName @('remote','-v') -Quiet).Text -match 'github\.com[:/]JOYCEQL/magic-resume(?:\.git)?(?:\s|$)') { $Directory=$sibling.FullName;$match=$true;break }
            }
        }
        if (-not $match) {
            $destination=Join-Path (Split-Path -Parent $Directory) ('magic-resume-'+[guid]::NewGuid().ToString('N').Substring(0,8))
            Write-JobsStatus "来源：https://github.com/JOYCEQL/magic-resume.git；目标：$destination"
            [void](Invoke-JobsGit $Directory @('clone','--','https://github.com/JOYCEQL/magic-resume.git',$destination))
            $Directory=$destination
        }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Directory 'package.json'))) { throw '目标缺少 package.json。' }
    [void](Invoke-JobsTool 'node' @('--version') $Directory)
    [void](Invoke-JobsTool 'pnpm' @('--version') $Directory)
    if ($Magic) {
        if (@(Get-NetTCPConnection -LocalPort 3000 -State Listen -ErrorAction SilentlyContinue).Count) { throw '3000 端口已占用，保留已有进程并停止。' }
        [void](Invoke-JobsTool 'pnpm' @('install','--frozen-lockfile') $Directory)
        Write-JobsStatus 'Magic Resume：http://localhost:3000；此窗口运行服务，Ctrl+C 停止。'
        Push-Location -LiteralPath $Directory
        try { & pnpm dev --port 3000 --strictPort; if($LASTEXITCODE -ne 0){throw '开发服务失败。'} } finally { Pop-Location }
    } else {
        if (-not (Test-Path -LiteralPath (Join-Path $Directory 'wrangler.toml')) -and -not (Test-Path -LiteralPath (Join-Path $Directory 'wrangler.jsonc'))) { throw '缺少 Wrangler 工程配置。' }
        [void](Invoke-JobsTool 'pnpm' @('install','--frozen-lockfile') $Directory)
        [void](Invoke-JobsTool 'pnpm' @('exec','wrangler','whoami') $Directory)
        Confirm-JobsDanger '将按已有 Wrangler 配置部署到 Cloudflare，可能更新线上 Worker；不改签名、账户或 KV。'
        [void](Invoke-JobsTool 'pnpm' @('exec','wrangler','deploy') $Directory)
    }
}
# 验证本动作需要的工具，发现候选后再执行最小健康检查。
function Find-JobsRemoteTool {
    param([string]$Name,[string]$Directory)
    $candidates=@(Get-Command $Name -CommandType Application -All -ErrorAction SilentlyContinue | ForEach-Object Source)
    if ($Name -eq 'git') {
        foreach ($base in @($env:LOCALAPPDATA,$env:ProgramFiles,${env:ProgramFiles(x86)})) {
            if ($base) {
                $candidates+=@(Join-Path $base 'Programs/Git/cmd/git.exe')
                $candidates+=@(Join-Path $base 'Git/cmd/git.exe')
                $candidates+=@(Join-Path $base 'Atlassian/SourceTree/git_local/bin/git.exe')
            }
        }
    }
    if ($Name -eq 'fzf' -and $env:LOCALAPPDATA) {
        $candidates+=@(Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Links/fzf.exe')
    }
    foreach ($candidate in @($candidates | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        try {
            $health=Invoke-JobsTool $candidate @('--version') $Directory -Quiet
            if ($health.Text -notmatch '\d+\.\d+') { continue }
            if ($Name -eq 'winget') { [void](Invoke-JobsTool $candidate @('--info') $Directory -Quiet) }
            if ($Name -eq 'fzf') {
                $help=(Invoke-JobsTool $candidate @('--help') $Directory -Quiet).Text
                foreach ($flag in @('--multi','--layout','--prompt','--header','--bind')) {
                    if (-not $help.Contains($flag)) { throw "fzf 缺少必要选项：$flag" }
                }
                Test-JobsRemoteFzfOptions $candidate
            }
            return $candidate
        } catch { Write-JobsStatus "工具体检失败：$candidate；$($_.Exception.Message)" }
    }
    return $null
}
# 用无交互过滤验证实际选择参数，屏蔽用户额外绑定后恢复环境。
function Test-JobsRemoteFzfOptions {
    param([string]$Fzf)
    $keys=@('FZF_DEFAULT_OPTS','FZF_DEFAULT_OPTS_FILE','FZF_DEFAULT_COMMAND','FZF_DEFAULT_COMMAND_FILE')
    $saved=@{}
    foreach ($key in $keys) { $saved[$key]=[Environment]::GetEnvironmentVariable($key,'Process');Remove-Item -LiteralPath ('Env:'+$key) -ErrorAction SilentlyContinue }
    try {
        $probe=@(Invoke-JobsRemoteFzf $Fzf @('jobs-fzf-option-probe') -Filter 'jobs-fzf-option-probe')
        if ($probe.Count -ne 1 -or $probe[0].Code -ne 0 -or @($probe[0].Rows).Count -ne 1 -or $probe[0].Rows[0] -cne 'jobs-fzf-option-probe') { throw 'fzf 实际参数验证失败。' }
    } finally {
        foreach ($key in $keys) { if ($null -eq $saved[$key]) { Remove-Item -LiteralPath ('Env:'+$key) -ErrorAction SilentlyContinue } else { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') } }
    }
}
# 仅刷新当前进程，合并安装器新登记的路径。
function Update-JobsRemoteSessionPath {
    $paths=@($env:PATH -split [IO.Path]::PathSeparator)
    foreach ($scope in @('User','Machine')) {
        $paths+=@([Environment]::GetEnvironmentVariable('PATH',$scope) -split [IO.Path]::PathSeparator)
    }
    if ($env:LOCALAPPDATA) { $paths+=@(Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Links') }
    $env:PATH=(@($paths | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique) -join [IO.Path]::PathSeparator)
}
# 确保选择和安装只能在真实交互终端中进行。
function Assert-JobsRemoteTerminal {
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { throw '需要独立交互终端，已停止；请从 CMD/PowerShell 重试。' }
}
# 仅沿缺失分支检查 WinGet，当前用户一次安装或修复后重新体检。
function Ensure-JobsRemoteTool {
    param([string]$Name,[string]$Directory)
    $tool=Find-JobsRemoteTool $Name $Directory
    if($tool){return $tool}
    Assert-JobsRemoteTerminal
    $package=if($Name-ceq'git'){'Git.Git'}elseif($Name-ceq'fzf'){'junegunn.fzf'}else{throw "不支持的依赖：$Name"}
    Write-JobsStatus "依赖来源：WinGet官方winget源；包：$package；当前用户范围。许可沿原生安装器，本包不主动提权。"
    if((Read-JobsEnterChoiceHost '缺少或损坏的必需依赖；按回车安装/修复，任意字符取消')-cne''){throw(New-Object OperationCanceledException('已取消依赖安装。'))}
    $winget=Get-JobsNativeRequiredWinget
    [void](Invoke-JobsNativeWingetRetry $winget @('install','--id',$package,'--exact','--source','winget','--scope','user','--force','--interactive'))
    Update-JobsRemoteSessionPath
    Update-JobsWingetNativePath
    $tool=Find-JobsRemoteTool $Name $Directory
    if(-not$tool){throw "${Name}安装返回后实际工具复检失败，未继续远端业务。"}
    return $tool
}
# 所有 remote 的全部有效 fetch/push 地址按原值去重，不优先 origin。
function Get-JobsRemoteAddresses {
    param([string]$Repository)
    $result=New-Object 'Collections.Generic.List[object]'
    $byUrl=New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    $names=(Invoke-JobsGit $Repository @('remote') -Quiet).Text -split "`n"
    foreach ($remote in $names) {
        if (-not $remote) { continue }
        if ($remote -match '[\x00-\x1f\x7f]') { throw '远程名称包含控制字符，停止。' }
        foreach ($key in @('url','pushurl')) {
            $raw=Invoke-JobsGit $Repository @('config','--null','--get-all',('remote.'+$remote+'.'+$key)) -Quiet -AllowFailure
            if ($raw.Code -notin @(0,1)) { throw '读取远程 URL 配置失败，停止。' }
            foreach ($value in $raw.Text.Split([char]0)) {
                if ($value -match '[\x00-\x1f\x7f]') { throw '远程地址配置包含控制字符，停止。' }
            }
        }
        foreach ($kind in @('fetch','push')) {
            $arguments=@('remote','get-url','--all')
            if ($kind -eq 'push') { $arguments+=@('--push') }
            $arguments+=@($remote)
            $urls=(Invoke-JobsGit $Repository $arguments -Quiet).Text -split "`n"
            foreach ($url in $urls) {
                if (-not $url) { continue }
                if ($url -match '[\x00-\x1f\x7f]') { throw '远程地址包含控制字符，停止。' }
                $label="$remote/$kind"
                if ($byUrl.ContainsKey($url)) {
                    $byUrl[$url].Labels+=@($label)
                } else {
                    $item=[pscustomobject]@{Url=$url;Labels=@($label)}
                    $byUrl.Add($url,$item)
                    $result.Add($item)
                }
            }
        }
    }
    if ($result.Count -eq 0) { throw '当前 Git 仓库没有配置任何远程地址。' }
    return $result.ToArray()
}
# SSH/原生 Git 转网页地址，HTTP(S) 保留端口；不猜非标准 SSH 端口映射。
function ConvertTo-JobsRemoteWebUrl {
    param([string]$Url)
    if ($Url -match '[\x00-\x20\x7f\\]' -or $Url -match '^[a-zA-Z]:') { throw '该远程地址不能安全转换为仓库网页；请配置明确的 HTTP(S) 地址。' }
    $uri=$null
    if ($Url -match '^(?i)(https?|ssh|git)://' -and [Uri]::TryCreate($Url,[UriKind]::Absolute,[ref]$uri)) {
        if (-not $uri.Host -or $uri.AbsolutePath -eq '/') { throw '远程地址缺少主机或仓库路径。' }
        $hostPart=$uri.Host
        if ($uri.HostNameType -eq [UriHostNameType]::IPv6 -and -not $hostPart.StartsWith('[')) { $hostPart='['+$hostPart+']' }
        if ($uri.Scheme -in @('http','https')) {
            $scheme=$uri.Scheme
            $port=if ($uri.IsDefaultPort) { '' } else { ':'+$uri.Port }
        } else {
            if ($uri.Scheme -eq 'ssh' -and $uri.Port -notin @(-1,22)) { throw '非标准 SSH 端口无法确定网页端口；请配置明确的 HTTP(S) 远程地址。' }
            if ($uri.Scheme -eq 'git' -and $uri.Port -notin @(-1,9418)) { throw '非标准 Git 端口无法确定网页端口；请配置明确的 HTTP(S) 远程地址。' }
            $scheme='https';$port=''
        }
        $path=$uri.AbsolutePath -replace '/+$','' -replace '\.git$',''
        return $scheme+'://'+$hostPart+$port+$path
    }
    if ($Url -match '://|^[a-zA-Z][a-zA-Z0-9+.-]*::' -or $Url -match '^(?i)(file|javascript|data|vbscript|mailto|about|shell|ms-[a-z-]+):') {
        throw '该协议不是可打开的仓库网页，请配置明确的 HTTP(S) 远程地址。'
    }
    if ($Url -match '^(?:[^/@:]+@)?(?<host>\[[0-9a-fA-F:]+\]|[^/:@]+):(?<path>[^?#]+)$') {
        $remoteHost=$Matches.host;$remotePath=$Matches.path -replace '^/+','' -replace '/+$','' -replace '\.git$',''
        if (-not $remotePath -or $remoteHost -match '[?#]') { throw '远程地址缺少有效主机或路径。' }
        $web='https://'+$remoteHost+'/'+$remotePath
        if (-not [Uri]::TryCreate($web,[UriKind]::Absolute,[ref]$uri) -or -not $uri.Host) { throw '远程地址不能转换为网页。' }
        # Framework 与现代 .NET 的 IPv6 AbsoluteUri 格式不同；保留已校验的主机字面量。
        return 'https://'+$remoteHost+$uri.AbsolutePath
    }
    throw '只支持 HTTP(S)、SSH/scp 和 git 远程网页；本地路径或其它协议不打开。'
}
# 选择面板只展示脱敏文本，返回值必须与原行精确匹配。
function Select-JobsRemoteAddress {
    param([object[]]$Addresses,[string]$Directory)
    Assert-JobsRemoteTerminal
    $fzf=Ensure-JobsRemoteTool 'fzf' $Directory
    $rows=@()
    for ($i=0;$i -lt $Addresses.Count;$i++) {
        $safe=Protect-JobsRemoteText $Addresses[$i].Url
        $labels=Protect-JobsRemoteText ($Addresses[$i].Labels -join ', ')
        $rows+=('{0} | {1} | {2}' -f ($i+1),$labels,$safe)
    }
    $keys=@('FZF_DEFAULT_OPTS','FZF_DEFAULT_OPTS_FILE','FZF_DEFAULT_COMMAND','FZF_DEFAULT_COMMAND_FILE')
    $saved=@{}
    foreach ($key in $keys) { $saved[$key]=[Environment]::GetEnvironmentVariable($key,'Process');Remove-Item -LiteralPath ('Env:'+$key) -ErrorAction SilentlyContinue }
    $oldEncoding=$OutputEncoding;$oldConsoleEncoding=[Console]::OutputEncoding
    try {
        $OutputEncoding=New-Object Text.UTF8Encoding($false);[Console]::OutputEncoding=$OutputEncoding
        $result=Invoke-JobsRemoteFzf $fzf $rows
        $selection=@($result.Rows)
        $code=$result.Code
    } finally {
        $OutputEncoding=$oldEncoding;[Console]::OutputEncoding=$oldConsoleEncoding
        foreach ($key in $keys) { if ($null -eq $saved[$key]) { Remove-Item -LiteralPath ('Env:'+$key) -ErrorAction SilentlyContinue } else { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') } }
    }
    if ($code -in @(1,130)) { Write-JobsStatus '已取消或没有匹配地址，未复制、未打开。';return $null }
    if ($code -ne 0) { throw "fzf 选择失败，退出码 $code；未复制、未打开。" }
    if ($selection.Count -ne 1) { throw 'fzf 没有返回唯一地址，停止。' }
    $index=[Array]::IndexOf([string[]]$rows,[string]$selection[0])
    if ($index -lt 0) { throw 'fzf 返回未知选项，停止。' }
    return $Addresses[$index]
}
# 保留 fzf 原始退出码，避免将取消与执行失败混在一起。
function Invoke-JobsRemoteFzf {
    param([string]$Fzf,[string[]]$Rows,[string]$Filter)
    $arguments=@('--no-multi','--layout=reverse','--height=60%','--border','--prompt','远程仓库 > ',
        '--bind','up:up,down:down,tab:down,shift-tab:up,left:abort',
        '--header','↑/↓ 或 Tab 选择；回车确认；← / Esc / Ctrl+C 取消')
    if ($PSBoundParameters.ContainsKey('Filter')) { $arguments+=@('--filter',$Filter) }
    $output=@($Rows | & $Fzf @arguments)
    [pscustomobject]@{Code=$LASTEXITCODE;Rows=$output}
}
# 用编码数据转交独立 PowerShell，路径不拼入可执行语句。
function Start-JobsRemoteTerminal {
    param([string]$EntryScript,[string]$Target)
    if (-not $EntryScript -or -not (Test-Path -LiteralPath $EntryScript -PathType Leaf)) { throw '没有有效动作入口，无法打开选择终端。' }
    $payload=@{Script=$EntryScript;Target=$Target}|ConvertTo-Json -Compress
    $data=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    $code='$p=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("'+$data+'"))|ConvertFrom-Json; & $p.Script -Target $p.Target -Terminal'
    $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
    $hostPath=Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $hostPath -PathType Leaf)) { $hostPath=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe' }
    Start-Process -FilePath $hostPath -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand',$encoded) -ErrorAction Stop | Out-Null
    Write-JobsStatus '已打开独立终端；请在新窗口确认并选择。'
}
# 两个动作共用候选与分流，单地址直接执行，多地址只在独立终端选择。
function Invoke-JobsRemoteAddressCore {
    param([string]$Target,[switch]$Open,[switch]$SourceTree,[string]$EntryScript)
    $directory=Resolve-JobsDirectory $Target
    $git=Find-JobsRemoteTool 'git' $directory
    if (-not $git -and $SourceTree) { Start-JobsRemoteTerminal $EntryScript $directory;return }
    if (-not $git) { $git=Ensure-JobsRemoteTool 'git' $directory }
    $env:PATH=(Split-Path -Parent $git)+[IO.Path]::PathSeparator+$env:PATH
    $repository=Resolve-JobsRepository $directory
    $addresses=@(Get-JobsRemoteAddresses $repository)
    if ($addresses.Count -gt 1 -and $SourceTree) { Start-JobsRemoteTerminal $EntryScript $repository;return }
    $selected=if ($addresses.Count -eq 1) { $addresses[0] } else { Select-JobsRemoteAddress $addresses $repository }
    if ($null -eq $selected) { return }
    Write-JobsStatus ('远程：'+(Protect-JobsRemoteText ($selected.Labels -join ', '))+'；地址：'+(Protect-JobsRemoteText $selected.Url))
    if ($Open) {
        $web=ConvertTo-JobsRemoteWebUrl $selected.Url
        Start-Process -FilePath $web -ErrorAction Stop | Out-Null
        Write-JobsStatus ('已打开仓库网页：'+$web)
    } else {
        Set-Clipboard -Value $selected.Url -ErrorAction Stop
        Write-JobsStatus '已复制原始远程地址到剪贴板。'
    }
}
# 远程动作专用脱敏，覆盖所有协议查询串、片段、userinfo 与控制字符。
function Protect-JobsRemoteText {
    param([string]$Text)
    $Text -replace '[\x00-\x1f\x7f]',' ' -replace '(?i)([a-z][a-z0-9+.-]*://)[^/\s]*@','$1***@' -replace '^[^/\s@:]+@','***@' -replace '[?#].*$','?[已省略]'
}
# 隔离 Sourcetree/调用终端继承的仓库寻址变量，结束后原样恢复。
function Invoke-JobsRemoteAddress {
    param([string]$Target,[switch]$Open,[switch]$SourceTree,[string]$EntryScript)
    $keys=@('GIT_DIR','GIT_WORK_TREE','GIT_COMMON_DIR','GIT_INDEX_FILE','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES','GIT_PREFIX','GIT_NAMESPACE','GIT_CEILING_DIRECTORIES','GIT_DISCOVERY_ACROSS_FILESYSTEM','GIT_SUPER_PREFIX')
    $saved=@{};$previousPath=$env:PATH
    foreach ($key in $keys) { $saved[$key]=[Environment]::GetEnvironmentVariable($key,'Process');Remove-Item -LiteralPath ('Env:'+$key) -ErrorAction SilentlyContinue }
    try { Invoke-JobsRemoteAddressCore $Target -Open:$Open -SourceTree:$SourceTree -EntryScript $EntryScript }
    finally {
        $env:PATH=$previousPath
        foreach ($key in $keys) { if ($null -eq $saved[$key]) { Remove-Item -LiteralPath ('Env:'+$key) -ErrorAction SilentlyContinue } else { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') } }
    }
}
# 根据稳定标识执行业务，传入路径不作为代码求值。
function Invoke-JobsSourceTreeAction {
    param([string]$Action,[string]$Target,[string]$Option,[string]$Value,[switch]$SourceTree,[string]$EntryScript,[switch]$Diagnose)
    # 创建器负责自述与确认，不在仓库中执行任何操作。
    if ($Action -in @('create-android-simulator', 'create-harmony-simulator')) {
        $platform = if ($Action -eq 'create-android-simulator') { 'Android' } else { 'Harmony' }
        $entry = 'Create' + $platform + 'Simulator.ps1'
        $creator = Join-Path $PSScriptRoot ('Features/Jobs' + $platform + 'SimulatorCreator/Scripts/' + $entry + '/' + $entry)
        if (-not (Test-Path -LiteralPath $creator -PathType Leaf)) { throw ('缺少模拟器创建器：' + $creator) }
        $arguments = @()
        if ($platform -eq 'Android') { $arguments += '-Create' }
        & (Join-Path $PSHOME 'powershell.exe') -NoProfile -ExecutionPolicy Bypass -File $creator @arguments
        if ($LASTEXITCODE -ne 0) { throw ('创建器已停止，退出码 ' + $LASTEXITCODE) }
        return
    }
    $script:LogFile=Join-Path ([IO.Path]::GetTempPath()) ('JobsSourceTree-'+$Action+'-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N')+'.log')
    Write-JobsStatus "动作：$Action；目标：$Target；日志：$script:LogFile"
    $dir=Resolve-JobsDirectory $Target
    switch ($Action) {
        'doctor' { Invoke-JobsFeatureModule 'JobsFlutterDoctor' $dir }
        'codegen' { Invoke-JobsFeatureModule 'JobsFlutterCodegen' $dir }
        'dependencies' { Invoke-JobsFeatureModule 'JobsFlutterDependencyExtractor' $dir }
        'android' { Invoke-JobsFeatureModule 'JobsFlutterPackager' $dir 'android' }
        'ohos' { Invoke-JobsFeatureModule 'JobsFlutterPackager' $dir 'ohos' }
        'pubget' { Invoke-JobsFlutterPubGet $dir }
        'project-setup' { Open-JobsFlutterSetup $dir -SourceTree:$SourceTree }
        'run' {
            $runnerPath = Join-Path $PSScriptRoot 'Features/JobsFlutterRunner/Scripts/Action.psm1'
            $runner = Import-Module $runnerPath -Force -PassThru -DisableNameChecking
            $selection = & $runner {
                param($Project)
                Assert-JobsFlutterProject $Project
                $flutter = Get-JobsRunnerFlutter $Project
                Initialize-JobsRunnerDiscoverySdk $flutter $Project
                $device = Select-JobsRunnerDevice $flutter $Project
                if ($null -eq $device) { return $null }
                return [pscustomobject]@{ Flutter = $flutter; Device = $device; AndroidSdk = $script:RunnerSelectedSdk; Platform = $script:RunnerSelectedPlatform }
            } $dir
            if ($null -eq $selection) { Write-JobsStatus '已取消运行。'; return }
            $oldAndroidHome = $env:ANDROID_HOME
            $oldAndroidRoot = $env:ANDROID_SDK_ROOT
            Push-Location -LiteralPath $dir
            try {
                if ($selection.AndroidSdk) { $env:ANDROID_HOME = $selection.AndroidSdk; $env:ANDROID_SDK_ROOT = $selection.AndroidSdk }
                Import-JobsSdkDownloadRoute
                Initialize-JobsSdkCommandPrerequisites $selection.Flutter @('run','-d',$selection.Device) $dir $selection.Platform
                & $selection.Flutter run -d $selection.Device
                if ($LASTEXITCODE -ne 0) { throw 'Flutter run 失败。' }
            } finally { Pop-Location; $env:ANDROID_HOME = $oldAndroidHome; $env:ANDROID_SDK_ROOT = $oldAndroidRoot }
        }
        'imports' { Repair-JobsFlutterImports $dir }
        'rollback' { Reset-JobsCommit (Resolve-JobsRepository $dir) $Option $Value }
        'pull' { Receive-JobsRepository (Resolve-JobsRepository $dir) }
        'push' { Push-JobsRepositoryTree (Resolve-JobsRepository $dir) }
        'commit-repair' { Repair-JobsCommit (Resolve-JobsRepository $dir) }
        'fetch-repair' { Repair-JobsFetch (Resolve-JobsRepository $dir) }
        'push-repair' {
            $repair = Import-Module (Join-Path $PSScriptRoot 'Features/JobsGitPushRepair/Scripts/Action.psm1') -Force -DisableNameChecking -PassThru
            & $repair { param($r,$remote,$branch,$diagnose,$log) Repair-JobsPush -Repository $r -Remote $remote -Branch $branch -Diagnose:$diagnose -LogFile $log | Out-Null } $dir $Option $Value $Diagnose $script:LogFile
        }
        'remote' { Invoke-JobsRemoteAddress $dir -SourceTree:$SourceTree -EntryScript $EntryScript }
        'remote-open' { Invoke-JobsRemoteAddress $dir -Open -SourceTree:$SourceTree -EntryScript $EntryScript }
        'path' { Write-JobsStatus $dir; Set-Clipboard -Value $dir }
        'terminal' { Start-Process powershell.exe -WorkingDirectory $dir }
        'code' { Open-JobsEditor 'code' $dir }
        'code17' { Open-JobsEditor 'code' $dir -Java17 }
        'trae' { Open-JobsEditor 'trae' $dir }
        'trae17' { Open-JobsEditor 'trae' $dir -Java17 }
        'studio' { Open-JobsEditor 'studio' $dir }
        'studio17' { Open-JobsEditor 'studio' $dir -Java17 }
        'typora' { $file=Join-Path $dir 'README.md';if(-not(Test-Path -LiteralPath $file)){throw '目标没有 README.md。'};Open-JobsEditor 'typora' $file }
        'unblock' {
            $files=@(Get-JobsSourceFiles $dir | Where-Object Extension -in @('.ps1','.cmd','.bat'))
            Write-JobsStatus ($files.FullName -join "`n")
            Confirm-JobsDanger '仅对上列可信脚本去除 Zone.Identifier 下载标记；不更改系统执行策略。'
            foreach($file in $files){Unblock-File -LiteralPath $file.FullName}
        }
        'magic' {Start-JobsWebProject $dir -Magic}
        'edgetunnel' {Start-JobsWebProject $dir}
        'download' {
            $destination=Join-Path $env:USERPROFILE ('JobsCommand@SourceTree.download-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
            Write-JobsStatus "来源：https://github.com/JobsKits/SourceTree.sh.git；目标：$destination"
            [void](Invoke-JobsGit $dir @('clone','--','https://github.com/JobsKits/SourceTree.sh.git',$destination))
        }
        default { throw "未知动作：$Action" }
    }
    Write-JobsStatus '动作完成。'
}
Export-ModuleMember -Function Invoke-JobsSourceTreeAction
