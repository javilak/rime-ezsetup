[CmdletBinding()]
param(
    [string]$UserDir = (Join-Path $env:APPDATA 'Rime'),
    [string]$WeaselDir,
    [switch]$DictionariesOnly,
    [switch]$EnableWeekly,
    [switch]$DisableWeekly,
    [switch]$Restore,
    [string]$RestoreBackup,
    [switch]$NoCloud,
    [switch]$NoWanxiang,
    [switch]$NoScheduledTasks
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$UserDir = [IO.Path]::GetFullPath($UserDir).TrimEnd('\')
. "$PSScriptRoot\common.ps1"
. "$PSScriptRoot\package.ps1"

if ($Restore -or $RestoreBackup) {
    if (!$RestoreBackup) {
        $backups = @(Get-ChildItem -LiteralPath (Split-Path $UserDir) -Directory -Filter 'Rime-backup-*' |
            Sort-Object Name -Descending)
        if (!$backups.Count) { throw '找不到备份目录。' }
        for ($i=0; $i -lt $backups.Count; $i++) { Write-Host ($i+1) $backups[$i].FullName }
        $choice = Read-Host '选择要恢复的备份编号，回车取消'
        if (!$choice) { return }
        if ($choice -notmatch '^[1-9][0-9]*$' -or [int]$choice -gt $backups.Count) { throw '编号无效' }
        $RestoreBackup = $backups[[int]$choice-1].FullName
    }
    & "$PSScriptRoot\install.ps1" -RestoreBackup $RestoreBackup -UserDir $UserDir -WeaselDir $WeaselDir
    return
}

$weekly = 'RimeEZSetupWeekly'
if ($EnableWeekly -or $DisableWeekly) {
    $existing = Get-ScheduledTask -TaskPath '\' -TaskName $weekly -ErrorAction SilentlyContinue
    if ($existing -and !$existing.Actions.Arguments.Contains('"' + $PSCommandPath + '"')) {
        throw '已有同名任务，请先从原安装包目录取消周更。'
    }
    if ($DisableWeekly) {
        if ($existing) { Unregister-ScheduledTask -TaskPath '\' -TaskName $weekly -Confirm:$false }
        Write-Host '已关闭词库周更。'
        return
    }
    $weasel = Find-WeaselDir
    $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -DictionariesOnly -UserDir "{1}" -WeaselDir "{2}"' -f $PSCommandPath,$UserDir,$weasel
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arguments
    $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At '12:00'
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskPath '\' -TaskName $weekly -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
    Write-Host '已启用每周日 12:00 词库更新。请保留当前安装包目录。'
    return
}

$installed = Join-Path $UserDir 'rime-ezsetup.versions.json'
if (!(Test-Path -LiteralPath $installed)) { throw '未检测到已安装的版本清单，请先运行 install.cmd。' }
$api = 'https://api.github.com/repos'
try {
    $latest = (Invoke-RestMethod "$api/rime/weasel/releases/latest" -TimeoutSec 10).tag_name.TrimStart('v')
    $info = (Get-Item -LiteralPath (Join-Path (Find-WeaselDir) 'WeaselServer.exe')).VersionInfo
    $current = [version]::new($info.FileMajorPart, $info.FileMinorPart, $info.FileBuildPart, $info.FilePrivatePart)
    if ($current -and [version]$latest -gt $current) { Write-Host "小狼毫有新版本 $latest，请按需手动升级。" }
} catch { Write-Warning '未能检查小狼毫版本。' }
try {
    $release = Invoke-RestMethod "$api/javilak/rime-ezsetup/releases/latest" -TimeoutSec 30
} catch {
    throw "无法获取稳定版，请确认网络以及项目已有正式 Release。$_"
}
$name = 'rime-ezsetup-windows-fuji.zip'
$asset = @($release.assets | Where-Object name -eq $name)
if ($asset.Count -ne 1 -or $asset[0].digest -notmatch '^sha256:[a-f0-9]{64}$') { throw '稳定包缺失或没有有效的 SHA-256 摘要。' }
$folder = Join-Path ([IO.Path]::GetTempPath()) ('ez-update-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $folder | Out-Null
try {
    Get-CheckedFile $asset[0].browser_download_url "$folder\$name" $asset[0].digest.Substring(7)
    Expand-Archive -LiteralPath "$folder\$name" -DestinationPath $folder
    $root = Join-Path $folder 'rime-ezsetup-windows-fuji'
    if ($DictionariesOnly) {
        & "$PSScriptRoot\install.ps1" -DictionaryManifest "$root\versions.json" -UserDir $UserDir -WeaselDir $WeaselDir
    } else {
        $options = Get-InstallOptions
        foreach ($key in 'NoCloud','NoWanxiang','NoScheduledTasks') {
            if ($PSBoundParameters.ContainsKey($key)) { $options[$key] = $PSBoundParameters[$key] }
        }
        & "$root\scripts\install.ps1" -UserDir $UserDir -WeaselDir $WeaselDir @options
    }
} finally {
    Remove-Item -LiteralPath $folder -Recurse -Force
}
