# Defilade 日本語化mod を最新版にする(update.bat から呼ばれる)。
# 1. GitHub の最新の版を調べ、このフォルダの版(version.txt)より新しければ zip を取ってきてこのフォルダに上書きする
# 2. 最後に install.ps1 で入れ直す(新しい版が無くても入れ直す。ゲームの更新で英語に戻った時もこれで直る)
# ゲームを閉じてから実行する。
$ErrorActionPreference = 'Stop'
# 止まった時は PowerShell の長いエラー表示ではなく、理由の一文だけを出す
trap { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = 'mesopie/defilade-ja'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if (Get-Process Defilade -ErrorAction SilentlyContinue) { throw 'Defilade が起動中です。ゲームを閉じてからもう一度実行してください' }

$verFile = Join-Path $here 'version.txt'
$local = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { '0.0.0' }
Write-Output "今の版: v$local"

try {
	$rel = Invoke-RestMethod -UseBasicParsing -Headers @{ 'User-Agent' = 'defilade-ja-update' } "https://api.github.com/repos/$repo/releases/latest"
	$latest = $rel.tag_name.TrimStart('v')
	Write-Output "最新の版: v$latest"
} catch {
	Write-Output "最新の版を調べられませんでした(インターネットに繋がっているか確認してください): $($_.Exception.Message)"
	$latest = $null
}

if ($latest -and ([version]$latest -gt [version]$local)) {
	$asset = $rel.assets | Where-Object { $_.name -like 'defilade-ja-*.zip' } | Select-Object -First 1
	if (-not $asset) { throw "v$latest の zip が見つかりません" }
	$tmp = Join-Path $env:TEMP ('defilade-ja-update-' + [guid]::NewGuid().ToString('N'))
	New-Item -ItemType Directory -Force $tmp | Out-Null
	try {
		$zip = Join-Path $tmp $asset.name
		Write-Output "v$latest をダウンロードしています..."
		Invoke-WebRequest -UseBasicParsing -Headers @{ 'User-Agent' = 'defilade-ja-update' } $asset.browser_download_url -OutFile $zip
		Expand-Archive -Force $zip (Join-Path $tmp 'x')
		$src = Get-ChildItem (Join-Path $tmp 'x') -Directory | Select-Object -First 1
		if (-not $src -or -not (Test-Path (Join-Path $src.FullName 'install.ps1'))) { throw 'ダウンロードした zip の中身がおかしいです' }
		Get-ChildItem $src.FullName -Recurse -File | ForEach-Object {
			$rel2 = $_.FullName.Substring($src.FullName.Length + 1)
			$dst = Join-Path $here $rel2
			# 実行中の update.bat は書き換えると cmd が途中から読んでおかしくなるので、中身が同じなら触らない
			if ((Test-Path $dst) -and ((Get-FileHash $dst).Hash -eq (Get-FileHash $_.FullName).Hash)) { return }
			New-Item -ItemType Directory -Force (Split-Path -Parent $dst) | Out-Null
			Copy-Item -Force $_.FullName $dst
		}
		Set-Content -Encoding ASCII $verFile $latest
		Write-Output "v$latest に更新しました"
	} finally {
		Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
	}
} elseif ($latest) {
	Write-Output '最新の版です'
}

Write-Output 'ゲームに入れ直します...'
& (Join-Path $here 'install.ps1')
