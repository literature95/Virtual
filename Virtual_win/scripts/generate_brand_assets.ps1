Add-Type -AssemblyName System.Drawing

function Create-StarPath([float]$cx, [float]$cy, [float]$r, [float]$f = 0.52) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $c1 = $r * (1.0 - $f)

    # Top to Right
    $p0 = New-Object System.Drawing.PointF $cx, ($cy - $r)
    $cp1 = New-Object System.Drawing.PointF $cx, ($cy - $c1)
    $cp2 = New-Object System.Drawing.PointF ($cx + $c1), $cy
    $p1 = New-Object System.Drawing.PointF ($cx + $r), $cy
    $path.AddBezier($p0, $cp1, $cp2, $p1)

    # Right to Bottom
    $cp3 = New-Object System.Drawing.PointF ($cx + $c1), $cy
    $cp4 = New-Object System.Drawing.PointF $cx, ($cy + $c1)
    $p2 = New-Object System.Drawing.PointF $cx, ($cy + $r)
    $path.AddBezier($p1, $cp3, $cp4, $p2)

    # Bottom to Left
    $cp5 = New-Object System.Drawing.PointF $cx, ($cy + $c1)
    $cp6 = New-Object System.Drawing.PointF ($cx - $c1), $cy
    $p3 = New-Object System.Drawing.PointF ($cx - $r), $cy
    $path.AddBezier($p2, $cp5, $cp6, $p3)

    # Left to Top
    $cp7 = New-Object System.Drawing.PointF ($cx - $c1), $cy
    $cp8 = New-Object System.Drawing.PointF $cx, ($cy - $c1)
    $path.AddBezier($p3, $cp7, $cp8, $p0)

    $path.CloseFigure()
    return $path
}

function Create-RoundedRectPath([System.Drawing.RectangleF]$rect, [float]$radius) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $diameter = $radius * 2
    $arc = New-Object System.Drawing.RectangleF $rect.X, $rect.Y, $diameter, $diameter

    $path.AddArc($arc, 180, 90)
    $arc.X = $rect.Right - $diameter
    $path.AddArc($arc, 270, 90)
    $arc.Y = $rect.Bottom - $diameter
    $path.AddArc($arc, 0, 90)
    $arc.X = $rect.Left
    $path.AddArc($arc, 90, 90)

    $path.CloseFigure()
    return $path
}

function Generate-BrandBitmap([int]$size) {
    $scale = $size / 512.0
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $margin = 20.0 * $scale
    $rect = New-Object System.Drawing.RectangleF $margin, $margin, ($size - 2 * $margin), ($size - 2 * $margin)
    $radius = 120.0 * $scale
    $squircle = Create-RoundedRectPath $rect $radius

    $pStart = New-Object System.Drawing.PointF $margin, $margin
    $pEnd = New-Object System.Drawing.PointF ($size - $margin), ($size - $margin)
    $cStart = [System.Drawing.Color]::FromArgb(255, 128, 55, 238)  # #8037EE
    $cEnd = [System.Drawing.Color]::FromArgb(255, 192, 38, 222)    # #C026DE
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $pStart, $pEnd, $cStart, $cEnd

    $g.FillPath($brush, $squircle)

    $star1 = Create-StarPath (202.0 * $scale) (276.0 * $scale) (112.0 * $scale) 0.52
    $star2 = Create-StarPath (342.0 * $scale) (184.0 * $scale) (58.0 * $scale) 0.52
    $star3 = Create-StarPath (340.0 * $scale) (348.0 * $scale) (48.0 * $scale) 0.52

    $whiteBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
    $g.FillPath($whiteBrush, $star1)
    $g.FillPath($whiteBrush, $star2)
    $g.FillPath($whiteBrush, $star3)

    $whiteBrush.Dispose()
    $brush.Dispose()
    $g.Dispose()

    return $bmp
}

# 1. 生成 512x512 高清品牌图标并保存至所有目标目录
$scriptDir = $PSScriptRoot
$winRootDir = (Get-Item "$scriptDir\..").FullName
$rootDir = (Get-Item "$winRootDir\..").FullName

$logo512 = Generate-BrandBitmap 512

$targetPngs = @(
    "$rootDir\Virtual_app\assets\images\app_icon_square.png",
    "$rootDir\Virtual_app\assets\images\app_icon.png",
    "$rootDir\Virtual_app\assets\images\app_icon_grad.png",
    "$winRootDir\src\icon.png"
)

foreach ($target in $targetPngs) {
    $parent = Split-Path $target -Parent
    if (-not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $logo512.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host "[PNG] 已更新品牌图标: $target" -ForegroundColor Green
}

# 2. 生成多尺寸 Windows .ico 图标 (256, 128, 64, 48, 32, 16)
function Export-MultiSizeIco([string]$outIcoPath) {
    $sizes = @(256, 128, 64, 48, 32, 16)
    $pngStreams = @()

    foreach ($sz in $sizes) {
        $bmp = Generate-BrandBitmap $sz
        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        $pngStreams += $ms
    }

    $fs = New-Object System.IO.FileStream $outIcoPath, ([System.IO.FileMode]::Create), ([System.IO.FileAccess]::Write)
    $bw = New-Object System.IO.BinaryWriter $fs

    # ICONDIR
    $bw.Write([uint16]0) # Reserved
    $bw.Write([uint16]1) # Type (1=Icon)
    $bw.Write([uint16]$sizes.Count) # Count

    $offset = 6 + ($sizes.Count * 16)

    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $sz = $sizes[$i]
        $wByte = if ($sz -ge 256) { [byte]0 } else { [byte]$sz }
        $hByte = if ($sz -ge 256) { [byte]0 } else { [byte]$sz }
        $len = [uint32]$pngStreams[$i].Length

        $bw.Write($wByte) # Width
        $bw.Write($hByte) # Height
        $bw.Write([byte]0) # Color count
        $bw.Write([byte]0) # Reserved
        $bw.Write([uint16]1) # Planes
        $bw.Write([uint16]32) # Bit count
        $bw.Write($len) # Bytes in resource
        $bw.Write([uint32]$offset) # Image offset

        $offset += $len
    }

    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $bytes = $pngStreams[$i].ToArray()
        $bw.Write($bytes, 0, $bytes.Length)
        $pngStreams[$i].Dispose()
    }

    $bw.Close()
    $fs.Close()
    Write-Host "[ICO] 已生成多尺寸标准 Windows 图标: $outIcoPath" -ForegroundColor Green
}

$icoPath = "$winRootDir\installer\app_icon.ico"
Export-MultiSizeIco $icoPath

# 3. 生成 Inno Setup 向导视觉素材 (wizard_large.bmp 164x314, wizard_small.bmp 55x55)
function Generate-WizardLargeBmp([string]$outPath) {
    $width = 164
    $height = 314
    $bmp = New-Object System.Drawing.Bitmap $width, $height, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    # 背景深色渐变 (现代暗黑科技质感 #12131A -> #221634)
    $p1 = New-Object System.Drawing.Point 0, 0
    $p2 = New-Object System.Drawing.Point 0, $height
    $cTop = [System.Drawing.Color]::FromArgb(255, 18, 19, 26)
    $cBottom = [System.Drawing.Color]::FromArgb(255, 34, 22, 52)
    $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $p1, $p2, $cTop, $cBottom
    $g.FillRectangle($bgBrush, 0, 0, $width, $height)
    $bgBrush.Dispose()

    # 绘制品牌 Logo (尺寸 76x76, 位于上半部分居中)
    $logoSz = 76
    $logoBmp = Generate-BrandBitmap $logoSz
    $logoX = ($width - $logoSz) / 2
    $logoY = 56
    $g.DrawImage($logoBmp, [int]$logoX, [int]$logoY, $logoSz, $logoSz)
    $logoBmp.Dispose()

    # 绘制应用名称与标语
    $titleFont = [System.Drawing.Font]::new("Microsoft YaHei", [float]14.0, [System.Drawing.FontStyle]::Bold)
    $subFont = [System.Drawing.Font]::new("Microsoft YaHei", [float]8.5, [System.Drawing.FontStyle]::Regular)

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center

    $whiteBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
    $subBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 170, 160, 200))

    $g.DrawString("Virtual", $titleFont, $whiteBrush, [float]($width / 2), [float]($logoY + $logoSz + 16), $sf)
    $g.DrawString("桌面智能交互体验", $subFont, $subBrush, [float]($width / 2), [float]($logoY + $logoSz + 42), $sf)

    $titleFont.Dispose()
    $subFont.Dispose()
    $whiteBrush.Dispose()
    $subBrush.Dispose()
    $sf.Dispose()
    $g.Dispose()

    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Bmp)
    $bmp.Dispose()
    Write-Host "[BMP] 已生成向导主图: $outPath" -ForegroundColor Green
}

function Generate-WizardSmallBmp([string]$outPath) {
    $width = 55
    $height = 55
    $bmp = New-Object System.Drawing.Bitmap $width, $height, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    # 背景色 (浅灰/微亮适配 Inno modern 顶栏)
    $g.Clear([System.Drawing.Color]::FromArgb(255, 245, 246, 250))

    # 绘制品牌 Logo (42x42)
    $logoSz = 42
    $logoBmp = Generate-BrandBitmap $logoSz
    $x = ($width - $logoSz) / 2
    $y = ($height - $logoSz) / 2
    $g.DrawImage($logoBmp, [int]$x, [int]$y, $logoSz, $logoSz)
    $logoBmp.Dispose()
    $g.Dispose()

    $bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Bmp)
    $bmp.Dispose()
    Write-Host "[BMP] 已生成向导副图: $outPath" -ForegroundColor Green
}

Generate-WizardLargeBmp "$winRootDir\installer\wizard_large.bmp"
Generate-WizardSmallBmp "$winRootDir\installer\wizard_small.bmp"
Write-Host "所有品牌视觉与图标素材生成完毕！" -ForegroundColor Cyan
