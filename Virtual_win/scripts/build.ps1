param(
    [switch]$SkipFlutterBuild
)

$ErrorActionPreference = 'Stop'
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "[Virtual Desktop] 构建原生 Windows 桌面端应用与安装包" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$scriptDir = $PSScriptRoot
$winRootDir = (Get-Item "$scriptDir\..").FullName
$rootDir = (Get-Item "$winRootDir\..").FullName

$runnerReleaseDir = "$rootDir\Virtual_app\build\windows\x64\runner\Release"
$distDir = "$winRootDir\dist"
$appDir = "$distDir\Virtual"
$releaseDir = "$winRootDir\release"
$installerDir = "$winRootDir\installer"
$runnerResourcesDir = "$rootDir\Virtual_app\windows\runner\resources"

# 0. 先终止所有可能正在运行的 Virtual 实例，释放文件句柄
Write-Host ">> 检查并关闭运行中的 Virtual 进程..." -ForegroundColor Green
Stop-Process -Name "Virtual" -Force -ErrorAction SilentlyContinue

# 0.1 执行品牌视觉与多尺寸图标生成
Write-Host ">> 生成最新统一品牌图标 (PNG / ICO / BMP)..." -ForegroundColor Green
& powershell -ExecutionPolicy Bypass -File "$scriptDir\generate_brand_assets.ps1"

# 0.2 同步品牌图标到原生 Runner 资源（Virtual.exe 的 PE 图标走 Runner.rc）
if (Test-Path "$installerDir\app_icon.ico") {
    Copy-Item -Path "$installerDir\app_icon.ico" -Destination "$runnerResourcesDir\app_icon.ico" -Force
    Write-Host ">> 已同步 app_icon.ico 到 windows/runner/resources" -ForegroundColor Green
}

# 0.3 应用 pub 缓存补丁（flutter_sound 目标名/桥接头/符号别名，幂等，
#     补丁文件固化于 Virtual_win/patches/flutter_sound/）
Write-Host ">> 应用 pub 缓存补丁 (flutter_sound, 幂等)..." -ForegroundColor Green
& powershell -ExecutionPolicy Bypass -File "$scriptDir\apply_pub_patches.ps1"
if ($LASTEXITCODE -ne 0) {
    Write-Host "错误: pub 缓存补丁应用失败，无法继续构建！" -ForegroundColor Red
    exit 1
}

# 1. 构建 Flutter 原生 Windows 产物（AOT 机器码 + GPU 直渲染）
if (-not $SkipFlutterBuild) {
    Write-Host ">> 正在编译 Flutter Windows (Release)..." -ForegroundColor Green
    Push-Location "$rootDir\Virtual_app"
    flutter build windows --release --no-tree-shake-icons
    if ($LASTEXITCODE -ne 0) {
        Pop-Location
        Write-Host "错误: flutter build windows 失败！" -ForegroundColor Red
        exit 1
    }
    Pop-Location
} else {
    Write-Host ">> 跳过 Flutter 重新编译，使用现有 build/windows 产物..." -ForegroundColor Yellow
}

if (-not (Test-Path "$runnerReleaseDir\Virtual.exe")) {
    Write-Host "错误: 未找到原生构建产物 $runnerReleaseDir\Virtual.exe！" -ForegroundColor Red
    exit 1
}

# 2. 组装绿色免安装版 dist/Virtual
#    原生应用无需 Electron 运行时：仅 exe + data/ + 插件 dll 即可独立运行
Write-Host ">> 组装绿色免安装版: $appDir" -ForegroundColor Green
if (Test-Path $distDir) {
    Remove-Item -Path $distDir -Recurse -Force
}
New-Item -ItemType Directory -Path $appDir -Force | Out-Null
Copy-Item -Path "$runnerReleaseDir\*" -Destination $appDir -Recurse -Force

Write-Host ">> 绿色版已就绪：$appDir\Virtual.exe（原生 Flutter，无 Chromium）" -ForegroundColor Green

# 3. 创建 Inno Setup 安装包构建脚本
Write-Host ">> 配置 Inno Setup 安装包编译脚本..." -ForegroundColor Green
New-Item -ItemType Directory -Path $releaseDir -Force | Out-Null

$isccCandidates = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
)
$isccPath = $null
foreach ($cand in $isccCandidates) {
    if (Test-Path $cand) {
        $isccPath = $cand
        break
    }
}

$issScript = @"
[Setup]
AppId={{9F57B362-7B4D-4F43-A33A-28B9364A3102}
AppName=Virtual
AppVersion=1.0.0
AppPublisher=Virtual Literature
AppPublisherURL=https://virtual.literature95.com
AppSupportURL=https://virtual.literature95.com
AppUpdatesURL=https://virtual.literature95.com
DefaultDirName={autopf}\Virtual
DefaultGroupName=Virtual
DisableProgramGroupPage=yes
OutputDir=$releaseDir
OutputBaseFilename=Virtual_Setup_v1.0.0
SetupIconFile=$installerDir\app_icon.ico
WizardImageFile=$installerDir\wizard_large.bmp
WizardSmallImageFile=$installerDir\wizard_small.bmp
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\Virtual.exe

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Default.isl"

[Messages]
WelcomeLabel1=欢迎使用 Virtual 安装向导
WelcomeLabel2=安装向导将在您的计算机上安装 Virtual 客户端。%n%n建议您在继续之前关闭所有其他应用程序。
ClickNext=单击“下一步”继续，或单击“取消”退出安装程序。
SelectDirLabel3=安装程序将把 Virtual 安装到以下文件夹中。
SelectDirBrowseLabel=若要继续，请单击“下一步”。如果您想选择其他文件夹，请单击“浏览”。
ReadyLabel1=安装程序已准备好开始将 Virtual 安装到您的计算机上。
ReadyLabel2a=单击“安装”继续安装，或者如果您想查看或更改任何设置，请单击“上一步”。
FinishedHeadingLabel=Virtual 安装完成
FinishedLabel=Virtual 已成功安装到您的计算机上。可以通过单击已安装的快捷方式运行该应用程序。
ClickFinish=单击“完成”退出安装程序。
ConfirmUninstall=您确定要完全卸载 %1 及其所有组件吗？
UninstallStatusLabel=正在从您的计算机中移除 %1，请稍候...
UninstalledAll=%1 已成功从您的计算机上移除。

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加快捷方式:"

[Files]
Source: "$appDir\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Virtual"; Filename: "{app}\Virtual.exe"; IconFilename: "{app}\Virtual.exe"
Name: "{autodesktop}\Virtual"; Filename: "{app}\Virtual.exe"; Tasks: desktopicon; IconFilename: "{app}\Virtual.exe"

[Run]
Filename: "{app}\Virtual.exe"; Description: "运行 Virtual"; Flags: nowait postinstall skipifsilent
"@

Set-Content -Path "$installerDir\installer.iss" -Value $issScript -Encoding UTF8

# 4. 执行 Inno Setup 编译打包
if ($isccPath -and (Test-Path $isccPath)) {
    Write-Host ">> 正在通过 Inno Setup ($isccPath) 编译生成最终安装包..." -ForegroundColor Green
    & "$isccPath" "$installerDir\installer.iss"

    # 将安装包同步放置到 Virtual_win 根目录下，并保证根目录干净
    $setupExe = "$releaseDir\Virtual_Setup_v1.0.0.exe"
    if (Test-Path $setupExe) {
        Copy-Item -Path $setupExe -Destination "$winRootDir\Virtual_Setup_v1.0.0.exe" -Force
        Write-Host "[成功] 安装包已就绪！" -ForegroundColor Green
        Write-Host "  - 存放目录: $winRootDir\Virtual_Setup_v1.0.0.exe" -ForegroundColor Green
        Write-Host "  - 发布目录: $releaseDir\Virtual_Setup_v1.0.0.exe" -ForegroundColor Green
    }
} else {
    Write-Host "[提示] 未检测到 ISCC.exe，跳过安装包封装。绿色版已就绪：$appDir\Virtual.exe" -ForegroundColor Yellow
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "Windows 桌面端构建流程执行完毕！（原生 Flutter 引擎）" -ForegroundColor Cyan
Write-Host "绿色免安装版：$appDir\Virtual.exe" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Cyan
