# 原生 Windows 桌面端运行时冒烟测试：
# 启动 dist/Virtual/Virtual.exe，等待 8 秒后检查进程是否仍存活（未崩溃）。
# 通过后自动结束进程。
# 注意：含中文注释，必须保存为 UTF-8 with BOM（PowerShell 5.1 解析要求）。
$exe = Join-Path $PSScriptRoot '..\dist\Virtual\Virtual.exe'
if (-not (Test-Path $exe)) {
    Write-Host "[失败] 未找到 $exe，请先运行 scripts\build.ps1 构建绿色版。" -ForegroundColor Red
    exit 1
}

$p = Start-Process -FilePath $exe -PassThru
Start-Sleep -Seconds 8

if ($p.HasExited) {
    Write-Host "[失败] Virtual.exe 启动后 8 秒内退出（退出码 $($p.ExitCode)），疑似崩溃。" -ForegroundColor Red
    exit 1
}

Write-Host "[成功] Virtual.exe 启动并保持运行（PID $($p.Id)），无崩溃。" -ForegroundColor Green
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
exit 0
