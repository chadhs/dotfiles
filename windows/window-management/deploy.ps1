#Requires -Version 7.0
[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $InstallDir = 'C:\tools\AutoHotkey',
    [string] $StartupDir = [Environment]::GetFolderPath('Startup'),
    [string] $ArchivePath,
    [switch] $Uninstall,
    [switch] $NoLaunch
)

$ErrorActionPreference = 'Stop'

$ahkVersion = '2.0.32'
$ahkUrl = "https://github.com/AutoHotkey/AutoHotkey/releases/download/v$ahkVersion/AutoHotkey_$ahkVersion.zip"
$ahkSha256 = '384A4C125E8D7B5B77DDBD5A593EC761D3E9E96E97A95931CF56E9A077FDA114'

$scriptPath = Join-Path $PSScriptRoot 'moom.ahk'
if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
    throw "Missing script: $scriptPath"
}

$exePath = Join-Path $InstallDir 'AutoHotkey64.exe'
$shortcutPath = Join-Path $StartupDir 'MoomWindowManagement.lnk'
$shortcutArgs = "`"$scriptPath`""

function Stop-MoomScript {
    $procs = Get-CimInstance Win32_Process -Filter "Name like 'AutoHotkey%'" | Where-Object {
        $_.CommandLine -and $_.CommandLine.IndexOf($scriptPath, [StringComparison]::OrdinalIgnoreCase) -ge 0
    }
    foreach ($proc in $procs) {
        if ($PSCmdlet.ShouldProcess("PID $($proc.ProcessId)", 'Stop running moom.ahk')) {
            Stop-Process -Id $proc.ProcessId -ErrorAction SilentlyContinue
            Write-Host "STOP  moom.ahk (PID $($proc.ProcessId))"
        }
    }
}

if ($Uninstall) {
    Stop-MoomScript
    if (Test-Path -LiteralPath $shortcutPath -PathType Leaf) {
        if ($PSCmdlet.ShouldProcess($shortcutPath, 'Remove Startup shortcut')) {
            Remove-Item -LiteralPath $shortcutPath
            Write-Host "REMOVED $shortcutPath"
        }
    } else {
        Write-Host "OK    Startup shortcut already absent"
    }
    return
}

if (Test-Path -LiteralPath $exePath -PathType Leaf) {
    Write-Host "OK    $exePath"
} else {
    if ($PSCmdlet.ShouldProcess($InstallDir, "Install portable AutoHotkey v$ahkVersion")) {
        $downloadPath = $null
        try {
            $zipPath = $ArchivePath
            if ($zipPath) {
                if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) {
                    throw "Archive not found: $zipPath"
                }
            } else {
                $downloadPath = Join-Path ([IO.Path]::GetTempPath()) "AutoHotkey_$ahkVersion-$([guid]::NewGuid().ToString('N')).zip"
                Invoke-WebRequest -Uri $ahkUrl -OutFile $downloadPath
                $zipPath = $downloadPath
            }
            $actualHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
            if ($actualHash -ne $ahkSha256) {
                throw "AutoHotkey archive SHA-256 mismatch: expected $ahkSha256, got $actualHash"
            }
            New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
            Expand-Archive -LiteralPath $zipPath -DestinationPath $InstallDir -Force
            if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
                throw "Expected executable not found after extract: $exePath"
            }
            Write-Host "READY $exePath"
        } finally {
            if ($downloadPath -and (Test-Path -LiteralPath $downloadPath)) {
                Remove-Item -LiteralPath $downloadPath -ErrorAction SilentlyContinue
            }
        }
    }
}

$needsShortcut = $true
if (Test-Path -LiteralPath $shortcutPath -PathType Leaf) {
    $shell = New-Object -ComObject WScript.Shell
    $existing = $shell.CreateShortcut($shortcutPath)
    if ($existing.TargetPath -ieq $exePath -and $existing.Arguments -ceq $shortcutArgs -and $existing.WorkingDirectory -ieq $PSScriptRoot) {
        $needsShortcut = $false
        Write-Host "OK    $shortcutPath"
    }
}

if ($needsShortcut) {
    if ($PSCmdlet.ShouldProcess($shortcutPath, "Create Startup shortcut for moom.ahk")) {
        if (-not (Test-Path -LiteralPath $StartupDir)) {
            New-Item -ItemType Directory -Path $StartupDir -Force | Out-Null
        }
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($shortcutPath)
        $shortcut.TargetPath = $exePath
        $shortcut.Arguments = $shortcutArgs
        $shortcut.WorkingDirectory = $PSScriptRoot
        $shortcut.Description = 'Moom window-management shortcuts'
        $shortcut.Save()
        Write-Host "READY $shortcutPath"
    }
}

if (-not $NoLaunch) {
    if ($PSCmdlet.ShouldProcess($scriptPath, "Start moom.ahk with $exePath")) {
        Start-Process -FilePath $exePath -ArgumentList @($scriptPath) -WorkingDirectory $PSScriptRoot
        Write-Host "START $scriptPath"
    }
}
