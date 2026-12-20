<#
.SYNOPSIS
  安装并核验「ZUEL 辅导员工作台」校内自签根证书与 2.8.5 安装包签名。

.DESCRIPTION
  默认把根证书导入本机「受信任的根证书颁发机构」（Cert:\LocalMachine\Root，需管理员权限），
  随后核验 release 目录下 v2.8.5 的 exe / msi 签名并输出汇总。
  -VerifyOnly：不导入证书，只核验当前信任状态与安装包签名（不需要管理员）。
  批量部署推荐用组策略 GPO / Intune；本脚本用于单机安装或验证。详见 docs/release/internal-signing.md。

  示例：
    pwsh -ExecutionPolicy Bypass -File .\install-root-cert.ps1 -CertPath .\ZUEL-Student-Workstation-Internal-Root-CA.cer
    pwsh -ExecutionPolicy Bypass -File .\install-root-cert.ps1 -VerifyOnly
#>
param(
  [string]$CertPath,
  [string]$ReleaseDir,
  [switch]$VerifyOnly
)

$ErrorActionPreference = 'Stop'
$tag = '[install-root-cert]'
$thumbExpected = '1C3647CC5D38D54EDA8F954AC34FE9332149C265'

function Fail([string]$msg) {
  [Console]::Error.WriteLine("$tag 错误：$msg")
  exit 1
}

function Find-DefaultCert {
  $cands = @(
    (Join-Path $PSScriptRoot 'ZUEL-Student-Workstation-Internal-Root-CA.cer'),
    (Join-Path (Get-Location) 'ZUEL-Student-Workstation-Internal-Root-CA.cer'),
    (Join-Path $PSScriptRoot '..\release\ZUEL-Student-Workstation-Internal-Root-CA.cer'),
    (Join-Path $PSScriptRoot '..\.signing\zuel-workstation-root-ca.cer')
  )
  foreach ($c in $cands) {
    if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
  }
  return $null
}

if (-not $VerifyOnly) {
  $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Fail '需要以管理员身份运行（请右键 PowerShell →「以管理员身份运行」）；仅验证可用 -VerifyOnly。'
  }
  if (-not $CertPath) { $CertPath = Find-DefaultCert }
  if (-not $CertPath -or -not (Test-Path -LiteralPath $CertPath)) {
    Fail '找不到根证书文件，请用 -CertPath 指定 ZUEL-Student-Workstation-Internal-Root-CA.cer 的路径。'
  }
  try {
    $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new((Resolve-Path -LiteralPath $CertPath).Path)
  } catch {
    Fail ('无法读取根证书文件：' + $CertPath)
  }
  if ($cert.Subject -notmatch 'ZUEL Student Workstation Internal Root CA') {
    Fail ('该证书不是 ZUEL 工作台内部根 CA：' + $cert.Subject)
  }
  if ($cert.NotAfter -lt (Get-Date)) {
    Fail ('根证书已过期：' + $cert.NotAfter.ToString('yyyy-MM-dd'))
  }
  Write-Output ("$tag 根证书主体：$($cert.Subject)")
  Write-Output ("$tag 根证书指纹：$($cert.Thumbprint)（有效期至 $($cert.NotAfter.ToString('yyyy-MM-dd'))）")

  $existing = Get-ChildItem 'Cert:\LocalMachine\Root' -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $cert.Thumbprint }
  if (-not $existing) {
    Import-Certificate -FilePath (Resolve-Path -LiteralPath $CertPath).Path -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
    Write-Output "$tag 已导入 Cert:\LocalMachine\Root。"
  } else {
    Write-Output "$tag 根证书已存在于 Cert:\LocalMachine\Root，无需重复导入。"
  }
  $installed = Get-ChildItem 'Cert:\LocalMachine\Root' -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $cert.Thumbprint }
  if (-not $installed) { Fail '导入后未在 Cert:\LocalMachine\Root 找到根证书，请检查权限或系统策略。' }
  Write-Output ("$tag 已确认根证书在本机受信任根存储：$($installed.Thumbprint)")
} else {
  Write-Output "$tag -VerifyOnly：不导入证书，仅核验当前信任状态与安装包签名。"
  $stores = @()
  foreach ($loc in @('Cert:\LocalMachine\Root', 'Cert:\CurrentUser\Root')) {
    $hit = Get-ChildItem $loc -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $thumbExpected }
    if ($hit) { $stores += $loc }
  }
  if ($stores.Count -gt 0) {
    Write-Output ("$tag 根证书已在受信任根存储：" + ($stores -join '、'))
  } else {
    Write-Output "$tag 提示：本机受信任根存储里未找到根证书指纹 $thumbExpected；签名状态可能为 UnknownError。"
  }
}

if (-not $ReleaseDir) {
  $candidates = @(
    (Join-Path $PSScriptRoot '..\release'),
    (Join-Path $PSScriptRoot 'release'),
    $PSScriptRoot,
    (Join-Path (Get-Location) 'release')
  )
  foreach ($c in $candidates) {
    if (Test-Path -LiteralPath $c) {
      $probe = @(Get-ChildItem -LiteralPath $c -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.exe', '.msi' -and $_.Name -like '*v2.8.5*' })
      if ($probe.Count -gt 0) {
        $ReleaseDir = (Resolve-Path -LiteralPath $c).Path
        break
      }
    }
  }
}
if (-not $ReleaseDir -or -not (Test-Path -LiteralPath $ReleaseDir)) {
  Fail '找不到安装包目录，请用 -ReleaseDir 指定 release 目录。'
}
$targets = @(Get-ChildItem -LiteralPath $ReleaseDir -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Extension -in '.exe', '.msi' -and $_.Name -like '*v2.8.5*' } |
  Sort-Object Name)
if ($targets.Count -eq 0) {
  Fail "在 $ReleaseDir 里找不到 v2.8.5 的 exe / msi 安装包。"
}

$ok = 0
$bad = 0
foreach ($f in $targets) {
  $sig = Get-AuthenticodeSignature -LiteralPath $f.FullName
  $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
  if ($sig.TimeStamperCertificate) {
    $tsText = '有（' + $sig.TimeStamperCertificate.Subject + '）'
  } else {
    $tsText = '无'
  }
  Write-Output ("[verify] $($f.Name)")
  Write-Output ("  状态: $($sig.Status)")
  if ($sig.SignerCertificate) {
    Write-Output ("  签名者: $($sig.SignerCertificate.Subject)")
    Write-Output ("  证书指纹: $($sig.SignerCertificate.Thumbprint)")
  } else {
    Write-Output '  签名者: <无>'
  }
  Write-Output ("  时间戳: $tsText")
  Write-Output ("  SHA256: $hash")
  if ($sig.Status -eq 'Valid') { $ok++ } else { $bad++ }
}
Write-Output ("$tag 汇总：共 $($targets.Count) 个文件，Valid $ok，非 Valid $bad。")
if ($bad -gt 0) { exit 1 }
exit 0
