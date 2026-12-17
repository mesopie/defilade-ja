# Defilade 日本語化mod を入れる / 外す。
#   powershell -ExecutionPolicy Bypass -File install.ps1            入れる(再実行で訳の更新も)
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall 外す
# ゲームを閉じてから実行する(起動中は DLL が掴まれていて置き換えられない)。
param([switch]$Uninstall, [string]$GameDir)  # -GameDir: 自動で見つからない時にゲームのフォルダを直接指定
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$dllName = 'libgodotsteam.windows.template_release.x86_64.dll'

# Steam のライブラリから Defilade を探す
$steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
if (-not $steam) { $steam = 'C:/Program Files (x86)/Steam' }
$libs = @($steam) + (Select-String -Path "$steam/steamapps/libraryfolders.vdf" -Pattern '"path"\s+"(.+)"' |
	ForEach-Object { $_.Matches[0].Groups[1].Value -replace '\\\\', '\' })
$game = $libs | ForEach-Object { Join-Path $_ 'steamapps/common/Defilade' } |
	Where-Object { Test-Path (Join-Path $_ 'Defilade.exe') } | Select-Object -First 1
if ($GameDir) { $game = $GameDir }
if (-not $game) { throw 'Defilade が見つかりません。Steam でインストールされているか確認してください' }
Write-Output "game: $game"

if (Get-Process Defilade -ErrorAction SilentlyContinue) { throw 'Defilade が起動中です。ゲームを閉じてからもう一度実行してください' }

$dll = Join-Path $game $dllName
$orig = Join-Path $game 'libgodotsteam.orig.dll'
$proxy = Join-Path $here "proxy/$dllName"
# 代理 DLL かどうか。mod の版が変わると中身も変わるので、ハッシュではなく大きさで見る
# (本物の GodotSteam は約 4 MB、代理は 300 KB 未満)。版の違う代理を「本物」として退避すると自分自身を読んで起動しなくなる
$isProxy = (Test-Path $dll) -and ((Get-Item $dll).Length -lt 1MB)

if ($Uninstall) {
	if (-not (Test-Path $orig) -and $isProxy) { throw 'libgodotsteam.orig.dll がありません。Steam で「ゲームファイルの整合性を確認」して元に戻してください' }
	if ($isProxy -and (Test-Path $orig)) { Move-Item -Force $orig $dll }
	elseif (Test-Path $orig) { Remove-Item $orig }
	Remove-Item -Recurse -Force (Join-Path $game 'ja_mod') -ErrorAction SilentlyContinue
	Write-Output '日本語化modを外しました'
	return
}

# 本物でない(=Steam の更新で戻された / 初回)なら、今あるものを本物として退避し直す
if (-not $isProxy) { Copy-Item -Force $dll $orig }
Copy-Item -Force $proxy $dll
$mod = Join-Path $game 'ja_mod'
New-Item -ItemType Directory -Force $mod | Out-Null
Copy-Item -Force (Join-Path $here 'ja_mod/ja_mod.gd'), (Join-Path $here 'ja_mod/ja.json') $mod
Write-Output '日本語化modを入れました。ゲームを起動すると日本語になります'
