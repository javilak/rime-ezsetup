[CmdletBinding()]
param(
    [string]$UserDir = (Join-Path $env:APPDATA 'Rime'),
    [string]$WeaselDir = '',
    [switch]$NoWanxiang,
    [switch]$NoCloud,
    [switch]$NoScheduledTasks
)
$ErrorActionPreference = 'Continue'
$checks = @()
function Check([string]$Name, [bool]$Passed, [string]$Detail = '') {
    $status = if ($Passed) { 'PASS' } else { 'FAIL' }
    $script:checks += [pscustomobject]@{ Status = $status; Check = $Name; Detail = $Detail }
    Write-Host "[$status] $Name$(if ($Detail) { ': ' + $Detail })"
}
$weaselCandidates = @($WeaselDir, (Join-Path ${env:ProgramFiles} 'Rime\weasel-0.18.0'), (Join-Path ${env:ProgramFiles} 'Rime\weasel'), (Join-Path ${env:ProgramFiles(x86)} 'Rime\weasel-0.18.0'), (Join-Path ${env:ProgramFiles(x86)} 'Rime\weasel')) | Where-Object { $_ }
$weasel = $weaselCandidates | Where-Object { Test-Path (Join-Path $_ 'WeaselServer.exe') } | Select-Object -First 1
Check 'WeaselServer.exe' ($null -ne $weasel)
Check 'Rime 用户目录' (Test-Path $UserDir) $UserDir
Check '雾凇方案文件' (Test-Path (Join-Path $UserDir 'rime_ice.schema.yaml'))

$versionsPath = Join-Path $UserDir 'rime-ezsetup.versions.json'
$versionsExists = Test-Path $versionsPath
Check '上游版本清单' $versionsExists
if ($versionsExists) {
    $versions = Get-Content $versionsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $repoVersions = Get-Content (Join-Path $PSScriptRoot '..\versions.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Check '雾凇拼音固定 commit' ($versions.rime_ice.commit -eq $repoVersions.rime_ice.commit)
}
Check '简体开关与搜狗云开关' ((Get-Content (Join-Path $UserDir 'rime_ice.custom.yaml') -Raw) -match 'cloud_prediction')

$modelPath = Join-Path $UserDir 'wanxiang-lts-zh-hans.gram'
$modelExists = Test-Path $modelPath
if (-not $NoWanxiang) {
    Check '万象模型' $modelExists
    if ($modelExists) {
        $modelHash = (Get-FileHash $modelPath -Algorithm SHA256).Hash.ToLowerInvariant()
        Check '万象模型 SHA-256' ($modelHash -eq 'f524299e34277883f36068ec2cd036bac91d16656c39f66279c91408aa0a742b') $modelHash
    }
}
if (-not $NoCloud) {
    $workerPath = Join-Path $UserDir 'wenyun_worker.py'
    Check '搜狗后台脚本' (Test-Path $workerPath)
    if (-not $NoScheduledTasks) {
        Check '搜狗后台任务' ($null -ne (Get-ScheduledTask -TaskName 'RimeWenyunWorker' -ErrorAction SilentlyContinue))
    }
}
if ($weasel) { Check 'WeaselDeployer.exe' (Test-Path (Join-Path $weasel 'WeaselDeployer.exe')) }
$failed = @($checks | Where-Object Status -eq 'FAIL').Count
if ($failed) { exit 1 }
