[CmdletBinding()]
param(
    [string]$UserDir = (Join-Path $env:APPDATA 'Rime'),
    [string]$WeaselDir,
    [switch]$NoCloud,
    [switch]$NoWanxiang,
    [switch]$NoScheduledTasks,
    [string]$RestoreBackup
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$UserDir = [IO.Path]::GetFullPath($UserDir).TrimEnd('\')
. "$PSScriptRoot\common.ps1"
$weasel = Find-WeaselDir
$server = Join-Path $weasel 'WeaselServer.exe'
$manageTask = !$NoCloud -and !$NoScheduledTasks -and !$RestoreBackup

function Get-CheckedFile($url, $path, $expected) {
    Write-Host "下载 $url"
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $path
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $expected) {
        throw "SHA-256 校验失败 $url"
    }
}

function Prepare-Package {
    $ice = $manifest.rime_ice
    Get-CheckedFile $ice.archive "$stage\ice.zip" $ice.sha256
    Expand-Archive -LiteralPath "$stage\ice.zip" -DestinationPath "$stage\source"
    $source = "$stage\source\rime-ice-$($ice.commit)"
    foreach ($name in 'cn_dicts','en_dicts','opencc','lua','rime_ice.schema.yaml','rime_ice.dict.yaml',
        'melt_eng.schema.yaml','melt_eng.dict.yaml','radical_pinyin.schema.yaml','radical_pinyin.dict.yaml',
        'symbols_v.yaml','symbols_caps_v.yaml') {
        Copy-Item -LiteralPath "$source\$name" -Destination $payload -Recurse
    }
    if (!(Test-Path -LiteralPath "$UserDir\custom_phrase.txt")) {
        Copy-Item -LiteralPath "$source\custom_phrase.txt" -Destination $payload
    }
    Copy-Item -LiteralPath "$source\LICENSE" -Destination "$payload\rime-ice.LICENSE"
    Copy-Item -LiteralPath "$packageRoot\licenses\paper-fuji-MIT.txt" -Destination $payload
    Copy-Item -LiteralPath "$packageRoot\versions.json" -Destination "$payload\rime-ezsetup.versions.json"
    foreach ($name in 'default.custom.yaml','weasel.custom.yaml','rime_ice.custom.yaml') {
        Copy-Item -LiteralPath "$packageRoot\$name" -Destination $payload
    }
    if ($NoCloud) {
        $patch = "$payload\rime_ice.custom.yaml"
        $lines = Get-Content -LiteralPath $patch -Encoding UTF8 | Where-Object { $_ -notmatch 'cloud_prediction|wenyun' }
        [IO.File]::WriteAllLines($patch, [string[]]$lines)
    } else {
        Copy-Item -LiteralPath "$packageRoot\lua\wenyun.lua","$packageRoot\lua\wenyun" -Destination "$payload\lua" -Recurse
        Copy-Item -LiteralPath "$PSScriptRoot\wenyun_worker.py" -Destination $payload
    }
    if (!$NoWanxiang) {
        $model = $manifest.wanxiang
        if (!(Test-Path -LiteralPath $modelPath) -or (Get-FileHash -LiteralPath $modelPath).Hash -ne $model.sha256) {
            Get-CheckedFile "$($model.repository)/releases/download/$($model.release)/$($model.file)" "$payload\$($model.file)" $model.sha256
        }
    }
}

function Find-Python {
    $exe = if (Get-Command py.exe -ErrorAction SilentlyContinue) {
        & py.exe -3 -c 'import sys; print(sys.executable)'
    } elseif (Get-Command python.exe -ErrorAction SilentlyContinue) {
        & python.exe -c 'import sys; print(sys.executable)'
    }
    if (!$exe) { throw '请安装 Python 3，或使用 -NoCloud。' }
    $windowless = Join-Path (Split-Path $exe) 'pythonw.exe'
    if (Test-Path -LiteralPath $windowless) { return $windowless }
    return $exe
}

function Stop-Worker {
    Stop-ScheduledTask -TaskName $taskName -TaskPath '\'
    for ($i = 0; $i -lt 25; $i++) {
        if ((Get-ScheduledTask -TaskName $taskName -TaskPath '\').State -ne 'Running' -and !(Get-WorkerProcess)) { return }
        Start-Sleep -Milliseconds 200
    }
    throw '旧后台仍在运行，请退出该目录的 wenyun_worker.py 后重试。'
}

function Start-Worker {
    $action = New-ScheduledTaskAction -Execute $python -WorkingDirectory $UserDir -Argument ('"' + $worker + '"')
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
    $settings = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $taskName -TaskPath '\' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
    Start-ScheduledTask -TaskName $taskName -TaskPath '\'
    for ($i = 0; $i -lt 15; $i++) {
        if ((Test-Worker) -and (Get-ScheduledTask -TaskName $taskName -TaskPath '\').State -eq 'Running') { return }
        Start-Sleep -Milliseconds 250
    }
    throw '新版后台未通过管道、进程与脚本摘要检查。'
}

$stage = Join-Path ([IO.Path]::GetTempPath()) ('ezsetup-' + [guid]::NewGuid())
$payload = Join-Path $stage 'payload'
$backup = Join-Path (Split-Path $UserDir) ('Rime-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$lock = [Threading.Mutex]::new($false, 'Local\RimeEZSetup')
if (!$lock.WaitOne(0)) { throw '已有安装进程正在运行。' }
$restart = $false
$changed = @()
$taskChanged = $false
$oldRunning = $false
try {
    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    if ($RestoreBackup) {
        $payload = (Resolve-Path -LiteralPath $RestoreBackup).Path
        if (!(Test-Path -LiteralPath $payload -PathType Container)) { throw '请选择备份目录。' }
    } else {
        Prepare-Package
    }
    if ($manageTask) {
        $python = Find-Python
        $old = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
        if ($old) {
            if ($old.Actions.Count -ne 1 -or $old.Actions.Arguments -notmatch ('^(?:-3\s+)?"?' + [regex]::Escape($worker) + '"?$')) {
                throw '同名计划任务指向其他路径，请检查 -UserDir。'
            }
            $xml = Export-ScheduledTask -TaskName $taskName -TaskPath '\'
            $oldRunning = $old.State -eq 'Running'
            if ($oldRunning) { Stop-Worker }
        }
        if (Get-WorkerProcess) { throw '请先退出手动启动的 wenyun_worker.py。' }
    }
    $restart = $true
    Start-Process -FilePath $server -ArgumentList '/quit' -Wait
    Start-Sleep -Milliseconds 500
    New-Item -ItemType Directory -Path $UserDir -Force | Out-Null
    New-Item -ItemType Directory -Path $backup | Out-Null
    Get-ChildItem -LiteralPath $UserDir -Force | Copy-Item -Destination $backup -Recurse -Force
    Write-Host "安装前备份 $backup"
    foreach ($file in Get-ChildItem -LiteralPath $payload -Recurse -File -Force) {
        $relative = $file.FullName.Substring($payload.Length).TrimStart('\')
        $dest = Join-Path $UserDir $relative
        [IO.Directory]::CreateDirectory((Split-Path $dest)) | Out-Null
        $changed += $relative
        Copy-Item -LiteralPath $file.FullName -Destination $dest -Force
    }
    if ($manageTask) {
        $taskChanged = $true
        Start-Worker
    }
    $deploy = Start-Process -FilePath "$weasel\WeaselDeployer.exe" -ArgumentList '/deploy' -PassThru -Wait
    if ($deploy.ExitCode -ne 0) { throw "部署失败，退出码 $($deploy.ExitCode)" }
    Write-Host '部署完成。'
} catch {
    Write-Warning "安装失败，尝试回滚。$_"
    if ($taskChanged -and (Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue)) {
        Stop-Worker
        Unregister-ScheduledTask -TaskName $taskName -TaskPath '\' -Confirm:$false
    }
    foreach ($relative in $changed) {
        $dest = Join-Path $UserDir $relative
        if (Test-Path -LiteralPath "$backup\$relative") {
            Copy-Item -LiteralPath "$backup\$relative" -Destination $dest -Force
        } elseif (Test-Path -LiteralPath $dest -PathType Leaf) {
            Remove-Item -LiteralPath $dest -Force
        }
    }
    if ($taskChanged -and $xml) { Register-ScheduledTask -TaskName $taskName -TaskPath '\' -Xml $xml -Force | Out-Null }
    if ($oldRunning) { Start-ScheduledTask -TaskName $taskName -TaskPath '\' }
    throw
} finally {
    $lock.ReleaseMutex()
    $lock.Dispose()
    if ($restart) { Start-Process -FilePath $server -WorkingDirectory $weasel }
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
