# Renders Taskify's PNG app icons: legacy Android launcher icons (Android 7
# and older; newer versions use the vector adaptive icon) and the iOS set.
# The design matches android/app/src/main/res/drawable/ic_launcher_foreground.xml:
# coordinates below are on the same 108-unit canvas.
#
# Run from the project root:  powershell -File tool/make_icons.ps1

Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$teal = [System.Drawing.Color]::FromArgb(0x0F, 0x76, 0x6E)
$amber = [System.Drawing.Color]::FromArgb(0xFB, 0xBF, 0x24)
$white = [System.Drawing.Color]::White

function New-RoundRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function New-RoundPen([System.Drawing.Color]$color, [single]$width) {
    $pen = New-Object System.Drawing.Pen($color, $width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $pen
}

# Draws the icon at $size pixels. $viewMin..$viewMax is the slice of the
# 108-unit canvas that fills the image. -Rounded gives a transparent corner
# (Android legacy); otherwise the square is filled edge to edge (iOS masks it).
function Save-Icon([int]$size, [string]$file, [single]$viewMin, [single]$viewMax, [switch]$Rounded) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $bg = New-Object System.Drawing.SolidBrush($teal)
    if ($Rounded) {
        $g.FillPath($bg, (New-RoundRect 0 0 $size $size ($size * 0.22)))
    } else {
        $g.FillRectangle($bg, 0, 0, $size, $size)
    }

    # Map the 108-unit canvas onto the image.
    $scale = $size / ($viewMax - $viewMin)
    $g.ScaleTransform($scale, $scale)
    $g.TranslateTransform(-$viewMin, -$viewMin)

    $box = New-RoundRect 33 39 36 36 8
    $g.DrawPath((New-Object System.Drawing.Pen($white, 6)), $box)
    $tick = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF(43, 57)),
        (New-Object System.Drawing.PointF(51, 65)),
        (New-Object System.Drawing.PointF(75, 36))
    )
    # A flat-ended halo where the tick leaves the box, so it cuts a clean,
    # straight gap through the outline.
    $g.DrawLine((New-Object System.Drawing.Pen($teal, 16)), 57, 57.75, 75, 36)
    $g.DrawLines((New-RoundPen $amber 8), $tick)

    $g.Dispose()
    $full = Join-Path $root $file
    if ($Rounded) {
        $bmp.Save($full, [System.Drawing.Imaging.ImageFormat]::Png)
    } else {
        # The App Store rejects icons with an alpha channel.
        $flat = $bmp.Clone((New-Object System.Drawing.Rectangle(0, 0, $size, $size)), [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $flat.Save($full, [System.Drawing.Imaging.ImageFormat]::Png)
        $flat.Dispose()
    }
    $bmp.Dispose()
    Write-Output "$file ($size px)"
}

$android = @{ mdpi = 48; hdpi = 72; xhdpi = 96; xxhdpi = 144; xxxhdpi = 192 }
foreach ($density in $android.Keys) {
    Save-Icon $android[$density] "android/app/src/main/res/mipmap-$density/ic_launcher.png" 14 94 -Rounded
}

$ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
$iosSizes = @(
    @('20x20@1x', 20), @('20x20@2x', 40), @('20x20@3x', 60),
    @('29x29@1x', 29), @('29x29@2x', 58), @('29x29@3x', 87),
    @('40x40@1x', 40), @('40x40@2x', 80), @('40x40@3x', 120),
    @('60x60@2x', 120), @('60x60@3x', 180),
    @('76x76@1x', 76), @('76x76@2x', 152),
    @('83.5x83.5@2x', 167), @('1024x1024@1x', 1024)
)
foreach ($s in $iosSizes) {
    Save-Icon $s[1] "$ios/Icon-App-$($s[0]).png" 10 98
}
