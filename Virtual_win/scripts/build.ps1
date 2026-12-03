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

if (-not (Test-Path "$webBuildDir\index.html")) {
    Write-Host "警告: $webBuildDir\index.html 不存在，正在构建 Flutter Web..." -ForegroundColor Yellow
    Push-Location "$rootDir\Virtual_app"
    flutter build web --release --no-web-resources-cdn
    Pop-Location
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
if (Test-Path "$rootDir\Virtual_app\assets\images\app_icon.png") {
    Copy-Item -Path "$rootDir\Virtual_app\assets\images\app_icon.png" -Destination "$resourcesAppDir\icon.png" -Force
}
if (Test-Path "$rootDir\Virtual_app\windows\runner\resources\app_icon.ico") {
    Copy-Item -Path "$rootDir\Virtual_app\windows\runner\resources\app_icon.ico" -Destination "$installerDir\app_icon.ico" -Force
}

# 3. 创建 Inno Setup 安装包构建脚本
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
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\Virtual.exe

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "$appDir\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Virtual"; Filename: "{app}\Virtual.exe"; IconFilename: "{app}\Virtual.exe"
Name: "{autodesktop}\Virtual"; Filename: "{app}\Virtual.exe"; Tasks: desktopicon; IconFilename: "{app}\Virtual.exe"

[Run]
Filename: "{app}\Virtual.exe"; Description: "{cm:LaunchProgram,Virtual}"; Flags: nowait postinstall skipifsilent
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
