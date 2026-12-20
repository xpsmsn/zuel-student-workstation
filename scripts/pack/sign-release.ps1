<#
.SYNOPSIS
  给 release/ 里当前版本的 Windows 安装包做 Authenticode 代码签名（带 RFC3161 时间戳）。

.DESCRIPTION
  证书与口令只从环境变量读取，不写入仓库、不打印、不回显：
    SIGN_CERT_PFX          含私钥的 PFX 文件路径（与 SIGN_CERT_THUMBPRINT 二选一）
    SIGN_CERT_PASSWORD     PFX 口令；使用 SIGN_CERT_PFX 时必填
    SIGN_TIMESTAMP_URL     RFC3161 时间戳服务；默认 http://timestamp.digicert.com
    SIGN_CERT_THUMBPRINT   可选：使用已导入本机「个人」证书库的证书指纹
                           （正式 OV/EV 证书推荐这种用法，口令不经过脚本）

  缺少证书或口令时明确报错并退出码 1（不会静默跳过、不会用自签名证书冒充正式签名）。
  安全处理：使用 PFX 时脚本先临时导入当前用户证书库、用 /sha1 指纹签名、结束后删除临时导入的
  证书，避免把 /p 口令写进进程命令行。

  拿到正式证书后的用法（在仓库根执行）：
    $env:SIGN_CERT_THUMBPRINT = '证书指纹'
    $env:SIGN_TIMESTAMP_URL   = 'http://timestamp.digicert.com'
    pwsh scripts/pack/sign-release.ps1
  或：
    $env:SIGN_CERT_PFX = 'D:\cert\zuel-codesign.pfx'
    $env:SIGN_CERT_PASSWORD = '<PFX 口令>'
    $env:SIGN_TIMESTAMP_URL = 'http://timestamp.digicert.com'
    pwsh scripts/pack/sign-release.ps1
  背景、证书获取路径对比与自签名开发证书的局限见 docs/release/windows-signing.md
#>

param(
  [string]$ReleaseDir
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dir = if ($ReleaseDir) { (Resolve-Path -LiteralPath $ReleaseDir).Path } else { Join-Path $root 'release' }
$conf = Join-Path $root 'apps\desktop\src-tauri\tauri.conf.json'

$pfx = $env:SIGN_CERT_PFX
$pfxPwd = $env:SIGN_CERT_PASSWORD
$thumb = $env:SIGN_CERT_THUMBPRINT
$ts = if ($env:SIGN_TIMESTAMP_URL) { $env:SIGN_TIMESTAMP_URL.Trim() } else { 'http://timestamp.digicert.com' }

if (-not $pfx -and -not $thumb) {
  [Console]::Error.WriteLine('[sign] 错误：没有可用的代码签名证书。')
  [Console]::Error.WriteLine('[sign] 请设置 SIGN_CERT_PFX（含私钥 PFX 路径）+ SIGN_CERT_PASSWORD，或设置 SIGN_CERT_THUMBPRINT（已导入本机证书库的证书指纹）。')
  [Console]::Error.WriteLine('[sign] 证书获取路径见 docs/release/windows-signing.md；本脚本不会生成或冒充正式签名。')
  exit 1
}
if ($pfx -and $thumb) {
  Write-Host '[sign] 同时设置了 SIGN_CERT_THUMBPRINT 与 SIGN_CERT_PFX，优先使用证书库里的指纹证书。'
  $pfx = $null
  $pfxPwd = $null
}
if ($pfx -and -not (Test-Path -LiteralPath $pfx)) {
  [Console]::Error.WriteLine("[sign] 错误：找不到证书文件：$pfx")
  exit 1
}
if ($pfx -and [string]::IsNullOrWhiteSpace($pfxPwd)) {
  [Console]::Error.WriteLine('[sign] 错误：使用 SIGN_CERT_PFX 时必须同时设置 SIGN_CERT_PASSWORD（口令只从环境变量读取）。')
  exit 1
}

$version = ((Get-Content -LiteralPath $conf -Raw -Encoding UTF8) | ConvertFrom-Json).version
if (-not $version) {
  [Console]::Error.WriteLine('[sign] 错误：无法从 tauri.conf.json 读取版本号。')
  exit 1
}

if (-not (Test-Path -LiteralPath $dir)) {
  [Console]::Error.WriteLine("[sign] 错误：发布目录不存在：$dir")
  exit 1
}
$targets = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
  Where-Object { ($_.Extension -in '.exe', '.msi') -and $_.Name -like "*v$version*" } |
  Sort-Object Name)
if ($targets.Count -eq 0) {
  [Console]::Error.WriteLine("[sign] 错误：$dir 下找不到 v$version 的 exe / msi 安装包。")
  exit 1
}

$signtool = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin' -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match '\\x64\\' } |
  Sort-Object FullName | Select-Object -Last 1
if (-not $signtool) {
  $signtool = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin' -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
    Sort-Object FullName | Select-Object -Last 1
}
if (-not $signtool) {
  [Console]::Error.WriteLine('[sign] 错误：找不到 signtool.exe，请先安装 Windows SDK。')
  exit 1
}

$importedThumb = $null
$exitCode = 0
try {
  if (-not $thumb) {
    try {
      $pfxCert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new(
        $pfx, $pfxPwd, [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet)
    } catch {
      throw '无法读取 PFX（口令错误或文件损坏）。'
    }
    $thumb = $pfxCert.Thumbprint
    $storeCert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$thumb" -ErrorAction SilentlyContinue
    if (-not $storeCert) {
      try {
        $sec = ConvertTo-SecureString $pfxPwd -AsPlainText -Force
        $imported = Import-PfxCertificate -FilePath $pfx -CertStoreLocation 'Cert:\CurrentUser\My' -Password $sec -ErrorAction Stop
        $importedThumb = $imported.Thumbprint
      } catch {
        throw '临时导入 PFX 到当前用户证书库失败。'
      }
    }
  }

  $cert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$thumb" -ErrorAction SilentlyContinue
  if (-not $cert) {
    throw "证书库中找不到证书指纹 $thumb（若用 SIGN_CERT_THUMBPRINT，请先导入证书）。"
  }
  if (-not $cert.HasPrivateKey) {
    throw "证书 $thumb 没有私钥，无法签名。"
  }
  $ekuOids = @()
  if ($cert.EnhancedKeyUsageList) {
    $ekuOids = @($cert.EnhancedKeyUsageList | ForEach-Object { [string]$_.ObjectId })
  }
  if ($ekuOids.Count -gt 0 -and ($ekuOids -notcontains '1.3.6.1.5.5.7.3.3')) {
    throw "证书 $thumb 不含代码签名用途（EKU 1.3.6.1.5.5.7.3.3），不能用于代码签名。"
  }

  Write-Host ("[sign] 版本 v{0}，待签名 {1} 个文件；证书指纹 {2}，有效期至 {3}；时间戳 {4}" -f $version, $targets.Count, $thumb, $cert.NotAfter.ToString('yyyy-MM-dd'), $ts)

  foreach ($f in $targets) {
    $signArgs = @('sign', '/fd', 'sha256', '/tr', $ts, '/td', 'sha256', '/sha1', $thumb, $f.FullName)
    & $signtool.FullName @signArgs
    if ($LASTEXITCODE -ne 0) {
      throw "签名失败（signtool exit $LASTEXITCODE）：$($f.Name)"
    }
    $sig = Get-AuthenticodeSignature -LiteralPath $f.FullName
    Write-Host ("[sign] {0} -> {1}" -f $f.Name, $sig.Status)
    if ($sig.Status -ne 'Valid') {
      Write-Host ("[sign] 提示：状态不是 Valid（{0}）。正式受信证书应为 Valid；自签名开发证书在未信任它的机器上为 UnknownError，属预期。" -f $sig.Status)
    }
  }
} catch {
  [Console]::Error.WriteLine('[sign] 错误：' + $_.Exception.Message)
  $exitCode = 1
} finally {
  if ($importedThumb) {
    Remove-Item -LiteralPath "Cert:\CurrentUser\My\$importedThumb" -Force -ErrorAction SilentlyContinue
  }
}
if ($exitCode -ne 0) { exit 1 }
Write-Host '[sign] 完成。'
exit 0
