$ErrorActionPreference = "Stop"

$ModDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BackupDir = Join-Path $ModDir "backup"
$ManifestPath = Join-Path $BackupDir "manifest.json"

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "  Fortune Seller 日本語修正MOD 復元ツール" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

if (Get-Process -Name "FortuneSeller*" -ErrorAction SilentlyContinue) {
    Write-Host "[ERROR] Fortune Seller が起動中です。ゲームを終了してから再実行してください。" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $ManifestPath)) {
    Write-Host "[ERROR] backup/manifest.json が見つかりません。復元対象が記録されていません。" -ForegroundColor Red
    exit 1
}

function Get-FileSha256([string]$path) {
    return (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$raw = Get-Content -Path $ManifestPath -Raw -Encoding UTF8
$obj = $raw | ConvertFrom-Json
$entries = @()
foreach ($prop in $obj.PSObject.Properties) {
    $entries += $prop.Value
}

if ($entries.Count -eq 0) {
    Write-Host "[ERROR] manifest.json に復元可能なエントリがありません。" -ForegroundColor Red
    exit 1
}

$selected = $null
if ($entries.Count -eq 1) {
    $selected = $entries[0]
} else {
    Write-Host "複数の適用先が記録されています。復元する番号を選択してください:" -ForegroundColor Yellow
    for ($i = 0; $i -lt $entries.Count; $i++) {
        Write-Host "  [$($i + 1)] $($entries[$i].target_path) (v$($entries[$i].mod_version))"
    }
    $choice = [int](Read-Host "番号") - 1
    if ($choice -lt 0 -or $choice -ge $entries.Count) {
        Write-Host "[ERROR] 無効な番号です。" -ForegroundColor Red
        exit 1
    }
    $selected = $entries[$choice]
}

$GamePak = $selected.target_path
$BackupPak = Join-Path $BackupDir $selected.backup_file

if (-not (Test-Path $GamePak -PathType Leaf)) {
    Write-Host "[ERROR] 復元先ファイルが見つかりません: $GamePak" -ForegroundColor Red
    exit 1
}
if ([System.IO.Path]::GetFileName($GamePak) -ine "pakchunk0-Windows.pak") {
    Write-Host "[ERROR] 復元先ファイル名が不正です: $GamePak" -ForegroundColor Red
    exit 1
}
if (-not (Test-Path $BackupPak -PathType Leaf)) {
    Write-Host "[ERROR] バックアップファイルが見つかりません: $BackupPak" -ForegroundColor Red
    exit 1
}

# Verify backup integrity
$bakSha = Get-FileSha256 $BackupPak
if ($bakSha -ne $selected.original_sha256) {
    Write-Host "[ERROR] バックアップファイルの SHA-256 が一致しません。破損しているため復元を中止します。" -ForegroundColor Red
    exit 1
}

# Verify current game pak hasn't been updated by Steam/Epic since patching
$curSha = Get-FileSha256 $GamePak
if ($curSha -eq $selected.original_sha256) {
    Write-Host "対象ファイルは既に元の状態と一致しています: $GamePak" -ForegroundColor Green
    exit 0
}
if ($curSha -ne $selected.patched_sha256) {
    Write-Host "[ERROR] 現在の pakchunk0-Windows.pak が本MOD適用時の状態と一致しません。" -ForegroundColor Red
    Write-Host "  ゲームがアップデートされた後に旧バックアップへ巻き戻す危険を防ぐため、復元を中止しました。" -ForegroundColor Yellow
    Write-Host "  元に戻す場合は Steam / Epic Games Launcher の「ファイル整合性の確認」をご利用ください。" -ForegroundColor Yellow
    exit 1
}

# Atomic restore via temporary file
$tempPak = "$GamePak.ja_restore.tmp"
try {
    Copy-Item -Path $BackupPak -Destination $tempPak -Force
    if ((Get-FileSha256 $tempPak) -ne $selected.original_sha256) {
        throw "一時ファイルの SHA-256 検証に失敗しました。"
    }
    [System.IO.File]::Replace($tempPak, $GamePak, $null)
    if ((Get-FileSha256 $GamePak) -ne $selected.original_sha256) {
        throw "復元後の SHA-256 検証に失敗しました。"
    }
} catch {
    if (Test-Path $tempPak) { Remove-Item -Force -ErrorAction SilentlyContinue $tempPak }
    Write-Host "[ERROR] 復元に失敗しました: $_" -ForegroundColor Red
    exit 1
}

Write-Host "元の pakchunk0-Windows.pak を安全に復元しました: $GamePak" -ForegroundColor Green
