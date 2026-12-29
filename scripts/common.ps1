$packageRoot = Split-Path $PSScriptRoot -Parent
$manifest = Get-Content -LiteralPath (Join-Path $packageRoot 'versions.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$taskName = 'RimeWenyunWorker'
$worker = Join-Path $UserDir 'wenyun_worker.exe'
$legacyWorker = Join-Path $UserDir 'wenyun_worker.py'
$modelPath = Join-Path $UserDir $manifest.wanxiang.file

function Find-WeaselDir {
    $dirs = if ($WeaselDir) { $WeaselDir } else {
        $running = Get-Process WeaselServer -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($running.Path) { Split-Path $running.Path -Parent }
        foreach ($base in $env:ProgramFiles, [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) {
            if ($base) {
                Get-ChildItem (Join-Path $base 'Rime\weasel*') -Directory -ErrorAction SilentlyContinue |
                    Sort-Object Name -Descending | Select-Object -ExpandProperty FullName
            }
        }
    }
    foreach ($dir in $dirs) {
        if ((Test-Path -LiteralPath "$dir\WeaselServer.exe") -and (Test-Path -LiteralPath "$dir\WeaselDeployer.exe")) {
            return (Resolve-Path -LiteralPath $dir).Path
        }
    }
    throw '找不到小狼毫，请用 -WeaselDir 指定安装目录。'
}

function Get-WorkerProcess {
    $pattern = '(?:^|\s)"?' + [regex]::Escape($legacyWorker) + '"?(?:\s|$)'
    Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' OR Name='python.exe' OR Name='wenyun_worker.exe'" |
        Where-Object {
            $_.ExecutablePath -eq $worker -or ($_.Name -in 'python.exe','pythonw.exe' -and $_.CommandLine -match $pattern)
        }
}

function Test-Worker {
    $pipe = [IO.Pipes.NamedPipeClientStream]::new('.', $manifest.custom.pipe_name, 'InOut', 'Asynchronous')
    try {
        $pipe.Connect(350)
        $request = [Text.Encoding]::ASCII.GetBytes('{"health":true}' + [char]10)
        $pipe.Write($request, 0, $request.Length)
        $reply = [IO.StreamReader]::new($pipe).ReadLineAsync()
        if (!$reply.Wait(1000)) { return $false }
        $health = $reply.Result | ConvertFrom-Json
        return ($health.sha256 -eq (Get-FileHash -LiteralPath $worker).Hash -and
            $health.pid -in @(Get-WorkerProcess | Select-Object -ExpandProperty ProcessId))
    } catch { return $false } finally { $pipe.Dispose() }
}

function Get-InstallOptions {
    $path = "$UserDir\rime-ezsetup.options.json"
    if (Test-Path -LiteralPath $path) {
        $options = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        return @{NoCloud=[bool]$options.NoCloud; NoWanxiang=[bool]$options.NoWanxiang; NoScheduledTasks=[bool]$options.NoScheduledTasks}
    }
    # Older installations did not record these flags. Avoid enabling new network features.
    $cloud = ((Test-Path -LiteralPath $worker) -or (Test-Path -LiteralPath $legacyWorker)) -and (Select-String -LiteralPath "$UserDir\rime_ice.custom.yaml" -SimpleMatch 'cloud_prediction' -Quiet)
    $task = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
    return @{NoCloud=!$cloud; NoWanxiang=!(Test-Path -LiteralPath $modelPath); NoScheduledTasks=!$task}
}
