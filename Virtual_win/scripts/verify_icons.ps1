# 从构建产物中提取 EXE 图标做人工核验（输出到 %TEMP%，不入库）。
# 注意：含中文注释，必须保存为 UTF-8 with BOM（PowerShell 5.1 解析要求）。
Add-Type -AssemblyName System.Drawing

$exePath = Join-Path $PSScriptRoot '..\dist\Virtual\Virtual.exe'
$setupPath = Join-Path $PSScriptRoot '..\Virtual_Setup_v1.0.0.exe'
$outDir = Join-Path $env:TEMP 'Virtual_icon_check'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

if (-not (Test-Path $exePath)) {
    Write-Host "[失败] 未找到 $exePath，请先运行 scripts\build.ps1。" -ForegroundColor Red
    exit 1
}
if (-not (Test-Path $setupPath)) {
    Write-Host "[失败] 未找到 $setupPath，请先运行 scripts\build.ps1 生成安装包。" -ForegroundColor Red
    exit 1
}

$iconExe = [System.Drawing.Icon]::ExtractAssociatedIcon($exePath)
$iconExe.ToBitmap().Save("$outDir\final_verified_virtual_exe_icon.png", [System.Drawing.Imaging.ImageFormat]::Png)
$iconExe.Dispose()

$iconSetup = [System.Drawing.Icon]::ExtractAssociatedIcon($setupPath)
$iconSetup.ToBitmap().Save("$outDir\final_verified_setup_exe_icon.png", [System.Drawing.Imaging.ImageFormat]::Png)
$iconSetup.Dispose()

Write-Host "Icons extracted to $outDir"
