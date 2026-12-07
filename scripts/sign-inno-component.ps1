[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$FilePath,
    [Parameter(Mandatory)][string]$CertificateThumbprint,
    [Parameter(Mandatory)][string]$SignToolPath,
    [string]$TimestampServer = $env:CLIPOCR_INNO_TIMESTAMP_SERVER,
    [Parameter(Mandatory)][string]$UninstallerArchiveDirectory,
    [switch]$UseMachineStore,
    [string]$Description = "ClipOCR-Pro Setup"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot "Common.ps1")
. (Join-Path $PSScriptRoot "ReleaseSafety.ps1")

if ([string]::IsNullOrWhiteSpace($TimestampServer)) {
    throw "TimestampServer is required (pass -TimestampServer or set CLIPOCR_INNO_TIMESTAMP_SERVER)."
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$resolvedFile = Resolve-RepoPath $repoRoot $FilePath
$resolvedArchiveDir = Resolve-RepoPath $repoRoot $UninstallerArchiveDirectory
Assert-SuiteWorkspacePath $repoRoot $resolvedFile
Assert-SuiteWorkspacePath $repoRoot $resolvedArchiveDir

if (-not (Test-Path -LiteralPath $resolvedFile -PathType Leaf)) {
    throw "Inno Setup component to sign was not found: $resolvedFile"
}
if (-not (Test-Path -LiteralPath $SignToolPath -PathType Leaf)) {
    throw "signtool.exe was not found: $SignToolPath"
}

$thumbprint = ConvertTo-CertificateThumbprint $CertificateThumbprint
$signArgs = @("sign", "/sha1", $thumbprint)
if ($UseMachineStore) {
    $signArgs += "/sm"
}
$signArgs += @("/fd", "sha256", "/d", $Description, "/tr", $TimestampServer, "/td", "sha256", $resolvedFile)
$null = Invoke-NativeChecked $SignToolPath $signArgs "signtool (Inno component)"

$verified = Assert-SuiteSignature $resolvedFile
if ($verified.signerThumbprint -ne $thumbprint) {
    throw "Signed Inno component used an unexpected certificate: $resolvedFile"
}

# Inno Setup deletes uninst*.tmp after embedding it into Setup.exe; archive a verified copy for build-end checks.
if ([IO.Path]::GetFileName($resolvedFile) -match '^uninst.*\.tmp$') {
    New-Item -ItemType Directory -Path $resolvedArchiveDir -Force | Out-Null
    $archivePath = Join-Path $resolvedArchiveDir ("verified-uninstaller-" + [guid]::NewGuid().ToString("N") + ".exe")
    Copy-Item -LiteralPath $resolvedFile -Destination $archivePath
    $srcHash = (Get-FileHash -LiteralPath $resolvedFile -Algorithm SHA256).Hash
    $dstHash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash
    if ($srcHash -ne $dstHash -or (Assert-SuiteSignature $archivePath).signerThumbprint -ne $thumbprint) {
        throw "Archived signed uninstaller differs from the embedded Inno component."
    }
}
