# Action.psm1 | JobsAndroidSimulatorCreator
# Created by Jobs on 2026年10月22日，星期四.

# Jobs enter-choice emphasis is display-only; input and business decisions stay with callers.

# 源包装与已发布 flat 布局共用路径，兼容旧收据且不跟随包装目录链接。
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
Import-Module (Join-Path $PSScriptRoot 'Common.psm1') -DisableNameChecking
. (Resolve-JobsScriptLayoutPath (Join-Path $PSScriptRoot 'SdkDownloadOutput.ps1'))

# 仅清理本次启动的 fzf；探针有单次上限，交互沿原终端运行，不改父进程环境。
function Invoke-JobsAndroidFzfProcess {
    param([string]$Executable, [string[]]$NativeArguments, [string[]]$InputLines = @(), [switch]$Probe)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Executable
    $start.Arguments = (@($NativeArguments | ForEach-Object { Quote-JobsArgument -Value $_ }) -join ' ')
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
                return [pscustomobject]@{ Code = 124; Lines = @(); Error = 'fzf 健康探针超时（10 秒）。' }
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
# 检验真实路径、版本及实际单选/复选面板选项；不打开界面或获取依赖。
function Test-JobsAndroidFzfPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.File]::Exists($Path)) { return $false }
    try {
        $version = Invoke-JobsAndroidFzfProcess $Path @('--version') -Probe
        if ($version.Code -ne 0) { return $false }
        $marker = '__JOBS_FZF_HEALTH__'
        $probe = Invoke-JobsAndroidFzfProcess $Path @('--filter', $marker, '--no-multi', '--sync', '--layout=reverse', '--height=60%', '--border', '--delimiter', "`t", '--with-nth=2..', '--print-query', '--expect=left,shift-left,alt-left,ctrl-left,alt-shift-left,ctrl-shift-left,ctrl-alt-left,ctrl-alt-shift-left', '--bind=up:up,down:down,tab:down,shift-tab:up,load:pos(2)') @("P`t$marker") -Probe
        return ($probe.Code -eq 0 -and $probe.Lines.Count -gt 0 -and $probe.Lines[-1] -ceq "P`t$marker")
    } catch [Management.Automation.PipelineStoppedException] { throw } catch { return $false }
}
# 发现当前和常见用户级安装位置，不因别名或损坏路径误判已经就绪。
function Find-JobsAndroidFzf {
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
    foreach ($candidate in @($candidates | Select-Object -Unique)) { if (Test-JobsAndroidFzfPath $candidate) { return $candidate } }
    return $null
}
# 返回用空值传递，取消和选择器错误停止整次操作。
function Read-JobsAndroidChoice {
    param([string]$Prompt, [object[]]$Items, [switch]$Back)
    if ($Items.Count -eq 0) { throw ('没有可选项。' + $Prompt) }
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected -or [Console]::IsErrorRedirected) {
        throw '请选择交互终端启动模拟器。'
    }
    $fzf = Find-JobsAndroidFzf
    if (-not $fzf) { throw 'fzf 未通过菜单选项检查。请使用 winget install --id junegunn.fzf 后再试。' }
    $rows = New-Object 'Collections.Generic.List[string]'
    $bindings = 'up:up,down:down,tab:down,shift-tab:up'
    $header = '↑/↓ 或 Tab 选择，回车确认，Esc / Ctrl+C 取消'
    if ($Back) {
        $rows.Add("B`t← 返回上一层")
        $bindings += ',load:pos(2)'
        $header += '，← 返回上一层'
    }
    for ($index = 0; $index -lt $Items.Count; $index++) {
        $rows.Add("D$index`t" + ([string]$Items[$index] -replace '[\x00-\x1f]', ' '))
    }
    $arguments = @('--no-multi', '--sync', '--layout=reverse', '--height=60%', '--border', '--delimiter', "`t", '--with-nth=2..',
        '--print-query', '--expect=left,shift-left,alt-left,ctrl-left,alt-shift-left,ctrl-shift-left,ctrl-alt-left,ctrl-alt-shift-left',
        ('--bind=' + $bindings), ('--prompt=' + $Prompt + ' > '), ('--header=' + $header))
    $result = Invoke-JobsAndroidFzfProcess $fzf $arguments @($rows)
    $lines = @($result.Lines)
    $key = if ($lines.Count -ge 2) { $lines[1] } else { '' }
    $record = if ($lines.Count -eq 3) { $lines[2] } else { '' }
    if ($Back -and ($key -cmatch '^(?:(?:ctrl|alt|shift)-)*left$' -or $record -ceq "B`t← 返回上一层")) {
        Clear-JobsAndroidPendingKeys
        return $null
    }
    if ($result.Code -in @(1,130) -or $key) { throw [OperationCanceledException]::new('已取消。') }
    if ($result.Code -ne 0 -or -not $rows.Contains($record) -or $record -cnotmatch '^D([0-9]+)\t') {
        throw 'fzf 未返回本轮有效选项，已停止。'
    }
    return $Items[[int]$Matches[1]]
}
function Read-JobsAndroidInput {
    param([string]$Prompt)
    # Console.ReadLine 能区分 EOF 与真正回车，重定向 / 无交互时不执行默认动作。
    Write-JobsEnterChoiceText ($Prompt + '：') -NoNewline -Question
    $answer = [Console]::ReadLine()
    if ($null -eq $answer) { throw '输入已结束，停止操作。' }
    return $answer
}
function Show-JobsAndroidIntro {
    param([string]$Sdk, [switch]$SkipPrompt)
    $introStyle = @{}
    if (Test-JobsEnterChoiceColor) { $introStyle.ForegroundColor = 'Green' }
    Write-Host @introStyle ('Jobs Android 模拟器 · 来源：' + $PSScriptRoot)
    Write-Host @introStyle ('自动检查并补齐 Java 21、Android SDK、命令行工具、Emulator 与 ADB。下载失败会重试，Ctrl+C 停止。' + [Environment]::NewLine +
        'SDK 目标：' + $Sdk + [Environment]::NewLine + '缺失 Java 安装到当前用户目录：' + (Get-JobsAndroidJavaRoot) + [Environment]::NewLine +
        '依次选机型、系统和模拟器名，空回车用默认名。核对清单再创建，SDK 许可由本人确认。保留已有 AVD。')
    if (-not $SkipPrompt) {
        do {
            $introAnswer = Read-JobsAndroidInput '按回车继续，Ctrl+C 取消'
            if ($null -eq $introAnswer) { throw [OperationCanceledException]::new('输入已结束，未执行。') }
        } until ($introAnswer.Length -eq 0)
    }
}
function Get-JobsAndroidArchitecture {
    $architecture = $env:PROCESSOR_ARCHITEW6432
    if ([string]::IsNullOrWhiteSpace($architecture)) { $architecture = $env:PROCESSOR_ARCHITECTURE }
    if ($architecture -ine 'AMD64') {
        throw '当前 Android Emulator 官方不支持 Windows ARM / 32 位宿主。请使用 x64 Windows 10 / 11：https://developer.android.com/studio/install#windows'
    }
    return 'x86_64'
}
function Get-JobsAndroidSdk {
    $candidates = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT)
    $local = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($local)) { $local = [Environment]::GetFolderPath('LocalApplicationData') }
    if (-not [string]::IsNullOrWhiteSpace($local)) { $candidates += Join-Path $local 'Android/Sdk' }
    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate)) {
            # 显式配置优先；不能悄悄把损坏的指定 SDK 切到另一份。
            if (-not [IO.Path]::IsPathRooted($candidate) -or ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT -and $candidate -notmatch '^[a-zA-Z]:[\\/]')) { throw ('SDK 必须使用本机绝对路径：' + $candidate) }
            $path = [IO.Path]::GetFullPath($candidate)
            if (Test-Path -LiteralPath $path) {
                $item = Get-Item -LiteralPath $path -Force
                if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw ('SDK 目标不是普通目录：' + $path) }
            }
            return $path
        }
    }
    throw '无法定位 SDK，请设置 ANDROID_HOME 或当前用户 LOCALAPPDATA。'
}
function Get-JobsAndroidJavaRoot {
    $local = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($local)) { $local = [Environment]::GetFolderPath('LocalApplicationData') }
    if ([string]::IsNullOrWhiteSpace($local)) { throw '无法定位当前用户 Java 安装目录。' }
    return Join-Path $local 'Jobs/AndroidToolchain/java'
}
function Test-JobsAndroidJava {
    param([string]$Path)
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
        $result = Invoke-JobsProcess -FilePath $Path -Arguments @('-version') -TimeoutSeconds 15
        $version = $result.StdErr + [Environment]::NewLine + $result.StdOut
        return $result.ExitCode -eq 0 -and $version -match '(?:openjdk|java) version "(\d+)' -and [int]$Matches[1] -ge 21
    } catch { return $false }
}
function Expand-JobsAndroidArchive {
    param([string]$Archive, [string]$Destination)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archiveFile = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        foreach ($entry in $archiveFile.Entries) {
            if ($entry.FullName -match '(^[/\\]|(^|[/\\])\.\.([/\\]|$)|:)') { throw '压缩包含越界路径，停止。' }
        }
    } finally { $archiveFile.Dispose() }
    [IO.Compression.ZipFile]::ExtractToDirectory($Archive, $Destination)
}
# 下载归档并核对官方摘要；损坏传输只丢弃本次私有文件后自动重取。
function Receive-JobsAndroidVerifiedArchive {
    param([string]$Uri, [string]$Destination, [string]$Algorithm, [string]$Checksum)
    [void](Invoke-JobsSdkAcquire -Label ('Android 工具链归档：' + $Uri) -Operation {
        $sha256 = if ($Algorithm -eq 'SHA256') { $Checksum } else { '' }
        Receive-JobsSdkWebFile -Uri $Uri -Destination $Destination -TimeoutSeconds 600 -ExpectedSha256 $sha256
        if ((Get-FileHash -LiteralPath $Destination -Algorithm $Algorithm).Hash -ine $Checksum) {
            Remove-Item -LiteralPath $Destination -Force
            $resume = $Destination + '.resume.json'
            if (Test-Path -LiteralPath $resume) { Remove-Item -LiteralPath $resume -Force }
            throw '归档摘要校验失败，将重新下载；未安装。'
        }
    })
}
function Install-JobsAndroidJava {
    $parent = Get-JobsAndroidJavaRoot
    [void][IO.Directory]::CreateDirectory($parent)
    $stage = Join-Path $parent ('.jobs-stage-' + [guid]::NewGuid().ToString('N'))
    $previousProtocol = [Net.ServicePointManager]::SecurityProtocol
    $stageInstalled = $false
    try {
        [void][IO.Directory]::CreateDirectory($stage)
        [Net.ServicePointManager]::SecurityProtocol = $previousProtocol -bor [Net.SecurityProtocolType]::Tls12
        $metadata = Join-Path $stage 'temurin.json'
        $metadataUrl = 'https://api.adoptium.net/v3/assets/latest/21/hotspot?architecture=x64&image_type=jdk&os=windows&vendor=eclipse'
        Write-Host ('自动补齐 Java 21；元数据来源：' + $metadataUrl + [Environment]::NewLine + '安装目标：' + $parent)
        Receive-JobsSdkWebFile -Uri $metadataUrl -Destination $metadata -TimeoutSeconds 60
        $parsed = Get-Content -LiteralPath $metadata -Raw -Encoding UTF8 | ConvertFrom-Json
        $assets = @($parsed)
        $asset = @($assets | Where-Object { $_.version.major -eq 21 -and $_.binary.os -ceq 'windows' -and $_.binary.architecture -ceq 'x64' -and $_.binary.image_type -ceq 'jdk' -and $_.vendor -ceq 'eclipse' })
        if ($asset.Count -ne 1) { throw '官方 API 未返回唯一 Windows x64 Temurin 21 JDK。' }
        $package = $asset[0].binary.package
        $link = [string]$package.link
        if ($link -cnotmatch '^https://github\.com/adoptium/temurin21-binaries/releases/download/[^/]+/OpenJDK21U-jdk_x64_windows_hotspot_[^/]+\.zip$' -or
            [string]$package.checksum -cnotmatch '^[a-fA-F0-9]{64}$') { throw 'Java 官方下载地址或 SHA-256 不符合预期，停止。' }
        $zip = Join-Path $stage 'temurin.zip'
        Write-Host ('Java 归档来源：' + $link)
        Receive-JobsAndroidVerifiedArchive -Uri $link -Destination $zip -Algorithm SHA256 -Checksum ([string]$package.checksum)
        $expanded = Join-Path $stage 'expanded'
        Expand-JobsAndroidArchive -Archive $zip -Destination $expanded
        $roots = @(Get-ChildItem -LiteralPath $expanded -Directory)
        if ($roots.Count -ne 1 -or -not (Test-JobsAndroidJava (Join-Path $roots[0].FullName 'bin/java.exe'))) { throw '下载的 Java 目录结构或版本体检失败。' }
        $destination = Join-Path $parent ('temurin-21-' + [guid]::NewGuid().ToString('N'))
        [IO.Directory]::Move($roots[0].FullName, $destination)
        $java = Join-Path $destination 'bin/java.exe'
        if (-not (Test-JobsAndroidJava $java)) { throw ('Java 安装后复检失败，停止：' + $destination) }
        $stageInstalled = $true
        return $java
    } finally {
        [Net.ServicePointManager]::SecurityProtocol = $previousProtocol
        if ($stageInstalled -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
        elseif (Test-Path -LiteralPath $stage) { Write-Host ('未提交的下载暂存保留：' + $stage) }
    }
}
function Get-JobsAndroidJava {
    param([switch]$ReadOnly)
    $candidates = @()
    if ($env:JAVA_HOME) { $candidates += Join-Path $env:JAVA_HOME 'bin/java.exe' }
    foreach ($base in @($env:ProgramFiles, $env:LOCALAPPDATA)) {
        if ($base) { $candidates += Join-Path $base 'Android/Android Studio/jbr/bin/java.exe' }
    }
    $pathJava = Find-JobsExecutable 'java.exe'
    if ($pathJava) { $candidates += $pathJava }
    $parent = Get-JobsAndroidJavaRoot
    if (Test-Path -LiteralPath $parent -PathType Container) {
        foreach ($directory in @(Get-ChildItem -LiteralPath $parent -Directory | Where-Object { $_.Name -like 'temurin-21-*' } | Sort-Object LastWriteTime -Descending)) {
            $candidates += Join-Path $directory.FullName 'bin/java.exe'
        }
    }
    foreach ($candidate in $candidates) { if (Test-JobsAndroidJava $candidate) { return $candidate } }
    if ($ReadOnly) { throw '没有健康 Java 21+；只读体检不会下载或修复。' }
    # 用户目录 ZIP 安装，不运行 MSI、不写全局 JAVA_HOME / PATH；获取失败自动重试；安装后的确定性本地体检错误停止下游。
    return Install-JobsAndroidJava
}
function Get-JobsAndroidTools {
    param([string]$Sdk, [switch]$All)
    $directory = Join-Path $Sdk 'cmdline-tools'
    $roots = @()
    if (Test-Path -LiteralPath $directory -PathType Container) {
        $roots = @(Get-ChildItem -LiteralPath $directory -Directory | Sort-Object @{ Expression = { $_.Name -eq 'latest' }; Descending = $true }, LastWriteTime -Descending)
    }
    foreach ($root in $roots) {
        if ((Test-Path -LiteralPath (Join-Path $root.FullName 'lib/sdkmanager-classpath.jar') -PathType Leaf) -and
            (Test-Path -LiteralPath (Join-Path $root.FullName 'lib/avdmanager-classpath.jar') -PathType Leaf)) {
            if ($All) { Write-Output $root.FullName } else { return $root.FullName }
        }
    }
    return $null
}
# 许可只接受官方成功终态；句点可省略，退出码0本身不能证明本人已接受。
function Test-JobsAndroidLicensesAccepted {
    param([AllowEmptyString()][string]$Text,[int]$ExitCode)
    if($ExitCode-ne0){return $false}
    $plain=$Text-replace'\x1b\[[0-?]*[ -/]*[@-~]',''
    $lines=@($plain-split'[\r\n]+'|ForEach-Object{$_.Trim()}|Where-Object{$_})
    return ($lines.Count-gt0-and$lines[-1]-cmatch'^All SDK package licenses accepted\.?$')
}
function Invoke-JobsAndroidTool {
    param([string]$Java, [string]$Tools, [ValidateSet('sdkmanager', 'avdmanager')][string]$Tool, [string[]]$Arguments, [string]$InputText, [switch]$Interactive, [int]$TimeoutSeconds = 90)
    $mainClass = 'com.android.sdklib.tool.sdkmanager.SdkManagerCli'
    if ($Tool -eq 'avdmanager') { $mainClass = 'com.android.sdklib.tool.AvdManagerCli' }
    # 直接 Java argv 避开 .bat / CMD 对 SDK 路径内 &、%、单引号的二次解释。
    $argumentsList = @(('-Dcom.android.sdklib.toolsdir=' + $Tools), '-classpath', (Join-Path $Tools ('lib/' + $Tool + '-classpath.jar')), $mainClass) + $Arguments
    $acquisition = $Tool -eq 'sdkmanager' -and ($Arguments -contains '--install' -or $Arguments -contains '--list')
    if ($Interactive -and -not $acquisition) {
        if($Tool -ceq 'sdkmanager' -and $Arguments -contains '--licenses'){
            $licenseOutput=@()
            & $Java @argumentsList | Tee-Object -Variable licenseOutput | Out-Host
            $licenseExit=$LASTEXITCODE
            if(-not(Test-JobsAndroidLicensesAccepted ($licenseOutput -join [Environment]::NewLine) $licenseExit)){throw ('Android SDK 许可证未确认：未收到官方全部许可接受终态（退出码 '+$licenseExit+'）；保留本人选择，不自动回答。')}
        }else{
            & $Java @argumentsList | Out-Host
            if ($LASTEXITCODE -ne 0) { throw ($Tool + ' 执行失败，退出码 ' + $LASTEXITCODE) }
        }
        return
    }
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Java
    $start.Arguments = (@($argumentsList | ForEach-Object { Quote-JobsArgument $_ }) -join ' ')
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    if ($acquisition) {
        $start.RedirectStandardInput = $false
        $result = Invoke-JobsSdkAcquire -Label ('Android SDK：' + ($Arguments -join ' ')) -Operation {
            $outcome = Invoke-JobsSdkLiveProcess -Start $start -TimeoutSeconds ([Math]::Max(300, $TimeoutSeconds)) -Sanitize -Acquisition
            if ($outcome.ExitCode -eq 0 -and $Arguments -contains '--install') {
                $sdkOption = @($Arguments | Where-Object { $_ -like '--sdk_root=*' })
                if ($sdkOption.Count -ne 1) { throw 'invalid argument：SDK 安装缺少唯一 --sdk_root。' }
                $sdkRoot = $sdkOption[0].Substring('--sdk_root='.Length)
                $installIndex = [Array]::IndexOf($Arguments, '--install')
                foreach ($identifier in @($Arguments | Select-Object -Skip ($installIndex + 1))) {
                    if ($identifier.StartsWith('--')) { continue }
                    $componentRoot = Join-Path $sdkRoot ($identifier.Replace(';', [IO.Path]::DirectorySeparatorChar))
                    $required = @('package.xml')
                    if ($identifier -eq 'emulator') { $required += 'emulator.exe' }
                    elseif ($identifier -eq 'platform-tools') { $required += 'adb.exe' }
                    elseif ($identifier.StartsWith('platforms;')) { $required += 'android.jar' }
                    elseif ($identifier.StartsWith('build-tools;')) { $required += 'aapt2.exe' }
                    elseif ($identifier.StartsWith('ndk;')) { $required += 'ndk-build.cmd' }
                    elseif ($identifier.StartsWith('cmake;')) { $required += 'bin/cmake.exe' }
                    elseif ($identifier.StartsWith('system-images;')) { $required += 'system.img' }
                    foreach ($relative in $required) {
                        if (-not (Test-Path -LiteralPath (Join-Path $componentRoot $relative) -PathType Leaf)) {
                            throw ('SDK 获取后组件仍不完整，自动继续获取：' + $identifier + '/' + $relative)
                        }
                    }
                }
            }
            return $outcome
        }
        if (-not $Interactive) { return $result.StdOut }
        return
    }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if ($InputText) { $process.StandardInput.Write($InputText) }
        $process.StandardInput.Close()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) { $process.Kill(); throw ($Tool + ' 超时，已停止本次 Java 进程。') }
        $output = $stdout.GetAwaiter().GetResult()
        $errorText = $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0) { throw ($Tool + ' 执行失败：' + $errorText + $output) }
        if ($errorText) { Write-Host $errorText -ForegroundColor DarkYellow }
        return $output
    } finally { $process.Dispose() }
}
function Install-JobsAndroidCommandTools {
    param([string]$Sdk, [string]$Reason = '缺少 SDK Command-Line Tools。')
    Write-Host ($Reason + '自动补齐 Command-Line Tools。来源：https://dl.google.com/android/repository/；目标：' + $Sdk + '。SDK 条款：https://developer.android.com/studio/terms 。不覆盖已有目录。')
    $previousProtocol = [Net.ServicePointManager]::SecurityProtocol
    # 下载、解压与最终重命名都放在 SDK 卷内，兼容系统临时目录与 SDK 分属 C: / D:。
    $parent = Join-Path $Sdk 'cmdline-tools'
    [void][IO.Directory]::CreateDirectory($parent)
    $temporary = Join-Path $parent ('.jobs-stage-' + [guid]::NewGuid().ToString('N'))
    $toolsInstalled = $false
    try {
        [Net.ServicePointManager]::SecurityProtocol = $previousProtocol -bor [Net.SecurityProtocolType]::Tls12
        [void][IO.Directory]::CreateDirectory($temporary)
        $xmlPath = Join-Path $temporary 'repository.xml'
        Receive-JobsSdkWebFile -Uri 'https://dl.google.com/android/repository/repository2-3.xml' -Destination $xmlPath -TimeoutSeconds 60
        $settings = New-Object Xml.XmlReaderSettings
        $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
        $reader = [Xml.XmlReader]::Create($xmlPath, $settings)
        $document = New-Object Xml.XmlDocument
        try { $document.Load($reader) } finally { $reader.Dispose() }
        $archive = $document.SelectSingleNode("//*[local-name()='remotePackage' and @path='cmdline-tools;latest']/*[local-name()='archives']/*[local-name()='archive'][*[local-name()='host-os']='windows']/*[local-name()='complete']")
        if ($null -eq $archive) { throw '官方仓库未返回 Windows 命令行工具，停止。' }
        $relative = $archive.SelectSingleNode("*[local-name()='url']").InnerText
        if ($relative -cnotmatch '^commandlinetools-win-[0-9]+_latest\.zip$') { throw '官方归档地址不符合预期，停止。' }
        $checksum = $archive.SelectSingleNode("*[local-name()='checksum']")
        $algorithm = $checksum.GetAttribute('type').ToUpperInvariant().Replace('-', '')
        if ($algorithm -notin @('SHA1', 'SHA256')) { throw '无法识别官方归档校验算法。' }
        $zip = Join-Path $temporary 'tools.zip'
        Write-Host ('下载来源：https://dl.google.com/android/repository/' + $relative)
        Receive-JobsAndroidVerifiedArchive -Uri ('https://dl.google.com/android/repository/' + $relative) -Destination $zip -Algorithm $algorithm -Checksum $checksum.InnerText.Trim()
        $expanded = Join-Path $temporary 'expanded'
        Expand-JobsAndroidArchive -Archive $zip -Destination $expanded
        $source = Join-Path $expanded 'cmdline-tools'
        foreach ($name in @('sdkmanager', 'avdmanager')) {
            if (-not (Test-Path -LiteralPath (Join-Path $source ('lib/' + $name + '-classpath.jar')) -PathType Leaf)) { throw '下载工具目录结构不完整。' }
        }
        $destination = Join-Path $parent ('jobs-' + (Get-Date -Format 'yyyyMMddHHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        [IO.Directory]::Move($source, $destination)
        $toolsInstalled = $true
        return $destination
    } finally {
        [Net.ServicePointManager]::SecurityProtocol = $previousProtocol
        if ($toolsInstalled -and (Test-Path -LiteralPath $temporary)) { Remove-Item -LiteralPath $temporary -Recurse -Force }
        elseif (Test-Path -LiteralPath $temporary) { Write-Host ('未提交的下载暂存保留：' + $temporary) }
    }
}
function Assert-JobsAndroidCommandTools {
    param([string]$Java, [string]$Tools)
    [void](Invoke-JobsAndroidTool $Java $Tools 'sdkmanager' @('--version'))
    [void](Invoke-JobsAndroidTool $Java $Tools 'avdmanager' @('list', 'device', '-c'))
}
function Get-JobsAndroidHealthyTools {
    param([string]$Sdk, [string]$Java, [switch]$ReadOnly)
    $reason = '缺少 SDK Command-Line Tools。'
    foreach ($tools in @(Get-JobsAndroidTools $Sdk -All)) {
        if ([string]::IsNullOrWhiteSpace($tools)) { continue }
        try { Assert-JobsAndroidCommandTools $Java $tools; return $tools }
        catch { $reason = '现有 Command-Line Tools 体检失败：' + $_.Exception.Message + [Environment]::NewLine }
    }
    if ($ReadOnly) { throw ($reason + '只读体检不会修复或下载。') }
    # 获取自动重试，校验后只提交一个独立版本；确定性本地体检错误停止下游。
    $repaired = Install-JobsAndroidCommandTools -Sdk $Sdk -Reason $reason
    try { Assert-JobsAndroidCommandTools $Java $repaired }
    catch { throw ('Command-Line Tools 安装 / 修复后仍不可用，停止：' + $_.Exception.Message) }
    return $repaired
}
function Get-JobsAndroidUnhealthyComponents {
    param([string]$Sdk)
    foreach ($component in @(@('emulator', 'emulator/emulator.exe', '-version'), @('platform-tools', 'platform-tools/adb.exe', 'version'))) {
        $failure = $null
        $path = Join-Path $Sdk $component[1]
        try {
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw '执行文件不存在。' }
            $result = Invoke-JobsProcess -FilePath $path -Arguments @($component[2]) -TimeoutSeconds 20
            if ($result.ExitCode -ne 0) { throw ('退出码 ' + $result.ExitCode + '；' + $result.StdErr + $result.StdOut) }
        } catch { $failure = $_.Exception.Message }
        if ($failure) {
            [pscustomobject]@{ Id = $component[0]; Error = $failure; HasDirectory = (Test-Path -LiteralPath (Join-Path $Sdk $component[0]) -PathType Container) }
        }
    }
}
function Repair-JobsAndroidComponents {
    param([string]$Sdk, [string]$Java, [string]$Tools, [switch]$ReadOnly)
    $unhealthy = @(Get-JobsAndroidUnhealthyComponents $Sdk)
    if ($unhealthy.Count -eq 0) { return }
    $details = @($unhealthy | ForEach-Object { $_.Id + '：' + $_.Error }) -join [Environment]::NewLine
    if ($ReadOnly) { throw ('SDK 工具体检失败；只读模式不会修复：' + [Environment]::NewLine + $details) }
    $description = 'SDK 工具缺失或损坏：' + [Environment]::NewLine + $details + [Environment]::NewLine +
        '从 Google 官方源修复到 ' + $Sdk + '。损坏的已有工具包会先卸载再安装；下载失败时可能暂时缺失该工具。AVD、系统镜像及其它工具包保留。'
    Write-Host $description -ForegroundColor Yellow
    Invoke-JobsAndroidTool $Java $Tools 'sdkmanager' @(('--sdk_root=' + $Sdk), '--licenses') -Interactive
    foreach ($component in $unhealthy) {
        if ($component.HasDirectory) {
            Invoke-JobsAndroidTool $Java $Tools 'sdkmanager' @(('--sdk_root=' + $Sdk), '--uninstall', $component.Id) -Interactive
        }
    }
    $identifiers = @($unhealthy | ForEach-Object { $_.Id })
    Invoke-JobsAndroidTool $Java $Tools 'sdkmanager' (@(('--sdk_root=' + $Sdk), '--install') + $identifiers) -Interactive
    $remaining = @(Get-JobsAndroidUnhealthyComponents $Sdk)
    if ($remaining.Count -gt 0) {
        throw ('SDK 工具修复后仍不可用，停止：' + (@($remaining | ForEach-Object { $_.Id + '：' + $_.Error }) -join '；'))
    }
}
function Get-JobsAndroidImages {
    param([string]$Listing, [string]$Abi)
    $seen = @{}
    foreach ($line in ($Listing -split '\r?\n')) {
        if ($line -match '^\s*(system-images;android-(\d+(?:\.\d+)?(?:-ext\d+)?);(?:google_apis_playstore|google_apis|default);(x86_64|arm64-v8a))\s*\|') {
            if ($Matches[3] -ceq $Abi -and -not $seen.ContainsKey($Matches[1])) {
                $identifier = $Matches[1]
                $api = $Matches[2]
                $extension = 0
                if ($api -match '-ext(\d+)$') { $extension = [int]$Matches[1] }
                $apiVersion = $api -replace '-ext\d+$', ''
                if ($apiVersion -notmatch '\.') { $apiVersion += '.0' }
                $seen[$identifier] = [pscustomobject]@{ Version = [version]$apiVersion; Extension = $extension }
            }
        }
    }
    return @($seen.Keys | Sort-Object @{ Expression = { $seen[$_].Version }; Descending = $true }, @{ Expression = { $seen[$_].Extension }; Descending = $true }, @{ Expression = { if ($_ -like '*;google_apis;*') { 0 } elseif ($_ -like '*;google_apis_playstore;*') { 1 } else { 2 } } }, @{ Expression = { $_ } })
}
function Get-JobsAndroidDevices {
    param([string]$Listing)
    $items = @()
    foreach ($line in ($Listing -split '\r?\n')) {
        if ($line -match '^\s*id:\s+\d+\s+or\s+"([^"\r\n]+)"') { $items += $Matches[1] }
    }
    return @($items | Select-Object -Unique | Sort-Object @{ Expression = { $_ -notmatch '^pixel' } }, @{ Expression = { $_ }; Descending = $true })
}
function Get-JobsAndroidAvdHome {
    if ($env:ANDROID_AVD_HOME) { return [IO.Path]::GetFullPath($env:ANDROID_AVD_HOME) }
    if ($env:ANDROID_EMULATOR_HOME) { return Join-Path $env:ANDROID_EMULATOR_HOME 'avd' }
    if ($env:ANDROID_USER_HOME) { return Join-Path $env:ANDROID_USER_HOME 'avd' }
    return Join-Path ([Environment]::GetFolderPath('UserProfile')) '.android/avd'
}
function Clear-JobsAndroidPendingKeys {
    if ([Console]::IsInputRedirected) { return }
    $delay = [Diagnostics.Stopwatch]::StartNew()
    do {
        if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } else { Start-Sleep -Milliseconds 10 }
    } while ($delay.ElapsedMilliseconds -lt 150)
}
# 原生控制台区分方向键、空回车和 EOF，部分输入不会混入名称。
function Read-JobsAndroidNameInput {
    param([string]$Prompt)
    if ([Console]::IsInputRedirected) { return Read-JobsAndroidInput $Prompt }
    Write-JobsEnterChoiceText ($Prompt + '：') -NoNewline -Question
    $buffer = New-Object Text.StringBuilder
    while ($true) {
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq [ConsoleKey]::LeftArrow) {
            [Console]::WriteLine()
            Clear-JobsAndroidPendingKeys
            return $null
        }
        if ($key.Key -eq [ConsoleKey]::Escape -or [int]$key.KeyChar -in @(3,4,26)) {
            throw [OperationCanceledException]::new('已取消。')
        }
        if ($key.Key -eq [ConsoleKey]::Enter) { [Console]::WriteLine(); return $buffer.ToString() }
        if ($key.Key -eq [ConsoleKey]::Backspace) {
            if ($buffer.Length) { $buffer.Length--; [Console]::Write("`b `b") }
        } elseif (-not [char]::IsControl($key.KeyChar)) {
            [void]$buffer.Append($key.KeyChar)
            [Console]::Write($key.KeyChar)
        }
    }
}
function New-JobsAndroidAvdName {
    param([string]$Device, [string]$Image, [string[]]$Existing, [string]$AvdHome)
    $api = 'API'
    if ($Image -match ';android-(\d+(?:\.\d+)?(?:-ext\d+)?);') { $api = 'API' + $Matches[1] }
    for ($attempt = 0; $attempt -lt 8; $attempt++) {
        $prefix = 'Jobs_' + ($Device -replace '[^a-zA-Z0-9_.-]', '_') + '_' + $api
        $name = $prefix.Substring(0, [Math]::Min(71, $prefix.Length)) + '_' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        if ($name -notin $Existing -and -not (Test-Path -LiteralPath (Join-Path $AvdHome ($name + '.ini'))) -and -not (Test-Path -LiteralPath (Join-Path $AvdHome ($name + '.avd')))) { return $name }
    }
    throw '无法生成未占用的 AVD 名称。'
}
function Read-JobsAndroidAvdName {
    param([string]$Device, [string]$Image, [string[]]$Existing, [string]$AvdHome)
    $proposed = New-JobsAndroidAvdName $Device $Image $Existing $AvdHome
    while ($true) {
        $name = Read-JobsAndroidNameInput ("模拟器名称（回车使用 $proposed，← 返回系统，Esc / Ctrl+C 取消）")
        if ($null -eq $name) { return $null }
        if ($name.Length -eq 0) { $name = $proposed }
        if ($name -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.-]{0,79}\z' -or $name.EndsWith('.') -or $name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
            Write-Warning 'AVD 名称须为 1–80 位英文字母、数字、下划线、点或连字符，首位为字母或数字，不能以点结尾或使用 Windows 保留名。'
            continue
        }
        if ($name -in $Existing -or (Test-Path -LiteralPath (Join-Path $AvdHome ($name + '.ini'))) -or (Test-Path -LiteralPath (Join-Path $AvdHome ($name + '.avd')))) {
            Write-Warning ('已有同名 AVD 或遗留文件，请换个名称。' + $name)
            if ($name -ieq $proposed) { $proposed = New-JobsAndroidAvdName $Device $Image $Existing $AvdHome }
            continue
        }
        return $name
    }
}
function Test-JobsAndroidBoot {
    param([string]$Adb, [string]$Serial, [string]$ExpectedName)
    $result = Invoke-JobsProcess -FilePath $Adb -Arguments @('-s', $Serial, 'shell', 'getprop', 'sys.boot_completed') -TimeoutSeconds 10
    if ($result.ExitCode -ne 0 -or $result.StdOut.Trim() -cne '1') { return $false }
    $nameResult = Invoke-JobsProcess -FilePath $Adb -Arguments @('-s', $Serial, 'emu', 'avd', 'name') -TimeoutSeconds 10
    return $nameResult.ExitCode -eq 0 -and @($nameResult.StdOut -split '\r?\n')[0].Trim() -ceq $ExpectedName
}
function Start-JobsAndroidAvd {
    param([string]$Sdk, [string]$Name)
    $emulator = Join-Path $Sdk 'emulator/emulator.exe'
    $adb = Join-Path $Sdk 'platform-tools/adb.exe'
    $devices = Invoke-JobsProcess -FilePath $adb -Arguments @('devices') -TimeoutSeconds 20
    if ($devices.ExitCode -ne 0) { throw ('adb 设备检查失败：' + $devices.StdErr) }
    foreach ($line in ($devices.StdOut -split '\r?\n')) {
        if ($line -match '^(emulator-\d+)\s+device\s*$') {
            $serial = $Matches[1]
            $avd = Invoke-JobsProcess -FilePath $adb -Arguments @('-s', $serial, 'emu', 'avd', 'name') -TimeoutSeconds 15
            if ($avd.ExitCode -eq 0 -and @($avd.StdOut -split '\r?\n')[0].Trim() -ceq $Name) {
                if (Test-JobsAndroidBoot $adb $serial $Name) { Write-Host ('模拟器已运行：' + $Name); return $serial }
                throw ('该 AVD 已在启动中，请稍后检查：' + $Name)
            }
        }
    }
    $port = 0
    for ($candidate = 5554; $candidate -le 5682; $candidate += 2) {
        $listeners = @()
        try {
            foreach ($value in @($candidate, ($candidate + 1))) { $listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $value); $listener.Start(); $listeners += $listener }
            $port = $candidate
        } catch { } finally { foreach ($listener in $listeners) { $listener.Stop() } }
        if ($port) { break }
    }
    if (-not $port) { throw '没有空闲模拟器端口。' }
    $logs = Join-Path (Get-JobsInstallRoot) 'logs'
    [void][IO.Directory]::CreateDirectory($logs)
    $prefix = Join-Path $logs ($Name + '-' + (Get-Date -Format 'yyyyMMddHHmmss'))
    $process = Start-Process -FilePath $emulator -ArgumentList @('-avd', (Quote-JobsArgument $Name), '-port', $port, '-no-boot-anim') -RedirectStandardOutput ($prefix + '.stdout.log') -RedirectStandardError ($prefix + '.stderr.log') -PassThru
    Write-Host ('等待 Android 完成启动；日志：' + $prefix + '.stderr.log')
    $deadline = [DateTime]::UtcNow.AddSeconds(180)
    try {
        while ([DateTime]::UtcNow -lt $deadline) {
            if ($process.HasExited) { throw ('模拟器退出，退出码 ' + $process.ExitCode + '；日志：' + $prefix + '.stderr.log') }
            if (Test-JobsAndroidBoot $adb ('emulator-' + $port) $Name) { Write-Host ('Android 模拟器已就绪：' + $Name) -ForegroundColor Green; return ('emulator-' + $port) }
            Start-Sleep -Seconds 2
        }
        throw ('等待启动超时；保留 AVD / 进程，请查看日志：' + $prefix + '.stderr.log')
    } finally { $process.Dispose() }
}
function Test-JobsAndroidDesktop {
    param([string]$Target)
    $desktop = [Environment]::GetFolderPath('DesktopDirectory')
    if ([string]::IsNullOrWhiteSpace($desktop)) { return $false }
    return [string]::Equals([IO.Path]::GetFullPath($Target).TrimEnd('\', '/'), [IO.Path]::GetFullPath($desktop).TrimEnd('\', '/'), [StringComparison]::OrdinalIgnoreCase)
}
# 集成运行复用随包 Runner 的选择器，桌面菜单继续使用自己的入口。
function Select-JobsAndroidConfiguration {
    param([string[]]$Devices, [string[]]$Images, [string[]]$Existing, [bool]$Download)
    $avdHome = Get-JobsAndroidAvdHome
    $title = if ($Download) { '选择待安装稳定系统镜像' } else { '选择已安装系统镜像' }
    $step = 'model'
    while ($true) {
        switch ($step) {
            'model' {
                $device = Read-JobsAndroidChoice '选择 Android 设备型号' $Devices -Back
                if ($null -eq $device) { return $null }
                $step = 'image'
            }
            'image' {
                $image = Read-JobsAndroidChoice $title $Images -Back
                $step = if ($null -eq $image) { 'model' } else { 'name' }
            }
            'name' {
                $name = Read-JobsAndroidAvdName $device $image $Existing $avdHome
                $step = if ($null -eq $name) { 'image' } else { 'confirm' }
            }
            'confirm' {
                Write-Host "Android 模拟器创建清单`n机型：$device`n系统：$image`n模拟器名：$name" -ForegroundColor Green
                Write-Host "仅新增并启动，保留已有 AVD。目录：$avdHome" -ForegroundColor Yellow
                if ($Download) { Write-Host '确认后从 Google 官方源下载镜像，可能需要数 GB。SDK 许可由本人确认。' -ForegroundColor Yellow }
                Write-Host '回车确认创建，← 返回命名，Esc / Ctrl+C 取消。' -ForegroundColor Yellow
                $confirmation = Read-JobsAndroidChoice '确认创建并启动' @("创建并启动 $name") -Back
                if ($null -eq $confirmation) { $step = 'name'; continue }
                return [pscustomobject]@{ Device = $device; Image = $image; Name = $name; AvdHome = $avdHome }
            }
        }
    }
}
function Invoke-JobsAndroidSimulatorAction {
    param([string]$Target, [switch]$Create, [switch]$RunAfterCreate, [switch]$IntroAccepted)
    if ($RunAfterCreate -and (-not $Create -or -not $env:JOBS_FLUTTER_CREATED_DEVICE_FILE)) { throw '缺少 Flutter 模拟器创建上下文。' }
    if (-not (Test-JobsAndroidDesktop $Target)) { throw '此入口仅适用于系统桌面空白。' }
    $sdk = Get-JobsAndroidSdk
    if (-not $IntroAccepted) { Show-JobsAndroidIntro $sdk }
    $abi = Get-JobsAndroidArchitecture
    [void][IO.Directory]::CreateDirectory($sdk)
    $oldAndroidHome = $env:ANDROID_HOME
    $oldJavaHome = $env:JAVA_HOME
    $oldSdkRoot = $env:ANDROID_SDK_ROOT
    try {
        $java = Get-JobsAndroidJava
        $env:ANDROID_HOME = $sdk
        $env:ANDROID_SDK_ROOT = $sdk
        $env:JAVA_HOME = Split-Path -Parent (Split-Path -Parent $java)
        Write-Host ('SDK 来源：' + $sdk + [Environment]::NewLine + 'Java 来源：' + $java)
        $tools = Get-JobsAndroidHealthyTools -Sdk $sdk -Java $java
        Repair-JobsAndroidComponents -Sdk $sdk -Java $java -Tools $tools
        $emulator = Join-Path $sdk 'emulator/emulator.exe'
        $acceleration = Invoke-JobsProcess -FilePath $emulator -Arguments @('-accel-check') -TimeoutSeconds 20
        if ($acceleration.ExitCode -ne 0) { throw ('硬件加速不可用，请按官方说明启用 WHPX / BIOS 虚拟化；不会自动修改系统：https://developer.android.com/studio/run/emulator-acceleration' + [Environment]::NewLine + $acceleration.StdOut + $acceleration.StdErr) }
        while ($true) {
            $list = Invoke-JobsProcess -FilePath $emulator -Arguments @('-list-avds') -TimeoutSeconds 20
            if ($list.ExitCode -ne 0) { throw '现有 AVD 清单读取失败。' }
            $existing = @($list.StdOut -split '\r?\n' | Where-Object { $_ -cmatch '^[a-zA-Z0-9_.-]+$' })
            if (-not $Create) {
                $name = Read-JobsAndroidChoice '选择已有 AVD' ($existing + @('刷新设备','新建模拟器…')) -Back
                if ($null -eq $name) { Show-JobsAndroidIntro $sdk; continue }
                if ($name -ceq '刷新设备') { continue }
                if ($name -cne '新建模拟器…') { break }
            }
            $devices = @(Get-JobsAndroidDevices (Invoke-JobsAndroidTool $java $tools 'avdmanager' @('list', 'device')))
            $listing = Invoke-JobsAndroidTool $java $tools 'sdkmanager' @(('--sdk_root=' + $sdk), '--list_installed')
            $images = @(Get-JobsAndroidImages $listing $abi)
            $download = $images.Count -eq 0
            if ($download) {
                Write-Host ('没有本机 ' + $abi + ' 镜像，自动查询 Google 官方稳定镜像清单。')
                $listing = Invoke-JobsAndroidTool $java $tools 'sdkmanager' @(('--sdk_root=' + $sdk), '--list', '--channel=0')
                $images = @(Get-JobsAndroidImages $listing $abi)
            }
            $configuration = Select-JobsAndroidConfiguration $devices $images $existing $download
            if ($null -eq $configuration) {
                if ($RunAfterCreate) {
                    $navigation = [OperationCanceledException]::new('返回 Android 虚拟设备列表。')
                    $navigation.Data['JobsPickerAction'] = 'back'
                    throw $navigation
                }
                if ($Create) { Show-JobsAndroidIntro $sdk }
                continue
            }
            $device = $configuration.Device
            $image = $configuration.Image
            $name = $configuration.Name
            $avdHome = $configuration.AvdHome
            if ($download) {
                Write-Host ('自动安装选中的镜像：' + $image + '；目标：' + $sdk + '，可能下载数 GB。')
                Invoke-JobsAndroidTool $java $tools 'sdkmanager' @(('--sdk_root=' + $sdk), '--licenses') -Interactive
                Invoke-JobsAndroidTool $java $tools 'sdkmanager' @(('--sdk_root=' + $sdk), '--install', $image) -Interactive
                $installed = Invoke-JobsAndroidTool $java $tools 'sdkmanager' @(('--sdk_root=' + $sdk), '--list_installed')
                if ($image -notin @(Get-JobsAndroidImages $installed $abi)) { throw '镜像安装后复检失败，停止。' }
            }
            if ((Test-Path -LiteralPath (Join-Path $avdHome ($name + '.ini'))) -or (Test-Path -LiteralPath (Join-Path $avdHome ($name + '.avd')))) {
                throw '创建前发现同名 AVD，已停止。'
            }
            # 无 --force，不覆盖已有 AVD；失败保留本次目录便于查日志。
            [void](Invoke-JobsAndroidTool $java $tools 'avdmanager' @('create', 'avd', '--name', $name, '--package', $image, '--device', $device) -InputText "no`n")
            $created = Invoke-JobsProcess -FilePath $emulator -Arguments @('-list-avds') -TimeoutSeconds 20
            if ($created.ExitCode -ne 0 -or $name -notin @($created.StdOut -split '\r?\n')) { throw ('创建后未在 AVD 清单找到 ' + $name + '，停止。') }
            Write-JobsLog ('Created Android AVD ' + $name)
            break
        }
        $serial = Start-JobsAndroidAvd $sdk $name
        if ($env:JOBS_FLUTTER_CREATED_DEVICE_FILE -and $Create) {
            if ($serial -cnotmatch '^emulator-[0-9]+$') { throw '模拟器已创建，但未确认可靠 Android serial；未返回运行目标。' }
            $identity = if ($RunAfterCreate) { "Android`t$serial`t$name`n" } else { "Android`t$serial`n" }
            [IO.File]::WriteAllText($env:JOBS_FLUTTER_CREATED_DEVICE_FILE, $identity, (New-Object Text.UTF8Encoding($false)))
        }
    } finally { $env:ANDROID_HOME = $oldAndroidHome; $env:JAVA_HOME = $oldJavaHome; $env:ANDROID_SDK_ROOT = $oldSdkRoot }
}
function Invoke-JobsFeature {
    param([Parameter(Mandatory = $true)][string]$Target)
    Invoke-JobsAndroidSimulatorAction -Target (Resolve-JobsTarget $Target) -Create
}
Export-ModuleMember -Function Invoke-JobsFeature
