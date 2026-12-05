# Delegate to official Python asset generator using the real App brand logo
$pyScript = Join-Path $PSScriptRoot "generate_brand_assets.py"
& py $pyScript
if ($LASTEXITCODE -ne 0) {
    Write-Error "generate_brand_assets.py failed with exit code $LASTEXITCODE"
    exit $LASTEXITCODE
}
