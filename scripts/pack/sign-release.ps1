<#
.SYNOPSIS
  给 release/ 里的 Windows 安装包做 Authenticode 代码签名。

.DESCRIPTION
  没有证书时直接跳过（退出码 0），不阻断出包。
  证书来源二选一：
    1) 已导入本机证书库：设 WS_SIGN_THUMBPRINT（推荐，密码不会进进程命令行）
    2) PFX 文件：设 WS_SIGN_PFX 与 WS_SIGN_PFX_PASSWORD
  时间戳服务器默认 http://timestamp.digicert.com，可用 WS_SIGN_TIMESTAMP 覆盖。
  背景与完整步骤见 docs/release/windows-signing.md
#>

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dir = Join-Path $root 'release'

$thumb = $env:WS_SIGN_THUMBPRINT
$pfx = $env:WS_SIGN_PFX
$pfxPwd = $env:WS_SIGN_PFX_PASSWORD
$ts = if ($env:WS_SIGN_TIMESTAMP) { $env:WS_SIGN_TIMESTAMP } else { 'http://timestamp.digicert.com' }

if (-not $thumb -and -not $pfx) {
  Write-Host '[sign] 未设置 WS_SIGN_THUMBPRINT / WS_SIGN_PFX，跳过签名。'
  Write-Host '[sign] 产物仍可发布，但新机器上会被 SmartScreen 与杀软提示。'
  exit 0
}

$signtool = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin' -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
  Sort-Object FullName | Select-Object -Last 1
if (-not $signtool) {
  Write-Error '[sign] 找不到 signtool.exe，请先安装 Windows SDK。'
  exit 1
}

$targets = Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Extension -in '.exe', '.msi' }
if (-not $targets) {
  Write-Host '[sign] release/ 下没有 exe / msi。'
  exit 0
}

foreach ($f in $targets) {
  $signArgs = @('sign', '/fd', 'sha256', '/tr', $ts, '/td', 'sha256')
  if ($thumb) {
    $signArgs += @('/sha1', $thumb)
  } else {
    $signArgs += @('/f', $pfx, '/p', $pfxPwd)
  }
  $signArgs += $f.FullName

  & $signtool.FullName @signArgs
  if ($LASTEXITCODE -ne 0) {
    Write-Error ("[sign] 签名失败：" + $f.Name)
    exit 1
  }

  $sig = Get-AuthenticodeSignature -LiteralPath $f.FullName
  Write-Host ("[sign] {0} -> {1}" -f $f.Name, $sig.Status)
}

Write-Host '[sign] 完成。'
