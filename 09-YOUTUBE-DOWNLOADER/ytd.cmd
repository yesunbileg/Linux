@echo off
setlocal DisableDelayedExpansion
rem Windows Terminal launcher. The payload begins at the marker below.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$env:YTD_CMD_SOURCE=$args[0];if($args.Count -gt 1){$r=@($args[1..($args.Count-1)])}else{$r=@()};if($r.Count){$env:YTD_CMD_ARGS_JSON=(ConvertTo-Json -InputObject $r -Compress)}else{$env:YTD_CMD_ARGS_JSON='[]'};$t=[IO.File]::ReadAllText($env:YTD_CMD_SOURCE);$m=':'+'POWERSHELL';$i=$t.IndexOf($m);if($i -lt 0){throw 'PowerShell payload not found'};Invoke-Expression $t.Substring($i+$m.Length)" "%~f0" %*
exit /b %ERRORLEVEL%
:POWERSHELL
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$script:Esc = [char]27
$script:Reset = "$($script:Esc)[0m"; $script:Bold = "$($script:Esc)[1m"; $script:Dim = "$($script:Esc)[2m"
$script:Cyan = "$($script:Esc)[36m"; $script:Green = "$($script:Esc)[32m"; $script:Yellow = "$($script:Esc)[33m"; $script:Red = "$($script:Esc)[31m"
$script:Clear = "$($script:Esc)[2J$($script:Esc)[H"
$script:OutputTemplate = '%(title).180B [%(id)s].%(ext)s'
$script:YeskoLogo = @(
    "$($script:Esc)[1;38;5;51m██╗   ██╗███████╗███████╗██╗  ██╗ ██████╗$($script:Reset)",
    "$($script:Esc)[1;38;5;45m╚██╗ ██╔╝██╔════╝██╔════╝██║ ██╔╝██╔═══██╗$($script:Reset)",
    "$($script:Esc)[1;38;5;39m ╚████╔╝ █████╗  ███████╗█████╔╝ ██║   ██║$($script:Reset)",
    "$($script:Esc)[1;38;5;33m  ╚██╔╝  ██╔══╝  ╚════██║██╔═██╗ ██║   ██║$($script:Reset)",
    "$($script:Esc)[1;38;5;27m   ██║   ███████╗███████║██║  ██╗╚██████╔╝$($script:Reset)",
    "$($script:Esc)[1;38;5;21m   ╚═╝   ╚══════╝╚══════╝╚═╝  ╚═╝ ╚═════╝$($script:Reset)"
)
$script:PetLeft = 47; $script:PetWidth = 18; $script:BrandRows = 9
$script:PetPoses = @{
    idle      = @('   /\_/\\', '  ( o.o )', '   > ^ <')
    shy       = @('   /\_/\\', '  ( ^.^ )', '  /  _  \')
    sitting   = @('   /\_/\\', '  ( -.- )', '  /|   |\', '   /   \')
    wave      = @('   /\_/\\', '  ( o.o )ノ', '   > ^ <')
    side      = @('   /\_/\\', '  ( o.o )>', '   /   \')
    celebrate = @(' \  /\_/\  /', '  \( ^o^ )/', '    > ^ <')
    cry       = @('   /\_/\\', '  ( T.T )', '   > ^ <')
    heart     = @('  ♥ /\_/\\ ♥', '   ( ^.^ )', '    > ^ <')
    question  = @('   /\_/\\  ?', '  ( o.o )', '   > ^ <')
    sleep     = @('   /\_/\\  z', '  ( -.- ) z', '   > ^ <')
}
$script:AppDir = Join-Path $env:LOCALAPPDATA 'YTD-Downloader'
$script:ToolsDir = Join-Path $script:AppDir 'tools'
$script:YtDlp = Join-Path $script:ToolsDir 'yt-dlp.exe'
$script:FfmpegRoot = Join-Path $script:ToolsDir 'ffmpeg'
$script:DenoDir = Join-Path $script:ToolsDir 'deno'
$script:Deno = Join-Path $script:DenoDir 'deno.exe'
$script:FoldersFile = Join-Path $script:AppDir 'folders.txt'
$script:InstalledCommand = Join-Path $script:AppDir 'ytd.cmd'
$script:ExitRequested = $false

function Clear-Ui { [Console]::Write($script:Clear) }
function Show-Pet([string]$Pose = 'idle') {
    $size = Get-TerminalSize
    if ($size.Width -lt ($script:PetLeft + $script:PetWidth) -or $size.Height -lt 23) { return }
    $lines = $script:PetPoses[$Pose]; if (-not $lines) { $lines = $script:PetPoses.idle }
    for ($i = 0; $i -lt $lines.Count; $i++) { [Console]::Write("$($script:Esc)[$($i + 1);$($script:PetLeft)H$($script:Cyan)$($lines[$i].PadRight($script:PetWidth))$($script:Reset)") }
}
function Write-YeskoHeader([string]$Pose = 'idle') {
    [Console]::WriteLine()
    foreach ($line in $script:YeskoLogo) { [Console]::WriteLine("  $line") }
    [Console]::WriteLine(); [Console]::WriteLine(); Show-Pet $Pose
    [Console]::Write("$($script:Esc)[$($script:BrandRows + 1);1H")
}
function Get-TerminalSize {
    try { return @{ Width = [Console]::WindowWidth; Height = [Console]::WindowHeight } }
    catch { return @{ Width = 96; Height = 24 } }
}
function Get-Field($Object, [string]$Name, $Default = $null) {
    if ($null -eq $Object) { return $Default }
    $p = $Object.PSObject.Properties[$Name]
    if ($null -eq $p -or $null -eq $p.Value) { return $Default }
    return $p.Value
}
function Get-TextWidth([string]$Text) { return $Text.Length }
function Truncate([string]$Text, [int]$Width) {
    if ($null -eq $Text) { return '' }
    if ($Width -le 0) { return '' }
    if ((Get-TextWidth $Text) -le $Width) { return $Text }
    if ($Width -le 3) { return '.' * $Width }
    return $Text.Substring(0, [Math]::Max(0, $Width - 3)) + '...'
}
function One-Line([string]$Text) { return (($Text -replace '\s+', ' ').Trim()) }
function Format-Mb($Value) {
    if ($null -eq $Value -or [double]$Value -le 0) { return '? MB' }
    return ('{0:N1} MB' -f ([double]$Value / 1000000))
}
function Test-Url([string]$Value) { return $Value -match '^https?://\S+$' }
function Get-NormalPath([string]$Path) {
    return [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Path.Trim()))
}
function Get-UniquePaths($Paths) {
    $seen = @{}; $result = @()
    foreach ($path in $Paths) {
        if ([string]::IsNullOrWhiteSpace([string]$path)) { continue }
        $normal = Get-NormalPath ([string]$path)
        if (-not $seen.ContainsKey($normal)) { $seen[$normal] = $true; $result += $normal }
    }
    return ,$result
}
function Get-DefaultFolders {
    return Get-UniquePaths @(
        (Join-Path $env:USERPROFILE 'Downloads\YouTube'),
        (Join-Path $env:USERPROFILE 'Downloads'),
        (Get-Location).Path
    )
}
function Get-SavedFolders {
    $defaults = @(Get-DefaultFolders); $hidden = @{}; $custom = @()
    if (Test-Path -LiteralPath $script:FoldersFile) {
        foreach ($line in Get-Content -LiteralPath $script:FoldersFile -ErrorAction SilentlyContinue) {
            $line = $line.Trim(); if (-not $line -or $line.StartsWith('#')) { continue }
            if ($line.StartsWith('!')) { $hidden[(Get-NormalPath $line.Substring(1))] = $true }
            else { $custom += Get-NormalPath $line }
        }
    }
    return Get-UniquePaths (@($defaults | Where-Object { -not $hidden.ContainsKey($_) }) + $custom)
}
function Save-SavedFolders($Folders) {
    New-Item -ItemType Directory -Force -Path $script:AppDir | Out-Null
    $defaults = @(Get-DefaultFolders); $visible = @(Get-UniquePaths $Folders)
    $visibleSet = @{}; $visible | ForEach-Object { $visibleSet[$_] = $true }
    $defaultSet = @{}; $defaults | ForEach-Object { $defaultSet[$_] = $true }
    $lines = @($defaults | Where-Object { -not $visibleSet.ContainsKey($_) } | ForEach-Object { "!$_" })
    $lines += @($visible | Where-Object { -not $defaultSet.ContainsKey($_) })
    Set-Content -LiteralPath $script:FoldersFile -Value $lines -Encoding UTF8
}

function Install-YtdCommand {
    New-Item -ItemType Directory -Force -Path $script:AppDir | Out-Null
    $source = $env:YTD_CMD_SOURCE
    if (-not (Test-Path -LiteralPath $source)) { throw 'ytd.cmd source file is missing.' }
    if (-not [string]::Equals((Get-NormalPath $source), (Get-NormalPath $script:InstalledCommand), [StringComparison]::OrdinalIgnoreCase)) {
        Copy-Item -LiteralPath $source -Destination $script:InstalledCommand -Force
    }
    $legacyCommand = Join-Path $script:AppDir 'ytd.bat'
    if (Test-Path -LiteralPath $legacyCommand) { Remove-Item -LiteralPath $legacyCommand -Force }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @(); if ($userPath) { $parts = @($userPath -split ';' | Where-Object { $_ -and $_.Trim() }) }
    if ($parts -notcontains $script:AppDir) { [Environment]::SetEnvironmentVariable('Path', (($parts + $script:AppDir) -join ';'), 'User') }
    if ($env:Path -notlike "*$script:AppDir*") { $env:Path = "$script:AppDir;$env:Path" }
}
function Invoke-DownloadFile([string]$Name, [string]$Url, [string]$Destination) {
    Write-Host "Downloading $Name..." -ForegroundColor Cyan
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) { & $curl.Source '-fL' '--retry' '3' '--connect-timeout' '20' '-o' $Destination $Url }
    else { Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing }
    if ($LASTEXITCODE -and $curl) { throw "Could not download $Name." }
    if (-not (Test-Path -LiteralPath $Destination)) { throw "$Name download did not create a file." }
}
function Get-FfmpegDir {
    if (-not (Test-Path -LiteralPath $script:FfmpegRoot)) { return $null }
    $file = Get-ChildItem -LiteralPath $script:FfmpegRoot -Filter ffmpeg.exe -File -Recurse | Select-Object -First 1
    if ($file) { return $file.DirectoryName }; return $null
}
function Initialize-Dependencies {
    New-Item -ItemType Directory -Force -Path $script:ToolsDir | Out-Null
    if (-not (Test-Path -LiteralPath $script:YtDlp)) {
        Invoke-DownloadFile 'yt-dlp' 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe' $script:YtDlp
    }
    if (-not (Test-Path -LiteralPath $script:Deno)) {
        $asset = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'deno-aarch64-pc-windows-msvc.zip' } else { 'deno-x86_64-pc-windows-msvc.zip' }
        $zip = Join-Path $script:ToolsDir $asset
        New-Item -ItemType Directory -Force -Path $script:DenoDir | Out-Null
        Invoke-DownloadFile 'Deno JavaScript runtime' "https://github.com/denoland/deno/releases/latest/download/$asset" $zip
        Write-Host 'Extracting Deno...' -ForegroundColor Cyan
        Expand-Archive -LiteralPath $zip -DestinationPath $script:DenoDir -Force
    }
    if (-not (Test-Path -LiteralPath $script:Deno)) { throw 'deno.exe was not found after extraction.' }
    $script:FfmpegDir = Get-FfmpegDir
    if (-not $script:FfmpegDir) {
        $zip = Join-Path $script:ToolsDir 'ffmpeg-release-essentials.zip'
        Invoke-DownloadFile 'FFmpeg' 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip' $zip
        Write-Host 'Extracting FFmpeg...' -ForegroundColor Cyan
        Expand-Archive -LiteralPath $zip -DestinationPath $script:FfmpegRoot -Force
        $script:FfmpegDir = Get-FfmpegDir
    }
    if (-not $script:FfmpegDir) { throw 'ffmpeg.exe was not found after extraction.' }
}
function Get-YtdlpPrefix { return @('--ffmpeg-location', $script:FfmpegDir, '--js-runtimes', "deno:$script:Deno") }
function Invoke-Ytdlp($Args) { & $script:YtDlp @(Get-YtdlpPrefix) @Args; return $LASTEXITCODE }

function Read-NavKey([int]$TimeoutMs = -1) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while (-not [Console]::KeyAvailable) {
        if ($TimeoutMs -ge 0 -and $watch.ElapsedMilliseconds -ge $TimeoutMs) { return $null }
        Start-Sleep -Milliseconds 15
    }
    $key = [Console]::ReadKey($true)
    switch ($key.Key) {
        'UpArrow' { return 'up' }; 'DownArrow' { return 'down' }; 'LeftArrow' { return 'left' }; 'RightArrow' { return 'right' }
        'Enter' { return 'enter' }; 'Escape' { $script:ExitRequested = $true; return 'exit' }
        default { if ($key.KeyChar -eq 'j' -or $key.KeyChar -eq 'J') { return 'down' }; if ($key.KeyChar -eq 'k' -or $key.KeyChar -eq 'K') { return 'up' }; if ($key.KeyChar -eq 'q' -or $key.KeyChar -eq 'Q') { return 'quit' }; return [string]$key.KeyChar }
    }
}
function Read-LineNavigation([string]$Prompt) {
    $chars = New-Object 'System.Collections.Generic.List[char]'; $cursor = 0
    function Redraw-Line {
        $text = -join $chars; [Console]::Write("`r$($script:Esc)[2K$Prompt$text")
        $tail = $chars.Count - $cursor; if ($tail -gt 0) { [Console]::Write("$($script:Esc)[${tail}D") }
    }
    Redraw-Line
    while ($true) {
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq 'Enter') { [Console]::WriteLine(); return @{ Action = 'submit'; Value = (-join $chars) } }
        if ($key.Key -eq 'Escape') { return @{ Action = 'exit'; Value = $null } }
        if ($key.Key -eq 'LeftArrow') { if ($cursor -gt 0) { $cursor-- } elseif ($chars.Count -eq 0) { return @{ Action = 'back'; Value = $null } }; Redraw-Line; continue }
        if ($key.Key -eq 'RightArrow') { if ($cursor -lt $chars.Count) { $cursor++ }; Redraw-Line; continue }
        if ($key.Key -eq 'Home') { $cursor = 0; Redraw-Line; continue }
        if ($key.Key -eq 'End') { $cursor = $chars.Count; Redraw-Line; continue }
        if ($key.Key -eq 'Backspace') { if ($cursor -gt 0) { $chars.RemoveAt($cursor - 1); $cursor-- }; Redraw-Line; continue }
        if ($key.Key -eq 'Delete') { if ($cursor -lt $chars.Count) { $chars.RemoveAt($cursor) }; Redraw-Line; continue }
        if ($key.KeyChar -and -not [char]::IsControl($key.KeyChar)) { $chars.Insert($cursor, $key.KeyChar); $cursor++; Redraw-Line }
    }
}
function Draw-Menu([string]$Title, $Items, [int]$Selected, [string]$Subtitle = '') {
    $size = Get-TerminalSize; $left = [Math]::Min(24, [Math]::Max(16, [int]($size.Width / 3))); $right = [Math]::Max(12, $size.Width - $left - 7)
    $max = [Math]::Max(4, $size.Height - $script:BrandRows - $(if ($Subtitle) { 6 } else { 5 })); $count = @($Items).Count
    if ($count -gt $max) { $start = [Math]::Min([Math]::Max(0, $Selected - [int]($max / 2)), $count - $max); $end = $start + $max } else { $start = 0; $end = $count }
    Clear-Ui; Write-YeskoHeader 'idle'; [Console]::WriteLine("$($script:Cyan)$($script:Bold)$Title$($script:Reset)")
    if ($Subtitle) { [Console]::WriteLine("$($script:Dim)$(Truncate $Subtitle $size.Width)$($script:Reset)") }; [Console]::WriteLine()
    for ($i = $start; $i -lt $end; $i++) { $item = $Items[$i]; $style = if ($i -eq $Selected) { "$($script:Reset)$($script:Cyan)$($script:Bold)" } else { "$($script:Reset)$($script:Dim)" }; $cursor = if ($i -eq $Selected) { '>' } else { ' ' }; $leftText = (Truncate $item.Label $left).PadRight($left); $rightText = Truncate $item.Detail $right; [Console]::WriteLine("$style$cursor $leftText  $rightText$($script:Reset)") }
    $page = if ($count -gt $max) { "    $($start + 1)-$end/$count" } else { '' }
    [Console]::WriteLine("`n$($script:Dim)↑/↓ or j/k Select    Enter/→ OK    q/← Back    Esc Exit$page$($script:Reset)")
}
function Choose([string]$Title, $Items, [string]$Subtitle = '', [int]$Start = 0) {
    if (-not @($Items).Count) { return $null }; $selected = [Math]::Max(0, [Math]::Min($Start, @($Items).Count - 1))
    while ($true) { Draw-Menu $Title $Items $selected $Subtitle; $event = Read-NavKey
        if ($event -eq 'up') { $selected = ($selected - 1 + @($Items).Count) % @($Items).Count }
        elseif ($event -eq 'down') { $selected = ($selected + 1) % @($Items).Count }
        elseif ($event -in @('enter', 'right')) { Clear-Ui; return $Items[$selected] }
        elseif ($event -in @('quit', 'left', 'exit')) { Clear-Ui; return $null }
    }
}
function Wait-Navigation([string]$Prompt) {
    [Console]::Write($Prompt); while ($true) { $event = Read-NavKey; if ($event -in @('enter', 'right')) { [Console]::WriteLine(); return 'continue' }; if ($event -in @('quit', 'left', 'exit')) { [Console]::WriteLine(); return 'back' } }
}
function Get-ClipboardUrl { try { $value = (Get-Clipboard -Raw -ErrorAction Stop).Trim(); if (Test-Url $value) { return $value } } catch {}; return $null }
function Prompt-Url {
    $clip = Get-ClipboardUrl
    while ($true) {
        Clear-Ui; Write-YeskoHeader 'wave'; [Console]::WriteLine("  $($script:Cyan)$($script:Bold)YOUTUBE-DOWNLOADER$($script:Reset)`n`n  $($script:Dim)Paste or type a video URL.$($script:Reset)`n  $($script:Dim)Enter Submit   ← Back when empty   Esc Exit$($script:Reset)`n")
        if ($clip) { [Console]::WriteLine("  $($script:Dim)Clipboard: $(Truncate $clip 72)$($script:Reset)") }
        $result = Read-LineNavigation '  URL: '
        if ($result.Action -eq 'exit') { $script:ExitRequested = $true; return $null }; if ($result.Action -eq 'back') { return $null }
        $url = $result.Value.Trim(); if (-not $url -and $clip) { $url = $clip }; if (-not $url) { return $null }; if (Test-Url $url) { Clear-Ui; return $url }
        [Console]::WriteLine("$($script:Red)Invalid URL. Use http:// or https://$($script:Reset)")
        if ((Wait-Navigation "$($script:Dim)Enter/→ Retry   ←/q Back   Esc Exit$($script:Reset)") -eq 'back') { return $null }
    }
}

function Test-HasVideo($Format) { $v = Get-Field $Format 'vcodec'; return ($v -and "$v" -ne 'none') }
function Test-HasAudio($Format) { $a = Get-Field $Format 'acodec'; return ($a -and "$a" -ne 'none') }
function Get-FormatSize($Format) { foreach ($name in @('filesize', 'filesize_approx')) { $v = Get-Field $Format $name; if ($null -ne $v -and [double]$v -gt 0) { return [int64]$v } }; return $null }
function Get-Height($Format) { return [int](Get-Field $Format 'height' 0) }; function Get-Fps($Format) { return [int](Get-Field $Format 'fps' 0) }; function Get-Tbr($Format) { return [double](Get-Field $Format 'tbr' 0) }
function Get-AudioScore($Format) { $ext = [string](Get-Field $Format 'ext' '?'); $preferred = if ($ext -in @('m4a', 'mp4')) { 2 } elseif ($ext -in @('webm', 'opus')) { 1 } else { 0 }; $abr = [double](Get-Field $Format 'abr' (Get-Tbr $Format)); return $preferred * 1e15 + $abr * 1e9 + [double](Get-FormatSize $Format) }
function Get-VideoScore($Format) { return (Get-Height $Format) * 1e12 + (Get-Fps $Format) * 1e8 + (Get-Tbr $Format) * 1e3 + [double](Get-FormatSize $Format) }
function Select-Best($Formats, [string]$Type, [int]$MaxHeight = 0) { $best = $null; $score = -1; foreach ($format in $Formats) { if ($MaxHeight -and (Get-Height $format) -gt $MaxHeight) { continue }; $current = if ($Type -eq 'audio') { Get-AudioScore $format } else { Get-VideoScore $format }; if ($current -gt $score) { $best = $format; $score = $current } }; return $best }
function Get-Formats($Info) { return @($Info.formats | Where-Object { $_ -and (Get-Field $_ 'format_id') }) }
function Get-QuickSizes($Info) {
    $formats = @(Get-Formats $Info); $audio = @($formats | Where-Object { (Test-HasAudio $_) -and -not (Test-HasVideo $_) }); $videos = @($formats | Where-Object { (Test-HasVideo $_) -and (Get-Height $_) }); $videoOnly = @($videos | Where-Object { -not (Test-HasAudio $_) }); $progressive = @($videos | Where-Object { Test-HasAudio $_ }); $bestAudio = Select-Best $audio 'audio'
    function Combined($Video) { if (-not $Video) { return '? MB' }; $size = Get-FormatSize $Video; if (-not (Test-HasAudio $Video) -and $bestAudio -and $size) { $size += Get-FormatSize $bestAudio }; return Format-Mb $size }
    $candidates = if ($videoOnly.Count) { $videoOnly } else { $progressive }; $m4a = Select-Best @($audio | Where-Object { $_.ext -in @('m4a', 'mp4') }) 'audio'; if (-not $m4a) { $m4a = Select-Best $audio 'audio' }; $duration = [double](Get-Field $Info 'duration' 0)
    return @{ 'video-1080' = (Combined (Select-Best $candidates 'video' 1080)); 'video-720' = (Combined (Select-Best $candidates 'video' 720)); 'video-best' = (Combined (Select-Best $candidates 'video')); 'audio-m4a' = (Format-Mb (Get-FormatSize $m4a)); 'audio-mp3' = if ($duration) { '~' + (Format-Mb ($duration * 320000 / 8)) } else { '? MB' }; playlist = '?' }
}
function Get-VideoInfo([string]$Url) {
    Clear-Ui; [Console]::WriteLine("$($script:Cyan)$($script:Bold)Reading formats...$($script:Reset)`n$($script:Dim)yt-dlp is checking available resolutions and sizes.$($script:Reset)")
    $err = [IO.Path]::GetTempFileName(); try { $args = @(Get-YtdlpPrefix) + @('-J', '--no-playlist', '--no-warnings', $Url); $json = (& $script:YtDlp @args 2>$err | Out-String); if ($LASTEXITCODE) { throw "Could not read formats: $(One-Line (Get-Content $err -Raw))" }; return $json | ConvertFrom-Json } finally { Remove-Item $err -Force -ErrorAction SilentlyContinue }
}
function Start-VideoProbe([string]$Url) {
    $out = [IO.Path]::GetTempFileName(); $err = [IO.Path]::GetTempFileName()
    $job = Start-Job -ArgumentList $script:YtDlp, $script:FfmpegDir, $script:Deno, $Url, $out, $err -ScriptBlock { param($y,$f,$d,$u,$o,$e); & $y '--ffmpeg-location' $f '--js-runtimes' ("deno:" + $d) '-J' '--no-playlist' '--no-warnings' $u 1>$o 2>$e; return $LASTEXITCODE }
    return [pscustomobject]@{ Job = $job; Out = $out; Err = $err }
}
function Finish-VideoProbe($Probe, [int]$WaitSeconds = 0) {
    if ($WaitSeconds) { Wait-Job -Job $Probe.Job -Timeout $WaitSeconds | Out-Null }; if ($Probe.Job.State -notin @('Completed', 'Failed', 'Stopped')) { throw 'Format analysis timed out.' }
    $code = @(Receive-Job -Job $Probe.Job -ErrorAction SilentlyContinue | Select-Object -Last 1)[0]; $stderr = if (Test-Path $Probe.Err) { Get-Content $Probe.Err -Raw } else { '' }; $stdout = if (Test-Path $Probe.Out) { Get-Content $Probe.Out -Raw } else { '' }
    Remove-Job $Probe.Job -Force -ErrorAction SilentlyContinue; Remove-Item $Probe.Out, $Probe.Err -Force -ErrorAction SilentlyContinue
    if ([int]$code -ne 0) { throw "Could not read formats: $(One-Line $stderr)" }; try { return $stdout | ConvertFrom-Json } catch { throw "yt-dlp returned invalid JSON: $(One-Line $stderr)" }
}
function Stop-VideoProbe($Probe) { if ($Probe -and $Probe.Job.State -notin @('Completed', 'Failed', 'Stopped')) { Stop-Job $Probe.Job -ErrorAction SilentlyContinue }; if ($Probe) { Remove-Job $Probe.Job -Force -ErrorAction SilentlyContinue; Remove-Item $Probe.Out, $Probe.Err -Force -ErrorAction SilentlyContinue } }

$script:Modes = @(
    [pscustomobject]@{ Key='video-1080'; Label='Video 1080p'; Detail='mp4 priority, safe default'; Args=@('-f','bv*[height<=1080][ext=mp4]+ba[ext=m4a]/b[height<=1080][ext=mp4]/bv*[height<=1080]+ba/b[height<=1080]','--merge-output-format','mp4'); Playlist=$false; Audio=$false },
    [pscustomobject]@{ Key='video-720'; Label='Video 720p'; Detail='smaller mp4 priority'; Args=@('-f','bv*[height<=720][ext=mp4]+ba[ext=m4a]/b[height<=720][ext=mp4]/bv*[height<=720]+ba/b[height<=720]','--merge-output-format','mp4'); Playlist=$false; Audio=$false },
    [pscustomobject]@{ Key='video-best'; Label='Video best'; Detail='best native quality'; Args=@('-f','bv*+ba/b'); Playlist=$false; Audio=$false },
    [pscustomobject]@{ Key='audio-m4a'; Label='Audio m4a'; Detail='light audio extract'; Args=@('-f','ba[ext=m4a]/ba','-x','--audio-format','m4a','--audio-quality','0'); Playlist=$false; Audio=$true },
    [pscustomobject]@{ Key='audio-mp3'; Label='Audio mp3'; Detail='compatible, converts with ffmpeg'; Args=@('-f','ba','-x','--audio-format','mp3','--audio-quality','0'); Playlist=$false; Audio=$true },
    [pscustomobject]@{ Key='playlist'; Label='Playlist video'; Detail='downloads full playlist'; Args=@('-f','bv*[height<=720][ext=mp4]+ba[ext=m4a]/b[height<=720][ext=mp4]/bv*[height<=720]+ba/b[height<=720]','--merge-output-format','mp4'); Playlist=$true; Audio=$false }
)
$script:NoExtras = [pscustomobject]@{ Key='none'; Label='No extras'; Detail='smallest download'; Args=@() }
$script:Thumbnail = [pscustomobject]@{ Key='thumbnail'; Label='Thumbnail image'; Detail='save jpg next to file'; Args=@('--write-thumbnail','--convert-thumbnails','jpg') }
$script:Subtitles = [pscustomobject]@{ Key='subs'; Label='CC subtitles'; Detail='manual+auto captions, embed if possible'; Args=@('--write-subs','--write-auto-subs','--sub-langs','all,-live_chat','--embed-subs') }
$script:ThumbnailSubtitles = [pscustomobject]@{ Key='thumbnail-subs'; Label='Thumbnail + CC'; Detail='image file + embedded captions'; Args=@('--write-thumbnail','--convert-thumbnails','jpg','--write-subs','--write-auto-subs','--sub-langs','all,-live_chat','--embed-subs') }
$script:Cover = [pscustomobject]@{ Key='cover'; Label='Cover art'; Detail='embed thumbnail into audio'; Args=@('--embed-thumbnail','--embed-metadata','--convert-thumbnails','jpg') }
$script:CoverThumbnail = [pscustomobject]@{ Key='cover-thumbnail'; Label='Cover + image file'; Detail='embed cover and save jpg'; Args=@('--write-thumbnail','--embed-thumbnail','--embed-metadata','--convert-thumbnails','jpg') }
$script:Extras = @($script:NoExtras, $script:Thumbnail, $script:Subtitles, $script:ThumbnailSubtitles, $script:Cover, $script:CoverThumbnail)
function Find-Mode([string]$Key) { $mode = @($script:Modes | Where-Object { $_.Key -eq $Key })[0]; if (-not $mode) { throw "Unknown mode: $Key" }; return $mode }
function Find-Extras([string]$Key) { $extra = @($script:Extras | Where-Object { $_.Key -eq $Key })[0]; if (-not $extra) { throw "Unknown extras: $Key" }; return $extra }
function Build-OtherModes($Info) {
    $formats = @(Get-Formats $Info); $audio = @($formats | Where-Object { (Test-HasAudio $_) -and -not (Test-HasVideo $_) }); $videoOnly = @($formats | Where-Object { (Test-HasVideo $_) -and -not (Test-HasAudio $_) -and (Get-Height $_) }); $progressive = @($formats | Where-Object { (Test-HasVideo $_) -and (Test-HasAudio $_) -and (Get-Height $_) }); $bestAudio = Select-Best $audio 'audio'; $modes = @()
    foreach ($item in @($videoOnly | Sort-Object @{Expression={Get-VideoScore $_};Descending=$true})) { $id=[string]$item.format_id; $ext=[string]$item.ext; $fps=Get-Fps $item; $fpsText=if($fps -gt 30){"${fps}fps "}else{''}; $size=Get-FormatSize $item; if($bestAudio -and $size){$size += Get-FormatSize $bestAudio}; $merge=if($ext -in @('mp4','m4v') -and $bestAudio -and $bestAudio.ext -in @('m4a','mp4')){@('--merge-output-format','mp4')}elseif($bestAudio){@('--merge-output-format','mkv')}else{@()}; $selector=if($bestAudio){"$id+$($bestAudio.format_id)/$id+ba/b"}else{$id}; $modes += [pscustomobject]@{Key="other-$id";Label="Video $($item.height)p $fpsText$ext #$id";Detail="$(Format-Mb $size)$(if($bestAudio){' + audio'}else{' video-only'})";Args=@('-f',$selector)+$merge;Playlist=$false;Audio=$false} }
    foreach ($item in @($progressive | Sort-Object @{Expression={Get-VideoScore $_};Descending=$true})) { $id=[string]$item.format_id; $fps=Get-Fps $item; $fpsText=if($fps -gt 30){"${fps}fps "}else{''}; $modes += [pscustomobject]@{Key="other-$id";Label="Video $($item.height)p $fpsText$($item.ext) #$id";Detail="$(Format-Mb (Get-FormatSize $item)) audio included";Args=@('-f',$id);Playlist=$false;Audio=$false} }
    foreach ($item in @($audio | Sort-Object @{Expression={Get-AudioScore $_};Descending=$true})) { $id=[string]$item.format_id; $abr=[int](Get-Field $item 'abr' 0); $target=if($item.ext -in @('m4a','mp4')){'m4a'}else{'mp3'}; $modes += [pscustomobject]@{Key="other-audio-$id";Label="Audio $(if($abr){"${abr}k "})$($item.ext) #$id";Detail="$(Format-Mb (Get-FormatSize $item)) source → $target";Args=@('-f',$id,'-x','--audio-format',$target,'--audio-quality','0');Playlist=$false;Audio=$true} }
    if (-not $modes.Count) { throw 'No usable formats found.' }; return ,$modes
}
function Choose-OtherMode($Info) { $title = One-Line ([string](Get-Field $Info 'title' 'All usable formats.')); $modes = @(Build-OtherModes $Info); $item = Choose 'Other formats' @($modes | ForEach-Object { [pscustomobject]@{Label=$_.Label;Detail=$_.Detail;Value=$_} }) $title; if ($item) { return $item.Value }; return $null }
function Draw-DownloadTypeMenu($Items, [int]$Selected, $Sizes, [string]$Status) {
    $size = Get-TerminalSize; $sizeWidth=12; $label=[Math]::Min(24,[Math]::Max(16,[int]($size.Width/4))); $detail=[Math]::Max(16,$size.Width-$label-$sizeWidth-8); $max=[Math]::Max(4,$size.Height-$script:BrandRows-7); $count=@($Items).Count
    if($count -gt $max){$start=[Math]::Min([Math]::Max(0,$Selected-[int]($max/2)),$count-$max);$end=$start+$max}else{$start=0;$end=$count}; Clear-Ui; Write-YeskoHeader 'question'; [Console]::WriteLine("$($script:Cyan)$($script:Bold)Choose download type$($script:Reset)`n$($script:Dim)Default recommendation: Video 1080p or Audio m4a.$($script:Reset)`n$($script:Dim)$(Truncate $Status $size.Width)$($script:Reset)`n"); [Console]::WriteLine("$($script:Dim)  $('Type'.PadRight($label))  $('Info'.PadRight($detail))  $('Size'.PadLeft($sizeWidth))$($script:Reset)")
    for($i=$start;$i -lt $end;$i++){ $item=$Items[$i];$style=if($i -eq $Selected){"$($script:Reset)$($script:Cyan)$($script:Bold)"}else{"$($script:Reset)$($script:Dim)"};$cursor=if($i -eq $Selected){'>'}else{' '};$key=if($item.Value.PSObject.Properties['Key']){$item.Value.Key}else{[string]$item.Value};$cell=if($Sizes.ContainsKey($key)){$Sizes[$key]}else{''};$leftText=(Truncate $item.Label $label).PadRight($label);$detailText=(Truncate $item.Detail $detail).PadRight($detail);$sizeText=(Truncate $cell $sizeWidth).PadLeft($sizeWidth);[Console]::WriteLine("$style$cursor $leftText  $detailText  $sizeText$($script:Reset)") }; $page=if($count -gt $max){"    $($start+1)-$end/$count"}else{''};[Console]::WriteLine("`n$($script:Dim)↑/↓ or j/k Select    Enter/→ OK    q/← Back    Esc Exit$page$($script:Reset)")
}
function Choose-Mode([string]$Url) {
    $items = @($script:Modes | ForEach-Object { [pscustomobject]@{Label=$_.Label;Detail=$_.Detail;Value=$_} }) + [pscustomobject]@{Label='Other formats';Detail='open every available format';Value='other-formats'}; $sizes=@{};$script:Modes|ForEach-Object{$sizes[$_.Key]='reading...'};$sizes['other-formats']='open';$status='Size column is reading in-place; you can select immediately.';$probe=Start-VideoProbe $Url;$info=$null;$error=$null;$selected=0
    while($true){if($probe -and $probe.Job.State -in @('Completed','Failed','Stopped')){try{$info=Finish-VideoProbe $probe;$probe=$null;$sizes=Get-QuickSizes $info;$sizes['other-formats']='open';$status='Sizes loaded. Other formats opens the full list.'}catch{$error=$_.Exception.Message;$probe=$null;$script:Modes|ForEach-Object{$sizes[$_.Key]='? MB'};$status='Could not read sizes; downloads still work.'}};Draw-DownloadTypeMenu $items $selected $sizes $status;$event=Read-NavKey $(if($probe){120}else{-1});if($null -eq $event){continue};if($event -eq 'up'){$selected=($selected-1+$items.Count)%$items.Count}elseif($event -eq 'down'){$selected=($selected+1)%$items.Count}elseif($event -in @('quit','left','exit')){Stop-VideoProbe $probe;Clear-Ui;return $null}elseif($event -in @('enter','right')){$choice=$items[$selected].Value;break}}
    if($choice -ne 'other-formats'){Stop-VideoProbe $probe;Clear-Ui;return $choice};if(-not $info){try{$info=if($probe){Finish-VideoProbe $probe 45}else{Get-VideoInfo $Url}}catch{$info=Get-VideoInfo $Url}};$other=Choose-OtherMode $info;if($other){return $other};return Choose-Mode $Url
}
function Choose-Extras($Mode) { if($Mode.Audio){$choices=@($script:NoExtras,$script:Cover,$script:CoverThumbnail);$sub='For audio, cover art is embedded into the mp3/m4a.'}else{$choices=@($script:NoExtras,$script:Thumbnail,$script:Subtitles,$script:ThumbnailSubtitles);$sub='CC is not hard-burned; players can show/hide captions.'};$item=Choose 'Extras' @($choices|ForEach-Object{[pscustomobject]@{Label=$_.Label;Detail=$_.Detail;Value=$_}}) $sub;if($item){return $item.Value};return $null }
function Draw-SaveLocationMenu($Folders, [int]$Selected) {
    $size=Get-TerminalSize;$count=@($Folders).Count+1;$label=[Math]::Min(28,[Math]::Max(16,[int]($size.Width/3)));$detail=[Math]::Max(12,$size.Width-$label-7);$max=[Math]::Max(4,$size.Height-$script:BrandRows-7)
    if($count -gt $max){$start=[Math]::Min([Math]::Max(0,$Selected-[int]($max/2)),$count-$max);$end=$start+$max}else{$start=0;$end=$count};Clear-Ui;Write-YeskoHeader 'sitting';[Console]::WriteLine("$($script:Cyan)$($script:Bold)Save location$($script:Reset)`n$($script:Dim)Saved folders are remembered for next time.$($script:Reset)`n")
    for($i=$start;$i -lt $end;$i++){ $style=if($i -eq $Selected){"$($script:Reset)$($script:Cyan)$($script:Bold)"}else{"$($script:Reset)$($script:Dim)"};$cursor=if($i -eq $Selected){'>'}else{' '};if($i -lt $Folders.Count){$path=$Folders[$i];$name=Split-Path $path -Leaf;if(-not $name){$name=$path}}else{$name='Add folder';$path='type path and save'};$left=(Truncate $name $label).PadRight($label);$right=Truncate $path $detail;[Console]::WriteLine("$style$cursor $left  $right$($script:Reset)") };$page=if($count -gt $max){"    $($start+1)-$end/$count"}else{''};[Console]::WriteLine("`n$($script:Dim)↑/↓ or j/k Select    Enter/→ OK    q/← Back    n new location    d delete from saved list    Esc Exit$page$($script:Reset)")
}
function Read-NewFolder {
    Clear-Ui;[Console]::WriteLine("$($script:Dim)Enter Submit   ← Back when empty   Esc Exit$($script:Reset)");$input=Read-LineNavigation 'Folder path'
    if($input.Action -eq 'exit'){$script:ExitRequested=$true;return $null};if($input.Action -ne 'submit' -or -not $input.Value.Trim()){return $null};return Get-NormalPath $input.Value
}
function Choose-Folder {
    $folders=@(Get-SavedFolders);$selected=0;$delete=$null
    while($true){$selected=[Math]::Max(0,[Math]::Min($selected,$folders.Count));if($delete){$size=Get-TerminalSize;Clear-Ui;[Console]::WriteLine("$($script:Yellow)$($script:Bold)Delete saved folder?$($script:Reset)`n$(Truncate $delete $size.Width)`n`n$($script:Dim)Enter/→ Delete    q/← Back    Esc Exit$($script:Reset)");$event=Read-NavKey;if($event -in @('enter','right')){$folders=@($folders|Where-Object{$_ -ne $delete});Save-SavedFolders $folders;$selected=[Math]::Min($selected,$folders.Count);$delete=$null}elseif($event -in @('quit','left','exit')){$delete=$null};continue};Draw-SaveLocationMenu $folders $selected;$event=Read-NavKey;if($event -eq 'up'){$selected=($selected-1+$folders.Count+1)%($folders.Count+1)}elseif($event -eq 'down'){$selected=($selected+1)%($folders.Count+1)}elseif($event -in @('enter','right')){if($selected -lt $folders.Count){Clear-Ui;return $folders[$selected]};$path=Read-NewFolder;if($path){$folders=@(Get-UniquePaths ($folders+$path));Save-SavedFolders $folders;$selected=[array]::IndexOf([array]$folders,$path)}}elseif($event -eq 'n'){$path=Read-NewFolder;if($path){$folders=@(Get-UniquePaths ($folders+$path));Save-SavedFolders $folders;$selected=[array]::IndexOf([array]$folders,$path)}}elseif($event -eq 'd' -and $selected -lt $folders.Count){$delete=$folders[$selected]}elseif($event -in @('quit','left','exit')){Clear-Ui;return $null}}
}
function Build-Command($Url,$Mode,$Extras,$Destination) { $playlist=if($Mode.Playlist){'--yes-playlist'}else{'--no-playlist'};return @('--ignore-config','--progress','--newline','--progress-delta','0.5','--progress-template','download:__YESKO_PROGRESS__|%(progress.status)s|%(progress._percent_str)s|%(progress._downloaded_bytes_str)s|%(progress._total_bytes_str)s|%(progress._speed_str)s|%(progress._eta_str)s','--progress-template','postprocess:__YESKO_POSTPROCESS__|%(progress.status)s|%(progress.postprocessor)s','--no-mtime','--windows-filenames','--trim-filenames','180','--retries','10','--fragment-retries','10','--concurrent-fragments','2',$playlist,'-P',$Destination,'-o',$script:OutputTemplate)+$Mode.Args+$Extras.Args+@($Url) }
function Show-Command($Args) { $parts=@($script:YtDlp)+@(Get-YtdlpPrefix)+$Args|ForEach-Object{if($_ -match '[\s"]'){ '"' + $_.Replace('"','\"') + '"' }else{$_}};[Console]::WriteLine(($parts -join ' ')) }
function Confirm-Download($Url,$Mode,$Extras,$Destination,$Command) { while($true){$item=Choose 'Ready' @([pscustomobject]@{Label='Start download';Detail=(Truncate $Url 54);Value='start'},[pscustomobject]@{Label='Show command';Detail='print exact yt-dlp command';Value='show'},[pscustomobject]@{Label='Back';Detail='cancel';Value='back'}) "$($Mode.Label) + $($Extras.Label)  →  $Destination";if(-not $item -or $item.Value -eq 'back'){return $false};if($item.Value -eq 'start'){return $true};Show-Command $Command;Wait-Navigation "`n$($script:Dim)Enter/→ Continue   ←/q Back   Esc Exit$($script:Reset)"|Out-Null} }
function Progress-Field([string]$Value, [string]$Fallback = '--') { $clean = One-Line ($Value -replace "$([char]27)\[[0-?]*[ -/]*[@-~]", ''); if ($clean -in @('', 'NA', 'None', 'Unknown')) { return $Fallback }; return $clean }
function Parse-ProgressPercent([string]$Value) { $match = [regex]::Match($Value, '\d+(?:\.\d+)?'); if (-not $match.Success) { return $null }; return [Math]::Min(100, [Math]::Max(0, [double]$match.Value)) }
function Update-DownloadProgress($Progress, [string]$Output) {
    $line = One-Line ($Output -replace "$([char]27)\[[0-?]*[ -/]*[@-~]", ''); if (-not $line) { return $false }
    if ($line.StartsWith('__YESKO_PROGRESS__|')) { $fields = $line.Substring(19).Split('|', 6); if ($fields.Count -ne 6) { return $false }; $Progress.Percent=Parse-ProgressPercent $fields[1];$Progress.Transferred=Progress-Field $fields[2];$Progress.Total=Progress-Field $fields[3];$Progress.Speed=Progress-Field $fields[4];$Progress.Eta=Progress-Field $fields[5];if((Progress-Field $fields[0]).ToLower() -eq 'finished'){$Progress.Stage='FINALIZING';$Progress.Detail='Download complete. Finalizing media...'}else{$Progress.Stage='DOWNLOADING';$Progress.Detail='Receiving media data...'};return $true }
    if ($line.StartsWith('__YESKO_POSTPROCESS__|')) { $fields=$line.Substring(22).Split('|',2);if($fields.Count -ne 2){return $false};$Progress.Stage='FINALIZING';$Progress.Percent=100;$Progress.Detail="$(Progress-Field $fields[1]): $(Progress-Field $fields[0])";return $true }
    if ($line.StartsWith('ERROR:')) { $Progress.Stage='FAILED';$Progress.Detail=Truncate $line 88;return $true }
    if ($line.StartsWith('[Merger]') -or $line.StartsWith('[ExtractAudio]') -or $line.StartsWith('[Video')) { $Progress.Stage='FINALIZING';$Progress.Percent=100;$Progress.Detail=Truncate $line 88;return $true }
    if ($line.StartsWith('WARNING:')) { $Progress.Detail=Truncate $line 88;return $true };return $false
}
function Get-ProgressPose([string]$Stage) { switch($Stage){'PREPARING'{'question'};'DOWNLOADING'{'wave'};'FINALIZING'{'sitting'};'DONE'{'celebrate'};'FAILED'{'cry'};default{'side'}} }
function Get-ProgressColor([string]$Stage) { switch($Stage){'PREPARING'{$script:Yellow};'DOWNLOADING'{$script:Cyan};'FINALIZING'{$script:Yellow};'DONE'{$script:Green};'FAILED'{$script:Red};default{$script:Cyan}} }
function Get-ProgressBar($Percent, [int]$Width = 28) { if ($null -eq $Percent) { return '[' + ('?' * $Width) + ']' };$filled=[Math]::Round($Width*[double]$Percent/100);return '['+('#' * $filled)+('-' * ($Width-$filled))+']' }
function Draw-DownloadProgress($Progress, [bool]$Paused = $false) {
    $color=Get-ProgressColor $Progress.Stage;$percent=if($null -eq $Progress.Percent){'--.-%'}else{('{0,5:N1}%' -f [double]$Progress.Percent)};$metrics=@();if($Progress.Transferred -ne '--'){$metrics+=$Progress.Transferred};if($Progress.Total -ne '--'){$metrics+="/ $($Progress.Total)"};if($Progress.Speed -ne '--'){$metrics+=$Progress.Speed};if($Progress.Eta -ne '--' -and $Progress.Stage -eq 'DOWNLOADING'){$metrics+="ETA $($Progress.Eta)"};$metricsText=if($metrics.Count){$metrics -join '   '}else{'Waiting for download progress...'};$footer=if($Paused){'Enter/← Close   Esc Exit'}else{'Ctrl+C Cancel'}
    Clear-Ui;Write-YeskoHeader (Get-ProgressPose $Progress.Stage);[Console]::WriteLine("  $color$($script:Bold)$($Progress.Stage.Replace('_',' '))$($script:Reset)");[Console]::WriteLine("  $color$(Get-ProgressBar $Progress.Percent) $($script:Bold)$percent$($script:Reset)");[Console]::WriteLine("  $($script:Dim)$metricsText$($script:Reset)");[Console]::WriteLine("  $($script:Dim)$($Progress.Detail)$($script:Reset)`n  $($script:Dim)$footer$($script:Reset)")
    $size=Get-TerminalSize;$column=$script:PetLeft+$script:PetWidth+4;if($size.Width -ge $column+12){$values=@("$color$($script:Bold)$percent$($script:Reset)","$($script:Dim)$($Progress.Stage)$($script:Reset)",$(if($Progress.Speed -ne '--'){"$($script:Green)$($Progress.Speed)$($script:Reset)"}else{''}),$(if($Progress.Eta -ne '--'){"$($script:Dim)ETA $($Progress.Eta)$($script:Reset)"}else{''}));for($i=0;$i -lt $values.Count;$i++){[Console]::Write("$($script:Esc)[$($i+3);${column}H$($values[$i])")};[Console]::Write("$($script:Esc)[$($script:BrandRows+8);1H")}
}
function Convert-ToProcessArgument([string]$Argument) { if ($Argument -notmatch '[\s"]') { return $Argument }; return '"' + $Argument.Replace('"', '\"') + '"' }
function Execute-Download($Mode,$Extras,$Destination,$Command,[bool]$PauseAfter=$true) {
    $progress=[pscustomobject]@{Stage='PREPARING';Percent=$null;Transferred='--';Total='--';Speed='--';Eta='--';Detail="$($Mode.Label) + $($Extras.Label) -> $Destination"}
    $queue=New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]';$info=New-Object Diagnostics.ProcessStartInfo;$info.FileName=$script:YtDlp;$info.UseShellExecute=$false;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.CreateNoWindow=$true
    $allArgs=@((Get-YtdlpPrefix))+$Command;$info.Arguments=(($allArgs|ForEach-Object{Convert-ToProcessArgument ([string]$_)}) -join ' ')
    $process=New-Object Diagnostics.Process;$process.StartInfo=$info;$handler=[Diagnostics.DataReceivedEventHandler]{param($sender,$event);if($event.Data){$queue.Enqueue($event.Data)}}
    try {$process.add_OutputDataReceived($handler);$process.add_ErrorDataReceived($handler);if(-not $process.Start()){throw 'Could not start yt-dlp.'};$process.BeginOutputReadLine();$process.BeginErrorReadLine();$dirty=$true;while(-not $process.HasExited -or -not $queue.IsEmpty){$line='';while($queue.TryDequeue([ref]$line)){if(Update-DownloadProgress $progress $line){$dirty=$true}};if($dirty){Draw-DownloadProgress $progress;$dirty=$false};Start-Sleep -Milliseconds 80};$process.WaitForExit();$code=$process.ExitCode} finally {$process.Dispose()}
    if($code -eq 0){$progress.Stage='DONE';$progress.Percent=100;$progress.Detail="Saved to $Destination"}else{$progress.Stage='FAILED';$progress.Detail="yt-dlp exited with $code"};Draw-DownloadProgress $progress $PauseAfter;if($PauseAfter){Wait-Navigation ''|Out-Null};return $code
}
function Run-Download($Url,$Mode,$Extras,$Destination,[bool]$AssumeYes=$false) { New-Item -ItemType Directory -Force -Path $Destination | Out-Null;$command=Build-Command $Url $Mode $Extras $Destination;if(-not $AssumeYes -and -not (Confirm-Download $Url $Mode $Extras $Destination $command)){return 130};return Execute-Download $Mode $Extras $Destination $command (-not $AssumeYes) }
function Start-Interactive { while($true){$url=Prompt-Url;if(-not $url){return 130};while($true){$mode=Choose-Mode $url;if(-not $mode){break};while($true){$extra=Choose-Extras $mode;if(-not $extra){break};$destination=Choose-Folder;if(-not $destination){continue};return Run-Download $url $mode $extra $destination}}} }

function Get-CliOptions($Args) { $o=@{Url=$null;Output=$null;Mode=$null;Formats=$false;Advanced=$false;Audio=$false;Mp3=$false;Extras=$null;Thumbnail=$false;Subs=$false;Cover=$false;Yes=$false;Check=$false;SelfTest=$false};for($i=0;$i -lt $Args.Count;$i++){$a=$Args[$i];switch($a){'-o'{'Output'|Out-Null;$i++;$o.Output=$Args[$i]};'--output'{$i++;$o.Output=$Args[$i]};'--mode'{$i++;$o.Mode=$Args[$i]};'--formats'{$o.Formats=$true};'--advanced'{$o.Advanced=$true};'--audio'{$o.Audio=$true};'--mp3'{$o.Mp3=$true};'--extras'{$i++;$o.Extras=$Args[$i]};'--thumbnail'{$o.Thumbnail=$true};'--subs'{$o.Subs=$true};'--cover'{$o.Cover=$true};'--yes'{$o.Yes=$true};'-y'{$o.Yes=$true};'--check'{$o.Check=$true};'--self-test'{$o.SelfTest=$true};default{if($a.StartsWith('-')){throw "Unknown option: $a"};if($o.Url){throw 'Only one URL is allowed.'};$o.Url=$a}}};return $o }
function Get-CliExtras($Options,$Mode) { if($Options.Extras){$e=Find-Extras $Options.Extras;if($Mode.Audio -and $e.Key -in @('subs','thumbnail-subs')){throw 'Subtitle extras are only for video modes.'};if(-not $Mode.Audio -and $e.Key -in @('cover','cover-thumbnail')){throw 'Cover extras are only for audio modes.'};return $e};if($Mode.Audio){if($Options.Subs){throw '--subs is only for video modes.'};if($Options.Cover -or $Options.Thumbnail){return $(if($Options.Thumbnail){$script:CoverThumbnail}else{$script:Cover})};return $script:NoExtras};if($Options.Cover){throw '--cover is only for audio modes.'};if($Options.Thumbnail -and $Options.Subs){return $script:ThumbnailSubtitles};if($Options.Thumbnail){return $script:Thumbnail};if($Options.Subs){return $script:Subtitles};return $script:NoExtras }
function Run-Check { [Console]::WriteLine('yt downloader check');[Console]::WriteLine("PowerShell: $($PSVersionTable.PSVersion)");[Console]::WriteLine("yt-dlp: $((& $script:YtDlp '--version' | Select-Object -First 1))");[Console]::WriteLine("ffmpeg: $((& (Join-Path $script:FfmpegDir 'ffmpeg.exe') '-version' | Select-Object -First 1))");[Console]::WriteLine("$($script:Green)dependencies: ok$($script:Reset)");[Console]::WriteLine("default folder: $(Join-Path $env:USERPROFILE 'Downloads\YouTube')");return 0 }
function Run-SelfTest {
    if(-not (Test-Url 'https://www.youtube.com/watch?v=dQw4w9WgXcQ')){throw 'URL test failed'};if(Test-Url 'youtube.com/watch'){throw 'URL rejection test failed'};if((Truncate 'abcdef' 4) -ne 'a...'){throw 'truncate test failed'};if((Format-Mb 12300000) -notmatch '12[\.,]3 MB'){throw 'size test failed'}
    $command=Build-Command 'https://example.com/video' (Find-Mode 'video-720') $script:ThumbnailSubtitles 'C:\temp';if($command -notcontains '--ignore-config' -or $command -notcontains '--newline' -or $command -notcontains '--progress-template' -or $command -notcontains '--no-playlist' -or $command -notcontains '--write-thumbnail' -or $command -notcontains '--write-subs' -or $command -notcontains '--embed-subs' -or -not ($command -join ' ').Contains('__YESKO_PROGRESS__|')){throw 'video command test failed'}
    $playlist=Build-Command 'https://example.com/playlist' (Find-Mode 'playlist') $script:NoExtras 'C:\temp';if($playlist -notcontains '--yes-playlist'){throw 'playlist command test failed'};$audio=Build-Command 'https://example.com/audio' (Find-Mode 'audio-mp3') $script:CoverThumbnail 'C:\temp';if($audio -notcontains '--embed-thumbnail' -or $audio -notcontains '--embed-metadata'){throw 'audio command test failed'}
    $progress=[pscustomobject]@{Stage='PREPARING';Percent=$null;Transferred='--';Total='--';Speed='--';Eta='--';Detail='Starting yt-dlp...'};if(-not(Update-DownloadProgress $progress '__YESKO_PROGRESS__|downloading| 42.5%|12.4MiB|29.2MiB|3.8MiB/s|00:04') -or $progress.Stage -ne 'DOWNLOADING' -or $progress.Percent -ne 42.5 -or $progress.Transferred -ne '12.4MiB' -or $progress.Total -ne '29.2MiB' -or $progress.Speed -ne '3.8MiB/s' -or $progress.Eta -ne '00:04'){throw 'progress parser test failed'};if(-not(Update-DownloadProgress $progress '__YESKO_POSTPROCESS__|started|Merger') -or $progress.Stage -ne 'FINALIZING' -or $progress.Percent -ne 100 -or $progress.Detail -notmatch 'Merger'){throw 'postprocess parser test failed'}
    $info=[pscustomobject]@{title='Test video';duration=100;formats=@([pscustomobject]@{format_id='140';ext='m4a';acodec='mp4a.40.2';vcodec='none';abr=128;filesize=5000000},[pscustomobject]@{format_id='137';ext='mp4';acodec='none';vcodec='avc1';height=1080;fps=30;tbr=2400;filesize=80000000},[pscustomobject]@{format_id='22';ext='mp4';acodec='mp4a.40.2';vcodec='avc1';height=720;fps=30;tbr=1200;filesize=45000000})};$other=@(Build-OtherModes $info);if(-not @($other|Where-Object{$_.Label -match '^Video 1080p' -and $_.Detail -match '85[\.,]0 MB'}).Count){throw 'other formats test failed'};if(-not @($other|Where-Object{$_.Audio}).Count){throw 'other audio test failed'};$sizes=Get-QuickSizes $info;if($sizes['video-1080'] -notmatch '85[\.,]0 MB' -or $sizes['audio-mp3'] -notmatch '^~4[\.,]0 MB'){throw 'size map test failed'}
    [Console]::WriteLine('PASS');return 0
}
function Main {
    $raw = $env:YTD_CMD_ARGS_JSON; $cli=@(); if($raw){$parsed=ConvertFrom-Json $raw;if($parsed -is [array]){$cli=@($parsed)}elseif($null -ne $parsed){$cli=@($parsed)}};$options=Get-CliOptions $cli
    if($options.SelfTest){return Run-SelfTest};if($options.Check){return Run-Check};if($options.Url){if(-not(Test-Url $options.Url)){throw 'URL must start with http:// or https://'};if($options.Formats -or $options.Advanced){if([Console]::IsInputRedirected){throw '--formats requires an interactive terminal.'};$mode=Choose-OtherMode (Get-VideoInfo $options.Url);if(-not $mode){return 130}}elseif($options.Mp3){$mode=Find-Mode 'audio-mp3'}elseif($options.Audio){$mode=Find-Mode 'audio-m4a'}else{$mode=Find-Mode $(if($options.Mode){$options.Mode}else{'video-1080'})};$extras=Get-CliExtras $options $mode;$dest=if($options.Output){Get-NormalPath $options.Output}else{Join-Path $env:USERPROFILE 'Downloads\YouTube'};return Run-Download $options.Url $mode $extras $dest $options.Yes};return Start-Interactive
}
try {
    $forwarded = @(); if ($env:YTD_CMD_ARGS_JSON) { $decoded = ConvertFrom-Json $env:YTD_CMD_ARGS_JSON; if ($decoded -is [array]) { $forwarded = @($decoded) } elseif ($null -ne $decoded) { $forwarded = @($decoded) } }
    Install-YtdCommand
    if ($forwarded -contains '--self-test') { $exitCode = Run-SelfTest } else { Initialize-Dependencies; $exitCode=Main }
    exit $exitCode
}
catch { [Console]::WriteLine("$($script:Red)Error:$($script:Reset) $($_.Exception.Message)"); exit 1 }
