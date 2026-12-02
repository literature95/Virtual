@echo off
chcp 65001 >nul
echo ===================================================================
echo [Virtual Desktop] 正在为 Flutter 安装 Windows C++ 桌面端编译环境
echo.
echo 注意：请在随后弹出的“用户账户控制(UAC)”对话框中点击【是】以授权安装。
echo 安装目录：D:\VSBuildTools（自动使用 D 盘，避免占用 C 盘空间）
echo 组件包含：MSVC C++ 编译器、Windows SDK、用于 Windows 的 CMake 工具
echo ===================================================================
echo.

powershell -Command "Start-Process '%LOCALAPPDATA%\Temp\WinGet\Microsoft.VisualStudio.2022.BuildTools.17.14.45\vs_BuildTools.exe' -ArgumentList '--passive --wait --norestart --installPath \"D:\VSBuildTools\" --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended' -Verb RunAs -Wait"

echo.
echo ===================================================================
echo 安装流程已执行完毕！
echo ===================================================================
pause
