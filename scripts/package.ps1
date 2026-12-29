function Get-CheckedFile($url, $path, $expected) {
    Write-Host "下载 $url"
    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        & curl.exe -fsSL --retry 2 --connect-timeout 20 --max-time 1200 -o $path $url
        if ($LASTEXITCODE) { throw "下载失败 $url" }
    } else {
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $path
    }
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
        if (Test-Path -LiteralPath "$PSScriptRoot\wenyun_worker.exe") {
            Copy-Item -LiteralPath "$PSScriptRoot\wenyun_worker.exe" -Destination $payload
        } elseif (Get-Command go.exe -ErrorAction SilentlyContinue) {
            & go.exe -C "$packageRoot\worker" build -trimpath -buildvcs=false -ldflags '-s -w -H windowsgui' -o "$payload\wenyun_worker.exe" .
            if ($LASTEXITCODE) { throw 'Go 后台编译失败。' }
        } else {
            throw '源码包需要 Go 1.25+，请改用 Release 中的 Windows ZIP 或使用 -NoCloud。'
        }
    }
    Save-DictionaryState $payload $ice
    $checksums = @{}
    foreach ($file in 'weasel.custom.yaml','rime_ice.custom.yaml','default.custom.yaml','lua\wenyun.lua','lua\wenyun\json.lua','wenyun_worker.exe','rime-ezsetup.versions.json') {
        if (Test-Path -LiteralPath "$payload\$file") { $checksums[$file] = (Get-FileHash -LiteralPath "$payload\$file").Hash }
    }
    @{NoCloud=[bool]$NoCloud; NoWanxiang=[bool]$NoWanxiang; NoScheduledTasks=[bool]$NoScheduledTasks; files=$checksums} |
        ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$payload\rime-ezsetup.options.json" -Encoding UTF8
    if (!$NoWanxiang) {
        $model = $manifest.wanxiang
        if (!(Test-Path -LiteralPath $modelPath) -or (Get-FileHash -LiteralPath $modelPath).Hash -ne $model.sha256) {
            Get-CheckedFile "$($model.repository)/releases/download/$($model.release)/$($model.file)" "$payload\$($model.file)" $model.sha256
        }
    }
}

function Get-DictionaryFiles($root) {
    foreach ($folder in 'cn_dicts','en_dicts') {
        foreach ($file in Get-ChildItem -LiteralPath "$root\$folder" -File) {
            if ($file.Name -match '^[a-z0-9_]+\.dict\.yaml$|^cn_en(_[a-z0-9_]+)?\.txt$') {
                "$folder\$($file.Name)"
            }
        }
    }
}

function Save-DictionaryState($root, $ice) {
    $hashes = @{}
    foreach ($file in Get-DictionaryFiles $root) {
        $hashes[$file] = (Get-FileHash -LiteralPath "$root\$file").Hash
    }
    @{commit=$ice.commit; sha256=$ice.sha256; files=$hashes} | ConvertTo-Json -Depth 4 |
        Set-Content -LiteralPath "$payload\rime-ezsetup.dicts.json" -Encoding UTF8
}

function Prepare-Dictionaries {
    $ice = (Get-Content -LiteralPath $DictionaryManifest -Raw -Encoding UTF8 | ConvertFrom-Json).rime_ice
    $state = "$UserDir\rime-ezsetup.dicts.json"
    $previous = (Get-Content -LiteralPath "$UserDir\rime-ezsetup.versions.json" -Raw -Encoding UTF8 | ConvertFrom-Json).rime_ice
    if (Test-Path -LiteralPath $state) { $previous = Get-Content -LiteralPath $state -Raw -Encoding UTF8 | ConvertFrom-Json }
    if ($ice.sha256 -eq $previous.sha256) { return $false }
    if ($ice.commit -notmatch '^[a-f0-9]{40}([a-f0-9]{24})?$' -or $ice.archive -ne "https://codeload.github.com/iDvel/rime-ice/zip/$($ice.commit)") { throw '词库地址无效。' }
    Get-CheckedFile $ice.archive "$stage\ice.zip" $ice.sha256
    Expand-Archive -LiteralPath "$stage\ice.zip" -DestinationPath "$stage\source"
    $source = "$stage\source\rime-ice-$($ice.commit)"
    $files = @(Get-DictionaryFiles $source)
    foreach ($required in 'cn_dicts\8105.dict.yaml','cn_dicts\base.dict.yaml','cn_dicts\ext.dict.yaml','cn_dicts\tencent.dict.yaml','cn_dicts\others.dict.yaml','en_dicts\en.dict.yaml','en_dicts\en_ext.dict.yaml','en_dicts\cn_en.txt') {
        if ($required -notin $files) { throw "缺少词库 $required，请完整更新。" }
    }
    if (!$previous.files) {
        # Bootstrap a trusted baseline for pre-updater installations.
        if ($previous.commit -notmatch '^[a-f0-9]{40}([a-f0-9]{24})?$') { throw '旧版清单无效。' }
        Get-CheckedFile "https://codeload.github.com/iDvel/rime-ice/zip/$($previous.commit)" "$stage\old.zip" $previous.sha256
        Expand-Archive -LiteralPath "$stage\old.zip" -DestinationPath "$stage\old"
        Save-DictionaryState "$stage\old\rime-ice-$($previous.commit)" $previous
        $previous = Get-Content -LiteralPath "$payload\rime-ezsetup.dicts.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    $different = $false
    foreach ($file in $files) {
        $target = "$UserDir\$file"
        if (Test-Path -LiteralPath $target) {
            $actual = (Get-FileHash -LiteralPath $target).Hash
            if ($actual -eq (Get-FileHash -LiteralPath "$source\$file").Hash) { continue }
            if ($actual -ne $previous.files.$file) { throw "检测到本地修改，已停止更新 $file" }
        }
        $different = $true
        [IO.Directory]::CreateDirectory((Split-Path "$payload\$file")) | Out-Null
        Copy-Item -LiteralPath "$source\$file" -Destination "$payload\$file"
    }
    Save-DictionaryState $source $ice
    if (!$different) {
        Copy-Item -LiteralPath "$payload\rime-ezsetup.dicts.json" -Destination $state -Force
    }
    return $different
}
