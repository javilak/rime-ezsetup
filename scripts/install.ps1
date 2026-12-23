[CmdletBinding()]
param(
    [string]$UserDir = (Join-Path $env:APPDATA 'Rime'),
    [string]$WeaselDir = '',
    [switch]$NoCloud,
    [switch]$NoWanxiang,
    [switch]$NoScheduledTasks,
    [string]$RestoreBackup = ''
)

$ErrorActionPreference = 'Stop'
$packageRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$versionManifest = Get-Content (Join-Path $packageRoot 'versions.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$upstreamCommit = $versionManifest.rime_ice.commit
$modelSha256 = $versionManifest.wanxiang.sha256
$modelUrl = "https://github.com/amzxyz/rime-wanxiang-data/releases/download/$($versionManifest.wanxiang.release)/$($versionManifest.wanxiang.file)"
$upstreamArchiveUrl = $versionManifest.rime_ice.archive

function Find-WeaselDir {
    param([string]$Override)
    if ($Override -and (Test-Path (Join-Path $Override 'WeaselDeployer.exe'))) { return (Resolve-Path $Override).Path }
    $candidates = @(
        (Join-Path ${env:ProgramFiles} 'Rime\weasel-0.18.0'),
        (Join-Path ${env:ProgramFiles} 'Rime\weasel'),
        (Join-Path ${env:ProgramFiles(x86)} 'Rime\weasel-0.18.0'),
        (Join-Path ${env:ProgramFiles(x86)} 'Rime\weasel')
    ) | Where-Object { $_ -and (Test-Path (Join-Path $_ 'WeaselDeployer.exe')) }
    if ($candidates.Count -eq 0) { throw '找不到 WeaselDeployer.exe，请用 -WeaselDir 指定小狼毫安装目录。' }
    return (Resolve-Path $candidates[0]).Path
}

function Install-UpstreamRimeIce {
    param([string]$DestinationRoot)
    $temporaryRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('rime-ezsetup-' + [guid]::NewGuid())
    $archivePath = Join-Path $temporaryRoot 'rime-ice.zip'
    $extractRoot = Join-Path $temporaryRoot 'extract'
    New-Item -ItemType Directory -Path $temporaryRoot, $extractRoot -Force | Out-Null
    try {
        Invoke-WebRequest -Uri $upstreamArchiveUrl -OutFile $archivePath
        Expand-Archive -Path $archivePath -DestinationPath $extractRoot -Force
        $sourceRoot = Get-ChildItem $extractRoot -Directory | Select-Object -First 1
        if (-not $sourceRoot) { throw '无法找到雾凇拼音压缩包目录。' }
        $files = @(
            'rime_ice.schema.yaml', 'rime_ice.dict.yaml', 'melt_eng.schema.yaml', 'melt_eng.dict.yaml',
            'radical_pinyin.schema.yaml', 'radical_pinyin.dict.yaml', 'symbols_v.yaml', 'symbols_caps_v.yaml',
            'custom_phrase.txt'
        )
        Copy-Item (Join-Path $sourceRoot.FullName 'LICENSE') (Join-Path $DestinationRoot 'rime-ice.LICENSE') -Force
        foreach ($relative in $files) {
            $source = Join-Path $sourceRoot.FullName $relative
            if (-not (Test-Path $source)) { throw "固定版本雾凇拼音缺少文件: $relative" }
            Copy-Item $source (Join-Path $DestinationRoot $relative) -Force
        }
        foreach ($directory in @('cn_dicts', 'en_dicts', 'opencc', 'lua')) {
            $source = Join-Path $sourceRoot.FullName $directory
            if (-not (Test-Path $source)) { throw "固定版本雾凇拼音缺少目录: $directory" }
            Copy-Item $source (Join-Path $DestinationRoot $directory) -Recurse -Force
        }
    } finally {
        if (Test-Path $temporaryRoot) { Remove-Item $temporaryRoot -Recurse -Force }
    }
}

function Copy-CustomFiles {
    param([string]$DestinationRoot)
    foreach ($relative in @('default.custom.yaml', 'rime_ice.custom.yaml', 'weasel.custom.yaml')) {
        Copy-Item (Join-Path $packageRoot $relative) (Join-Path $DestinationRoot $relative) -Force
    }
    New-Item -ItemType Directory -Path (Join-Path $DestinationRoot 'lua\wenyun') -Force | Out-Null
    Copy-Item (Join-Path $packageRoot 'lua\wenyun.lua') (Join-Path $DestinationRoot 'lua\wenyun.lua') -Force
    Copy-Item (Join-Path $packageRoot 'lua\wenyun\json.lua') (Join-Path $DestinationRoot 'lua\wenyun\json.lua') -Force
}

function Find-Python {
    $command = Get-Command py -ErrorAction SilentlyContinue
    if (-not $command) { $command = Get-Command python -ErrorAction SilentlyContinue }
    if (-not $command) { throw '找不到 Python，请安装 Python 3 或使用 -NoCloud -NoScheduledTasks。' }
    return $command.Source
}

if ($RestoreBackup) {
    if (-not (Test-Path $RestoreBackup)) { throw "备份目录不存在: $RestoreBackup" }
    New-Item -ItemType Directory -Path $UserDir -Force | Out-Null
    Copy-Item (Join-Path $RestoreBackup '*') $UserDir -Recurse -Force
    Write-Host "已恢复备份: $RestoreBackup"
    exit 0
}

$weasel = Find-WeaselDir $WeaselDir
New-Item -ItemType Directory -Path $UserDir -Force | Out-Null
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path (Split-Path $UserDir -Parent) "Rime-backup-$timestamp"
$backupReady = $false
$server = Join-Path $weasel 'WeaselServer.exe'
$deployer = Join-Path $weasel 'WeaselDeployer.exe'

if (Test-Path $server) { Start-Process $server -ArgumentList '/quit' -Wait -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 500
try {
    New-Item -ItemType Directory -Path $backup -Force | Out-Null
    Get-ChildItem -LiteralPath $UserDir -Force | Copy-Item -Destination $backup -Recurse -Force
    $backupReady = $true
    Install-UpstreamRimeIce $UserDir
    Copy-CustomFiles $UserDir
    Copy-Item (Join-Path $packageRoot 'versions.json') (Join-Path $UserDir 'rime-ezsetup.versions.json') -Force

    $modelPath = Join-Path $UserDir 'wanxiang-lts-zh-hans.gram'
    if (-not $NoWanxiang -and -not (Test-Path $modelPath)) {
        $partialModelPath = $modelPath + '.download'
        try {
            Invoke-WebRequest -Uri $modelUrl -OutFile $partialModelPath
            $downloadHash = (Get-FileHash $partialModelPath -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($downloadHash -ne $modelSha256) { throw "万象模型下载校验失败: $downloadHash" }
            Move-Item $partialModelPath $modelPath -Force
        } finally {
            if (Test-Path $partialModelPath) { Remove-Item $partialModelPath -Force }
        }
    }
    if (-not $NoWanxiang -and (Test-Path $modelPath)) {
        $actualSha256 = (Get-FileHash $modelPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualSha256 -ne $modelSha256) { throw "万象模型校验失败: $actualSha256" }
    }

    if (-not $NoCloud) {
        $worker = Join-Path $UserDir 'wenyun_worker.py'
        Copy-Item (Join-Path $packageRoot 'scripts\wenyun_worker.py') $worker -Force
        if (-not $NoScheduledTasks) {
            $python = Find-Python
            $action = New-ScheduledTaskAction -Execute $python -Argument "`"$worker`""
            $trigger = New-ScheduledTaskTrigger -AtLogOn
            Register-ScheduledTask -TaskName 'RimeWenyunWorker' -Action $action -Trigger $trigger -Description 'Rime 雾凇搜狗云联想后台进程' -Force | Out-Null
            Start-ScheduledTask -TaskName 'RimeWenyunWorker'
        }
    }

    & $deployer /deploy | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "小狼毫部署失败，退出码 $LASTEXITCODE" }
    Write-Host "安装完成。上游雾凇拼音 commit: $upstreamCommit"
    Write-Host "安装前备份: $backup"
} catch {
    Write-Warning "安装失败: $_"
    if ($backupReady) {
        Get-ChildItem -LiteralPath $UserDir -Force | Remove-Item -Recurse -Force
        Get-ChildItem -LiteralPath $backup -Force | Copy-Item -Destination $UserDir -Recurse -Force
        Write-Warning "已恢复安装前备份: $backup"
    }
    exit 1
} finally {
    if (Test-Path $server) { Start-Process $server -WorkingDirectory $weasel | Out-Null }
}
