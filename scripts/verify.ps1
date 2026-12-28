[CmdletBinding()]
param(
    [string]$UserDir = (Join-Path $env:APPDATA 'Rime'),
    [string]$WeaselDir,
    [switch]$NoWanxiang,
    [switch]$NoCloud,
    [switch]$NoScheduledTasks
)
$ErrorActionPreference = 'Stop'
$UserDir = [IO.Path]::GetFullPath($UserDir).TrimEnd('\')
. "$PSScriptRoot\common.ps1"
$failed = 0
function Check([string]$name, [bool]$ok) {
    if ($ok) { Write-Host "[PASS] $name" }
    else { $script:failed++; Write-Host "[FAIL] $name" }
}
function Read-Config($path) {
    if (Test-Path -LiteralPath $path) { return [IO.File]::ReadAllText($path) }
    return ''
}
function Same-File($a, $b) {
    return ((Test-Path -LiteralPath $a) -and (Get-FileHash -LiteralPath $a).Hash -eq (Get-FileHash -LiteralPath $b).Hash)
}
function Check-Glyph($names, [char]$symbol) {
    foreach ($name in $names) {
        $family = [Windows.Media.FontFamily]::new($name)
        foreach ($face in $family.GetTypefaces()) {
            $glyph = $null
            if ($face.TryGetGlyphTypeface([ref]$glyph) -and $glyph.CharacterToGlyphMap.ContainsKey([int]$symbol)) {
                Check "字形 $symbol ($name)" $true
                return
            }
        }
    }
    Check "字形 $symbol" $false
}
Write-Host "小狼毫 $(Find-WeaselDir)"
$options = Get-InstallOptions
$NoCloud = $NoCloud -or $options.NoCloud
$NoWanxiang = $NoWanxiang -or $options.NoWanxiang
$NoScheduledTasks = $NoScheduledTasks -or $options.NoScheduledTasks
$installed = "$UserDir\rime-ezsetup.versions.json"
$hasState = Test-Path -LiteralPath "$UserDir\rime-ezsetup.options.json"
if ($hasState) {
    $manifest = Get-Content -LiteralPath $installed -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($name in 'options','dicts') {
        $state = Get-Content -LiteralPath "$UserDir\rime-ezsetup.$name.json" -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($name -eq 'dicts') { Write-Host "词库版本 $($state.commit)" }
        foreach ($entry in $state.files.PSObject.Properties) {
            $file = Join-Path $UserDir $entry.Name
            Check $entry.Name ((Test-Path -LiteralPath $file) -and (Get-FileHash -LiteralPath $file).Hash -eq $entry.Value)
        }
    }
} else {
    Check '固定版本清单' (Same-File $installed "$packageRoot\versions.json")
    Check '雪见补丁' (Same-File "$UserDir\weasel.custom.yaml" "$packageRoot\weasel.custom.yaml")
}
$ui = Read-Config "$UserDir\build\weasel.yaml"
$schema = Read-Config "$UserDir\build\rime_ice.schema.yaml"
Check '雪见浅深色' ($ui -match 'color_scheme: paper_fuji' -and $ui -match 'color_scheme_dark: paper_fuji')
Check '横排、行内、普通序号、圆角、无阴影' ($ui -match 'horizontal: true' -and $ui -match 'inline_preedit: true' -and
    $ui.Contains('label_format: "%s."') -and $ui -match 'corner_radius: 4' -and $ui -match 'shadow_radius: 0')
Check '字体回退配置' ($ui.Contains('Noto Serif SC,SimSun') -and $ui.Contains('Palatino Linotype:italic, Segoe UI') -and
    $ui.Contains('Segoe UI Symbol,Microsoft YaHei'))
Add-Type -AssemblyName PresentationCore
Check-Glyph @('Noto Serif SC','SimSun') '雪'
Check-Glyph @('Palatino Linotype','Segoe UI') '1'
Check '雾凇与简繁开关' ($schema -match 'schema_id: rime_ice' -and $schema -match 'name: traditionalization')
if (!$NoWanxiang) {
    Check '万象模型 SHA-256 与语言' ((Test-Path -LiteralPath $modelPath) -and
        (Get-FileHash -LiteralPath $modelPath).Hash -eq $manifest.wanxiang.sha256 -and $schema.Contains('wanxiang-lts-zh-hans'))
}
$count = [regex]::Matches($schema,'lua_filter@\*wenyun\*filter').Count
$processors = [regex]::Matches($schema,'lua_processor@\*wenyun\*processor').Count
if ($NoCloud) {
    Check '已停用云滤镜' ($count -eq 0 -and $processors -eq 0)
} else {
    Check '渐进刷新处理器' ($processors -eq 1)
    Check '云开关与单个滤镜' ($count -eq 1 -and $schema.Contains('name: cloud_prediction'))
    foreach ($symbol in '✓','☁') { Check-Glyph @('Segoe UI Symbol','Microsoft YaHei') $symbol }
    if (!$hasState) {
        foreach ($relative in 'lua\wenyun.lua','lua\wenyun\json.lua') {
            Check $relative (Same-File "$UserDir\$relative" "$packageRoot\$relative")
        }
        Check 'Go 后台' (Same-File $worker "$PSScriptRoot\wenyun_worker.exe")
    }
    if (!$NoScheduledTasks) {
        $task = Get-ScheduledTask -TaskName $taskName -TaskPath '\' -ErrorAction SilentlyContinue
        Check '登录任务运行中' ($task.State -eq 'Running' -and $task.Actions.Execute -eq $worker)
        Check '运行进程、管道与后台版本一致' (Test-Worker)
    }
}
if ($failed) { exit 1 }
exit 0
