Add-Type -AssemblyName System.Drawing

$exePath = "D:\Documents\Desktop\Virtual\Virtual_win\dist\Virtual\Virtual.exe"
$setupPath = "D:\Documents\Desktop\Virtual\Virtual_win\Virtual_Setup_v1.0.0.exe"
$outDir = "C:\Users\Administrator\.gemini\antigravity\brain\522bd151-56e0-4958-9e9d-6a211a58785a"

$iconExe = [System.Drawing.Icon]::ExtractAssociatedIcon($exePath)
$iconExe.ToBitmap().Save("$outDir\final_verified_virtual_exe_icon.png", [System.Drawing.Imaging.ImageFormat]::Png)
$iconExe.Dispose()

$iconSetup = [System.Drawing.Icon]::ExtractAssociatedIcon($setupPath)
$iconSetup.ToBitmap().Save("$outDir\final_verified_setup_exe_icon.png", [System.Drawing.Imaging.ImageFormat]::Png)
$iconSetup.Dispose()

Write-Host "Icons extracted successfully."
