# Build and package YuwenDictation for Windows x64 (Story #80 / Epic #68).
#
# Prerequisites:
#   - Windows 10/11 x64
#   - Visual Studio 2022 with the "Desktop development with C++" workload
#   - CMake >= 3.25 (bundled with VS or standalone)
#   - Qt 6.11/6.8 MSVC 2022 64-bit (Qt Online Installer -> msvc2022_64)
#
# Usage (from a normal PowerShell, or "x64 Native Tools Command Prompt"):
#   powershell -ExecutionPolicy Bypass -File scripts\package_windows.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\package_windows.ps1 -QtRoot C:\Qt\6.11.0\msvc2022_64
#
# The output is build\package-windows\YuwenDictation-windows-x64.zip plus a
# SHA256SUMS.txt. The README also documents the equivalent manual commands.

[CmdletBinding()]
param(
    [string]$QtRoot = $env:QT_ROOT,
    [string]$BuildDir = "",
    [string]$OutputDir = "",
    [switch]$SkipTests,
    [switch]$Clean
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot

if (-not $BuildDir) { $BuildDir = Join-Path $Root "build\windows-qt" }
if (-not $OutputDir) { $OutputDir = Join-Path $Root "build\package-windows" }
if (-not $QtRoot) {
    $candidates = @(
        "C:\Qt\6.11.0\msvc2022_64",
        "C:\Qt\6.8.0\msvc2022_64"
    )
    $QtRoot = $candidates |
        Where-Object { Test-Path (Join-Path $_ "bin\windeployqt.exe") } |
        Select-Object -First 1
}
if (-not $QtRoot -or -not (Test-Path (Join-Path $QtRoot "bin\windeployqt.exe"))) {
    throw "找不到 Qt MSVC 2022 64-bit。请设置 QT_ROOT 或传入 -QtRoot <QtDir>。"
}

$QtBin = Join-Path $QtRoot "bin"
$env:PATH = "$QtBin;$env:PATH"
$Windeployqt = Join-Path $QtBin "windeployqt.exe"

Write-Host "== 汉字探险 Windows 打包 =="
Write-Host "源码:   $Root"
Write-Host "构建:   $BuildDir"
Write-Host "Qt:     $QtRoot"
Write-Host "产物:   $OutputDir"
Write-Host ""

Push-Location $Root
try {
    if ($Clean -and (Test-Path $BuildDir)) {
        Write-Host "== 清理构建目录 =="
        Remove-Item -Recurse -Force $BuildDir
    }

    Write-Host "== 配置 CMake =="
    & cmake --preset windows-qt "-DCMAKE_PREFIX_PATH=$QtRoot"
    if ($LASTEXITCODE -ne 0) { throw "CMake 配置失败" }

    Write-Host ""
    Write-Host "== 构建 Release =="
    & cmake --build --preset windows-qt-release --parallel
    if ($LASTEXITCODE -ne 0) { throw "构建失败" }

    if (-not $SkipTests) {
        Write-Host ""
        Write-Host "== 测试 =="
        & ctest --test-dir $BuildDir -C Release --output-on-failure
        if ($LASTEXITCODE -ne 0) { throw "测试失败" }
    }

    Write-Host ""
    Write-Host "== 安装到 dist =="
    $Dist = Join-Path $OutputDir "YuwenDictation"
    if (Test-Path $Dist) { Remove-Item -Recurse -Force $Dist }
    New-Item -ItemType Directory -Force -Path $Dist | Out-Null
    & cmake --install $BuildDir --config Release --prefix $Dist
    if ($LASTEXITCODE -ne 0) { throw "cmake --install 失败" }

    Write-Host ""
    Write-Host "== windeployqt =="
    & $Windeployqt --release --compiler-runtime --no-translations `
        (Join-Path $Dist "yuwen_dictation_qt.exe")
    if ($LASTEXITCODE -ne 0) { throw "windeployqt 失败" }

    Write-Host ""
    Write-Host "== 生成 ZIP 与 SHA256 =="
    New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
    $Zip = Join-Path $OutputDir "YuwenDictation-windows-x64.zip"
    if (Test-Path $Zip) { Remove-Item -Force $Zip }
    Compress-Archive -Path (Join-Path $Dist "*") -DestinationPath $Zip
    $Hash = Get-FileHash $Zip -Algorithm SHA256
    $Sums = Join-Path $OutputDir "SHA256SUMS.txt"
    "$($Hash.Hash.ToLower())  $(Split-Path -Leaf $Zip)" | Set-Content -Encoding ascii $Sums

    Write-Host ""
    Write-Host "完成:"
    Write-Host "  目录: $Dist"
    Write-Host "  ZIP:  $Zip"
    Write-Host "  校验: $Sums"
    Write-Host ""
    Write-Host "请在未安装 Qt 的 Windows 机器上解压 ZIP，双击 yuwen_dictation_qt.exe 验证。"
} finally {
    Pop-Location
}
