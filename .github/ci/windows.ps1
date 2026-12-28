$ErrorActionPreference = 'Stop'
$stage = Join-Path ([IO.Path]::GetTempPath()) ('ez-ci-' + [guid]::NewGuid())
$payload = Join-Path $stage 'profile'
$UserDir = $payload
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
. "$root\scripts\common.ps1"
. "$root\scripts\package.ps1"
try {
    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    foreach ($file in Get-ChildItem "$root\scripts\*.ps1") {
        $errors = $null
        $null = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$errors)
        if ($errors) { throw ($errors | Out-String) }
    }
    Get-CheckedFile $manifest.weasel.installer "$stage\weasel.exe" $manifest.weasel.sha256
    & 7z.exe x -aos "-o$stage\portable" "$stage\weasel.exe" | Out-Null
    if ($LASTEXITCODE) { throw 'Weasel extraction failed' }
    Prepare-Package
    & python.exe -X utf8 "$PSScriptRoot\engine.py" "$stage\portable" $payload
    if ($LASTEXITCODE) { throw 'Rime smoke test failed' }
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
