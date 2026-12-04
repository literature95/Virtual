$screenshotPath = "C:\Users\Administrator\.gemini\antigravity\brain\522bd151-56e0-4958-9e9d-6a211a58785a\final_verified_runtime_screenshot.png"
if (Test-Path $screenshotPath) { 
    Remove-Item $screenshotPath -Force 
}

$env:SCREENSHOT_PATH = $screenshotPath
$p = Start-Process -FilePath "D:\Documents\Desktop\Virtual\Virtual_win\dist\Virtual\Virtual.exe" -PassThru
$p.WaitForExit(15000)

if (Test-Path $screenshotPath) {
    Write-Host "Screenshot captured successfully!"
} else {
    Write-Host "Screenshot file not found."
}
