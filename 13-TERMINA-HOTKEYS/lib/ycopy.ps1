#requires -Version 5.1
<#
Copy every completed command's text output to the Windows clipboard.

This script is started by bin\ycopy.cmd. Stop automatic copying in the
active child shell with ycopy-off, or type exit to return to the parent shell.

The command line is executed in the current PowerShell scope, so `cd`,
variables, functions, aliases, and other ordinary shell state still persist.
Interactive/full-screen programs such as ssh, vim, fzf, and less should be
run after `ycopy-off`, because redirecting their output would change their
terminal behavior.
#>
[CmdletBinding()]
param()

if ($env:OS -ne 'Windows_NT' -or $Host.Name -ne 'ConsoleHost') {
    throw 'Run this script inside a Windows PowerShell terminal.'
}
if (Get-Variable -Name YeskoAutoCopyReadLine -Scope Global -ErrorAction SilentlyContinue) {
    Write-Host 'YCOPY is already on. Run ycopy-off to stop it.'
    return
}
if (-not (Get-Command PSConsoleHostReadLine -ErrorAction SilentlyContinue)) {
    Import-Module PSReadLine -ErrorAction Stop
}

$global:YeskoAutoCopyReadLine = (Get-Command PSConsoleHostReadLine -CommandType Function).ScriptBlock

function global:PSConsoleHostReadLine {
    $line = & $global:YeskoAutoCopyReadLine
    if ([string]::IsNullOrWhiteSpace($line)) {
        return $line
    }

    # Dot-source the typed command so its shell state stays in this session.
    # `*>&1` captures output, warning, verbose, debug, information, and error
    # streams. Tee-Object sends the same objects to Out-Host and keeps text for
    # the clipboard.
    @(
        '$__yeskoCopyItems = @()'
        '. {'
        $line
        '} *>&1 | Tee-Object -Variable __yeskoCopyItems | Out-Host'
        '$__yeskoLastExitCode = $global:LASTEXITCODE'
        '$__yeskoCopyText = $__yeskoCopyItems | Out-String -Width 4096'
        'if (-not [string]::IsNullOrWhiteSpace($__yeskoCopyText)) {'
        '    Set-Clipboard -Value $__yeskoCopyText'
        '}'
        '$global:LASTEXITCODE = $__yeskoLastExitCode'
        'Remove-Variable __yeskoCopyItems, __yeskoCopyText, __yeskoLastExitCode -ErrorAction SilentlyContinue'
    ) -join [Environment]::NewLine
}

function global:ycopy-off {
    Set-Item -LiteralPath Function:\global:PSConsoleHostReadLine -Value $global:YeskoAutoCopyReadLine
    Remove-Variable -Name YeskoAutoCopyReadLine -Scope Global
    Remove-Item -LiteralPath Function:\global:ycopy-off
    Write-Host 'YCOPY: OFF'
}

Write-Host 'YCOPY: ON - command output -> clipboard. Stop: ycopy-off' -ForegroundColor Green
