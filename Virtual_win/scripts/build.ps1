param(
    [switch]$SkipFlutterBuild
)

$ErrorActionPreference = 'Stop'
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "[Virtual Desktop] 开始构建 Windows 桌面端应用与安装包" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$scriptDir = $PSScriptRoot
$winRootDir = (Get-Item "$scriptDir\..").FullName
$rootDir = (Get-Item "$winRootDir\..").FullName

$webBuildDir = "$rootDir\Virtual_app\build\web"
$distDir = "$winRootDir\dist"
$appDir = "$distDir\Virtual"
$resourcesAppDir = "$appDir\resources\app"
$releaseDir = "$winRootDir\release"
$srcDir = "$winRootDir\src"
$installerDir = "$winRootDir\installer"

# 0. 先终止所有可能正在运行的 Virtual 实例，释放文件句柄
Write-Host ">> 检查并关闭运行中的 Virtual 进程..." -ForegroundColor Green
Stop-Process -Name "Virtual" -Force -ErrorAction SilentlyContinue

# 0.1 执行品牌视觉与多尺寸图标生成
Write-Host ">> 生成最新统一品牌图标 (PNG / ICO / BMP)..." -ForegroundColor Green
& powershell -ExecutionPolicy Bypass -File "$scriptDir\generate_brand_assets.ps1"

# 0.2 构建 Flutter Web 生产工件
if (-not $SkipFlutterBuild) {
    Write-Host ">> 正在编译 Flutter Web (Release)..." -ForegroundColor Green
    Push-Location "$rootDir\Virtual_app"
    flutter build web --release --no-web-resources-cdn --no-tree-shake-icons
    Pop-Location
} else {
    Write-Host ">> 跳过 Flutter Web 重新编译，使用现有 build/web..." -ForegroundColor Yellow
}

# 1. 查找并准备 Electron 运行环境
Write-Host ">> 准备桌面端独立绿色运行环境: $appDir" -ForegroundColor Green
if (Test-Path $distDir) {
    Remove-Item -Path $distDir -Recurse -Force
}
New-Item -ItemType Directory -Path $appDir -Force | Out-Null

$zipFile = (Get-ChildItem -Path "$env:LOCALAPPDATA\electron\Cache" -Filter '*.zip' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
$installedProgramDir = "$env:LOCALAPPDATA\Programs\Virtual"

if ($zipFile -and (Test-Path $zipFile)) {
    Write-Host ">> 正在从 Electron 缓存解压运行时..." -ForegroundColor Green
    Expand-Archive -Path $zipFile -DestinationPath $appDir -Force
    Rename-Item -Path "$appDir\electron.exe" -NewName "Virtual.exe" -Force -ErrorAction SilentlyContinue
} elseif (Test-Path "$installedProgramDir\Virtual.exe") {
    Write-Host ">> 正在从已安装程序目录同步独立 Electron 运行时..." -ForegroundColor Green
    Get-ChildItem -Path $installedProgramDir -Exclude "unins*", "resources" | ForEach-Object {
        Copy-Item -Path $_.FullName -Destination $appDir -Recurse -Force
    }
} elseif (Test-Path "$winRootDir\Virtual_Setup_v1.0.0.exe") {
    Write-Host ">> 正在从现有安装包提取独立运行时..." -ForegroundColor Green
    $tempExtract = "$winRootDir\dist\temp_extract"
    New-Item -ItemType Directory -Path $tempExtract -Force | Out-Null
    Start-Process -FilePath "$winRootDir\Virtual_Setup_v1.0.0.exe" -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/DIR=`"$tempExtract`"" -Wait
    Get-ChildItem -Path $tempExtract -Exclude "unins*", "resources" | ForEach-Object {
        Copy-Item -Path $_.FullName -Destination $appDir -Recurse -Force
    }
    Remove-Item -Path $tempExtract -Recurse -Force -ErrorAction SilentlyContinue
} else {
    Write-Host "错误: 未找到 Electron 运行时文件！" -ForegroundColor Red
    exit 1
}

# 2. 组装 resources/app
Write-Host ">> 组装桌面客户端核心静态资源与主进程代码..." -ForegroundColor Green
New-Item -ItemType Directory -Path "$resourcesAppDir\public" -Force | Out-Null

# 复制 Web 资源到 public
Copy-Item -Path "$webBuildDir\*" -Destination "$resourcesAppDir\public" -Recurse -Force

# 确保 flutter_bootstrap.js 注入 canvasKitVariant: full 规则
$bootFile = "$resourcesAppDir\public\flutter_bootstrap.js"
if (Test-Path $bootFile) {
    $bootContent = Get-Content -Path $bootFile -Raw -Encoding UTF8
    if (-not ($bootContent -match 'canvasKitVariant')) {
        $bootContent = $bootContent -replace '_flutter\.loader\.load\(\{', @"
_flutter.loader.load({
  config: {
    hostElement: document.getElementById("app-container"),
    canvasKitBaseUrl: "canvaskit/",
    canvasKitVariant: "full"
  },
"@
        Set-Content -Path $bootFile -Value $bootContent -Encoding UTF8
    }
}

# 复制主进程与配置
Copy-Item -Path "$srcDir\main.js" -Destination "$resourcesAppDir\main.js" -Force
Copy-Item -Path "$srcDir\preload.js" -Destination "$resourcesAppDir\preload.js" -Force
Copy-Item -Path "$srcDir\package.json" -Destination "$resourcesAppDir\package.json" -Force

# 复制应用图标
if (Test-Path "$winRootDir\src\icon.png") {
    Copy-Item -Path "$winRootDir\src\icon.png" -Destination "$resourcesAppDir\icon.png" -Force
} elseif (Test-Path "$rootDir\Virtual_app\assets\images\app_icon.png") {
    Copy-Item -Path "$rootDir\Virtual_app\assets\images\app_icon.png" -Destination "$resourcesAppDir\icon.png" -Force
}

# 确保所有内置 asset 文件（特别是 metadata_default.json 和品牌图标）在 public/assets 和 public/assets/assets 均完整存在
$publicAssetsDir = "$resourcesAppDir\public\assets"
$publicAssetsSubDir = "$resourcesAppDir\public\assets\assets"
New-Item -ItemType Directory -Path $publicAssetsDir -Force | Out-Null
New-Item -ItemType Directory -Path $publicAssetsSubDir -Force | Out-Null

if (Test-Path "$rootDir\Virtual_app\assets") {
    Copy-Item -Path "$rootDir\Virtual_app\assets\*" -Destination $publicAssetsDir -Recurse -Force
    Copy-Item -Path "$rootDir\Virtual_app\assets\*" -Destination $publicAssetsSubDir -Recurse -Force
}

# 3. 为 Virtual.exe 注入官方应用图标与元数据 (消除默认 Electron atom 图标)
if (Test-Path "$scriptDir\rcedit.exe") {
    Write-Host ">> 正在注入 Virtual.exe PE 资源（应用图标、版本号与版权信息）..." -ForegroundColor Green
    & "$scriptDir\rcedit.exe" "$appDir\Virtual.exe" `
        --set-icon "$installerDir\app_icon.ico" `
        --set-version-string "FileDescription" "Virtual" `
        --set-version-string "ProductName" "Virtual" `
        --set-version-string "CompanyName" "Virtual Literature" `
        --set-version-string "LegalCopyright" "2026 Virtual Literature" `
        --set-product-version "1.0.0" `
        --set-file-version "1.0.0"
}

# 4. 创建 Inno Setup 安装包构建脚本
Write-Host ">> 配置 Inno Setup 安装包编译脚本..." -ForegroundColor Green
New-Item -ItemType Directory -Path $releaseDir -Force | Out-Null

$isccCandidates = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "C:\Users\10153\AppData\Local\Programs\Inno Setup 6\ISCC.exe"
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
UninstalledAll=%1 已成功从您的计算机中移除。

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
Write-Host "Windows 桌面端构建流程执行完毕！" -ForegroundColor Cyan
Write-Host "绿色免安装版：$appDir\Virtual.exe" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Cyan
