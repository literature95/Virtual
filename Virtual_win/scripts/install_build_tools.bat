@echo off
chcp 65001 >nul
setlocal
echo ===================================================================
echo [Virtual Desktop] 正在为 Flutter 安装 Windows C++ 桌面端编译环境
echo.
echo 注意：请在随后弹出的“用户账户控制(UAC)”对话框中点击【是】以授权安装。
echo 组件包含：MSVC C++ 编译器、Windows SDK、用于 Windows 的 CMake 工具
echo ===================================================================
echo.

rem 安装根目录可用环境变量 VS_INSTALL_PATH 覆盖；默认放系统盘根目录，
rem 如需换到 D 盘请以管理员执行： set VS_INSTALL_PATH=D:\VSBuildTools
if "%VS_INSTALL_PATH%"=="" set "VS_INSTALL_PATH=%SystemDrive%\VSBuildTools"

where winget >nul 2>nul
if errorlevel 1 (
    echo [失败] 未检测到 winget，请先从 Microsoft Store 安装“应用安装程序”。
    pause
    exit /b 1
)

echo 正在通过 winget 获取 VS Build Tools 引导程序（已安装过则快速跳过）...
winget install --id Microsoft.VisualStudio.2022.BuildTools -e --accept-package-agreements --accept-source-agreements

rem 在 winget 缓存中定位最新下载的 vs_BuildTools.exe（避免写死版本号路径）
for /f "usebackq delims=" %%f in (`powershell -NoProfile -Command "(Get-ChildItem \"$env:LOCALAPPDATA\Temp\WinGet\" -Recurse -Filter vs_BuildTools.exe -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName"`) do set "VS_BOOTSTRAP=%%f"

if "%VS_BOOTSTRAP%"=="" (
    echo [失败] 未找到 vs_BuildTools.exe 引导程序，请手动从以下地址下载后重试：
    echo   https://visualstudio.microsoft.com/visual-cpp-build-tools/
    pause
    exit /b 1
)

echo 引导程序：%VS_BOOTSTRAP%
echo 安装目录：%VS_INSTALL_PATH%
powershell -Command "Start-Process '%VS_BOOTSTRAP%' -ArgumentList '--passive --wait --norestart --installPath \"%VS_INSTALL_PATH%\" --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended' -Verb RunAs -Wait"

echo.
echo ===================================================================
echo 安装流程已执行完毕！可用 flutter doctor -v 验证工具链状态。
echo ===================================================================
pause
