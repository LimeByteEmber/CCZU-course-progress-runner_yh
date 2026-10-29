param(
    [string]$Version = "1.0.0.8"
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$guiPath = Join-Path $projectRoot "outputs\preview_runner.ps1"
$bundlePath = Join-Path $PSScriptRoot "preview_runner_bundle.ps1"
$outputPath = Join-Path $projectRoot "dist\CourseProgressRunner.exe"
$source = [IO.File]::ReadAllText($guiPath).Replace("`r`n", "`n")
$developmentBootstrap = @'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = Split-Path -Parent $scriptDir
'@
$bundleBootstrap = @'
try {
    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction SilentlyContinue
} catch {
}
$exePath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$exeRoot = Split-Path -Parent $exePath
if ([string]::IsNullOrWhiteSpace($exeRoot)) {
    $exeRoot = (Get-Location).Path
}
$scriptDir = Join-Path $env:TEMP "PreviewRunnerRuntime"
$projectRoot = $exeRoot
'@
$developmentBootstrap = $developmentBootstrap.Replace("`r`n", "`n")
$bundleBootstrap = $bundleBootstrap.Replace("`r`n", "`n")
if (-not $source.Contains($developmentBootstrap)) {
    throw "The GUI bootstrap could not be located."
}
$source = $source.Replace($developmentBootstrap, $bundleBootstrap)
[IO.File]::WriteAllText($bundlePath, $source, (New-Object Text.UTF8Encoding($true)))

# Pin the upstream compiler and verify it before use; no module installation is needed.
$compilerCommit = "05c62615b33864c177f5de8e56e06e4c7f34adbb"
$compilerHash = "94613E703FA2EC67A01255E5917A056A9406FD31C557685B7AE76417F706A09A"
$compilerUri = "https://raw.githubusercontent.com/MScholtes/PS2EXE/$compilerCommit/Module/ps2exe.ps1"
$compilerPath = Join-Path ([IO.Path]::GetTempPath()) ("preview-runner-compiler-{0}.ps1" -f [guid]::NewGuid())
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $compilerUri -OutFile $compilerPath -UseBasicParsing -TimeoutSec 30
    if ((Get-FileHash -LiteralPath $compilerPath -Algorithm SHA256).Hash -ne $compilerHash) {
        throw "The PS2EXE compiler checksum did not match."
    }
    . $compilerPath
    $embeddedFiles = @{
        '%TEMP%\PreviewRunnerRuntime\PreviewRunner.Core.ps1' = (Join-Path $projectRoot "outputs\PreviewRunner.Core.ps1")
        '%TEMP%\PreviewRunnerRuntime\preview_runner_worker.ps1' = (Join-Path $projectRoot "outputs\preview_runner_worker.ps1")
    }
    Invoke-PS2EXE -InputFile $bundlePath -OutputFile $outputPath -STA -NoConsole -DPIAware -WinFormsDPIAware -EmbedFiles $embeddedFiles -Version $Version -Title "CourseProgressRunner" -Product "CourseProgressRunner"
    if (-not (Test-Path -LiteralPath $outputPath)) {
        throw "The executable was not generated."
    }
} finally {
    Remove-Item -LiteralPath $compilerPath -Force -ErrorAction SilentlyContinue
}
