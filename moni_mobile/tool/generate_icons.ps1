# Genera el logo de Moni y los iconos de Android e iOS con System.Drawing.
# Uso (desde moni_mobile):  powershell -ExecutionPolicy Bypass -File tool\generate_icons.ps1
#
# El logo es una "m" blanca de trazo grueso sobre un cuadrado verde, con una
# moneda dorada que cae sobre el segundo arco: la "m" de Moni y del dinero.

Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

$green1 = [System.Drawing.Color]::FromArgb(255, 0x16, 0xB9, 0x81)
$green2 = [System.Drawing.Color]::FromArgb(255, 0x0B, 0x7A, 0x55)
$gold   = [System.Drawing.Color]::FromArgb(255, 0xFB, 0xBF, 0x24)
$goldDk = [System.Drawing.Color]::FromArgb(255, 0xD9, 0x8E, 0x04)
$white  = [System.Drawing.Color]::White

function New-RoundedRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = 2 * $r
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}

# Dibuja la "m" y la moneda en un lienzo de 1024 unidades.
function Draw-Glyph($g) {
  $pen = New-Object System.Drawing.Pen($white, 112)
  $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

  $m = New-Object System.Drawing.Drawing2D.GraphicsPath
  $m.AddLine(300, 760, 300, 520)
  $m.AddArc(300, 414, 212, 212, 180, 180)
  $m.AddLine(512, 520, 512, 760)
  $m.StartFigure()
  $m.AddArc(512, 414, 212, 212, 180, 180)
  $m.AddLine(724, 520, 724, 760)
  $g.DrawPath($pen, $m)

  # Moneda
  $cx = 742; $cy = 262; $r = 92
  $g.FillEllipse((New-Object System.Drawing.SolidBrush($gold)), $cx - $r, $cy - $r, 2 * $r, 2 * $r)
  $ring = New-Object System.Drawing.Pen($goldDk, 16)
  $ri = 58
  $g.DrawEllipse($ring, $cx - $ri, $cy - $ri, 2 * $ri, 2 * $ri)
  # Brillo
  $shine = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(200, 255, 255, 255), 14)
  $shine.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $shine.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $g.DrawArc($shine, $cx - 36, $cy - 36, 72, 72, 200, 70)
}

# mode: rounded (Android clasico), square (iOS, sin transparencia),
#       foreground (capa frontal del icono adaptativo de Android)
function Render([int]$size, [string]$mode, [string]$path) {
  $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.Clear([System.Drawing.Color]::Transparent)
  $scale = $size / 1024.0
  $g.ScaleTransform($scale, $scale)

  if ($mode -ne 'foreground') {
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
      (New-Object System.Drawing.PointF(0, 0)), (New-Object System.Drawing.PointF(1024, 1024)), $green1, $green2)
    if ($mode -eq 'square') {
      $g.FillRectangle($grad, 0, 0, 1024, 1024)
    } else {
      $g.FillPath($grad, (New-RoundedRect 40 40 944 944 210))
    }
  } else {
    # El area segura del icono adaptativo es el 61% central (66dp de 108dp).
    $g.TranslateTransform(512, 512)
    $g.ScaleTransform(0.6, 0.6)
    $g.TranslateTransform(-512, -512)
  }
  Draw-Glyph $g
  $g.Dispose()

  $dir = Split-Path -Parent $path
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
  if ($mode -eq 'square') {
    # iOS rechaza iconos con canal alfa.
    $rgb = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g2 = [System.Drawing.Graphics]::FromImage($rgb)
    $g2.DrawImage($bmp, 0, 0, $size, $size)
    $g2.Dispose()
    $rgb.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $rgb.Dispose()
  } else {
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  }
  $bmp.Dispose()
}

# Logo maestro
Render 1024 'rounded' (Join-Path $root 'assets\brand\moni_logo.png')

# Android
$res = Join-Path $root 'android\app\src\main\res'
$android = @{ mdpi = 1; hdpi = 1.5; xhdpi = 2; xxhdpi = 3; xxxhdpi = 4 }
foreach ($k in $android.Keys) {
  $f = $android[$k]
  Render ([int](48 * $f)) 'rounded' (Join-Path $res "mipmap-$k\ic_launcher.png")
  Render ([int](108 * $f)) 'foreground' (Join-Path $res "mipmap-$k\ic_launcher_foreground.png")
}

# iOS
$ios = Join-Path $root 'ios\Runner\Assets.xcassets\AppIcon.appiconset'
Get-ChildItem $ios -Filter 'Icon-App-*.png' | ForEach-Object {
  if ($_.Name -match 'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png') {
    $px = [int][math]::Round([double]$Matches[1] * [int]$Matches[2])
    Render $px 'square' $_.FullName
  }
}
Write-Host 'Iconos generados.'
