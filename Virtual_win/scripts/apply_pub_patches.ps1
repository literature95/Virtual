#requires -Version 5.1
<#
.SYNOPSIS
    幂等应用 flutter_sound 的 pub 缓存补丁（Windows 端目标名/桥接头/符号别名）。

.DESCRIPTION
    背景：flutter_sound 9.30.0 的 Windows 端是 "taudio" 改名遗留，pub 包名与
    CMake 目标名/符号导出不一致，导致插件链接失败。补丁文件固化于
    Virtual_win/patches/flutter_sound/（随代码库分发），本脚本将其应用到
    pub 缓存中的实际包目录。

    幂等策略（对每个补丁文件）：
    1) 目标文件内容与补丁一致（按规范化换行比较）→ 跳过；
    2) 目标文件已含补丁标记但内容不同 → 警告并保持现状（pub 缓存版本可能变更）；
    3) 其余情况 → 先备份为 *.orig 再覆盖写入。

    版本基线：flutter_sound-9.30.0。pub upgrade 后版本变化会中止并提示
    重新评估补丁（可用 -AllowVersionMismatch 跳过校验）。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Virtual_win/scripts/apply_pub_patches.ps1
#>
param(
    [switch]$AllowVersionMismatch
)

$ErrorActionPreference = 'Stop'
$expectedVersion = '9.30.0'

$scriptDir = $PSScriptRoot
$winRootDir = (Get-Item "$scriptDir\..").FullName
$repoRoot = (Get-Item "$winRootDir\..").FullName
$appDir = Join-Path $repoRoot 'Virtual_app'
$patchesRoot = Join-Path $winRootDir 'patches\flutter_sound'

Write-Host ">> [apply_pub_patches] 开始校验 flutter_sound pub 缓存补丁..." -ForegroundColor Cyan

# ── 1. 定位包目录：优先读 package_config.json（与 pub 缓存位置解耦）──
$packageConfig = Join-Path $appDir '.dart_tool\package_config.json'
if (-not (Test-Path $packageConfig)) {
    Write-Host "   .dart_tool/package_config.json 不存在，先执行 flutter pub get..." -ForegroundColor Yellow
    Push-Location $appDir
    flutter pub get
    if ($LASTEXITCODE -ne 0) {
        Pop-Location
        throw 'flutter pub get 失败，无法定位 flutter_sound 包目录'
    }
    Pop-Location
}

$config = Get-Content $packageConfig -Raw -Encoding UTF8 | ConvertFrom-Json
$pkg = $config.packages | Where-Object { $_.name -eq 'flutter_sound' } | Select-Object -First 1
if (-not $pkg) {
    throw 'package_config.json 中未找到 flutter_sound 包（依赖被移除？）'
}
$pkgDir = (New-Object System.Uri($pkg.rootUri)).LocalPath
$pkgDirName = Split-Path $pkgDir -Leaf
Write-Host "   flutter_sound 包目录: $pkgDir" -ForegroundColor DarkGray

# ── 2. 版本基线校验：pub upgrade 后补丁可能不再适用，默认中止 ──
if ($pkgDirName -ne "flutter_sound-$expectedVersion") {
    if (-not $AllowVersionMismatch) {
        throw ("flutter_sound 解析版本（{0}）与补丁基线（flutter_sound-{1}）不一致。`n" +
               '请先核对新版是否仍需补丁；如需跳过校验请加 -AllowVersionMismatch，' +
               '如新版仍需补丁请更新 Virtual_win/patches/flutter_sound/ 后同步修改本脚本的基线版本。') -f $pkgDirName, $expectedVersion
    }
    Write-Host "   [警告] 版本与补丁基线不一致，已按 -AllowVersionMismatch 跳过校验" -ForegroundColor Yellow
}

# ── 3. 逐个应用补丁（幂等）──
$patches = @(
    @{ Relative = 'windows/CMakeLists.txt';                                   Marker = 'flutter_sound_plugin' },
    @{ Relative = 'windows/include/flutter_sound/flutter_sound_plugin_c_api.h'; Marker = 'FlutterSoundPluginCApiRegisterWithRegistrar' },
    @{ Relative = 'windows/taudio_plugin_c_api.cpp';                          Marker = 'FlutterSoundPluginCApiRegisterWithRegistrar' }
)

function Get-NormalizedContent([string]$path) {
    if (-not (Test-Path $path)) { return $null }
    # 规范化换行后再比较，避免 CRLF/LF 差异导致误判未打补丁
    return ((Get-Content $path -Raw -Encoding UTF8) -replace "`r`n", "`n")
}

$applied = 0
foreach ($p in $patches) {
    $relative = $p.Relative -replace '/', '\'
    $source = Join-Path $patchesRoot $relative
    $target = Join-Path $pkgDir $relative
    if (-not (Test-Path $source)) {
        throw "补丁源文件缺失: $source"
    }

    $srcContent = Get-NormalizedContent $source
    $tgtContent = Get-NormalizedContent $target

    if ($null -ne $tgtContent -and $tgtContent -eq $srcContent) {
        Write-Host "   [跳过] $($p.Relative) （补丁已应用）" -ForegroundColor DarkGray
        continue
    }
    if ($null -ne $tgtContent -and $tgtContent.Contains($p.Marker)) {
        Write-Host "   [警告] $($p.Relative) 已含补丁标记但与补丁文件内容不一致，保持现状（请人工核对）" -ForegroundColor Yellow
        continue
    }

    if (Test-Path $target) {
        Copy-Item $target "$target.orig" -Force
    }
    Copy-Item $source $target -Force
    $applied++
    Write-Host "   [应用] $($p.Relative)" -ForegroundColor Green
}

Write-Host "[成功] flutter_sound 补丁校验完成：本次应用 $applied 个，其余已就绪。" -ForegroundColor Green
exit 0
