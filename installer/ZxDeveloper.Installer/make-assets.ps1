<#
  Builds the installer assets into OutDir; run by the .wixproj before each build (target GenerateInstallerAssets).
  - splash.bmp  493x312: the application splash, full page of the first dialog.
  - dialog.bmp  493x312: WixUIDialogBmp (exit, maintenance... pages): splash strip on the left, white on the right,
                where WiX writes black text.
  - banner.bmp  493x58:  WixUIBannerBmp (top of the inner pages): white, with the small application icon on the right.
  - author.bmp: picture of the Mendikat page.
  - button-web.bmp, button-donate.<lang>.bmp: faces of the web and donation buttons.
  - licencia.<lang>.rtf: the licence texts (License\licencia.<lang>.txt, UTF-8) as RTF for the licence page.
    Text format: "# " title, "## " heading, other lines are paragraphs.
  This script is ASCII on purpose: Windows PowerShell reads a BOM-less script as ANSI.
#>
param(
    [Parameter(Mandatory)] [string] $Splash,
    [Parameter(Mandatory)] [string] $Icon,
    [Parameter(Mandatory)] [string] $Author,
    [Parameter(Mandatory)] [string] $LicenseDir,
    [Parameter(Mandatory)] [string] $OutDir
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $OutDir | Out-Null

$source = [System.Drawing.Image]::FromFile((Resolve-Path $Splash))
try {
    # Creates a white bitmap, lets $draw paint on it and saves it as BMP.
    function New-Asset([int] $width, [int] $height, [scriptblock] $draw, [string] $name) {
        $bitmap = New-Object System.Drawing.Bitmap $width, $height, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.Clear([System.Drawing.Color]::White)
        & $draw $graphics
        $graphics.Dispose()
        $bitmap.Save((Join-Path $OutDir $name), [System.Drawing.Imaging.ImageFormat]::Bmp)
        $bitmap.Dispose()
    }
    # Draws the region (sx, sy, sw, sh) of the splash into the target rectangle.
    function Copy-Region($graphics, [int] $tx, [int] $ty, [int] $tw, [int] $th, [int] $sx, [int] $sy, [int] $sw, [int] $sh) {
        $graphics.DrawImage($source, (New-Object System.Drawing.Rectangle $tx, $ty, $tw, $th),
            (New-Object System.Drawing.Rectangle $sx, $sy, $sw, $sh), [System.Drawing.GraphicsUnit]::Pixel)
    }

    $w = $source.Width; $h = $source.Height
    # Full page: whole width, centred band with the page proportions.
    $bandHeight = [int]($w * 312 / 493)
    New-Asset 493 312 { param($g) Copy-Region $g 0 0 493 312 0 ([int](($h - $bandHeight) / 2)) $w $bandHeight } 'splash.bmp'

    # Left strip with the boy at the Spectrum, 164 px wide like the standard WiX bitmap.
    $stripHeight = $h
    $stripWidth = [int]($stripHeight * 164 / 312)
    New-Asset 493 312 { param($g) Copy-Region $g 0 0 164 312 ([int]($w * 0.08)) 0 $stripWidth $stripHeight } 'dialog.bmp'

    # Banner: white, with only the small application icon at the right edge, clear of the page title and description.
    $iconImage = (New-Object System.Drawing.Icon ((Resolve-Path $Icon).Path), 256, 256).ToBitmap()
    try {
        New-Asset 493 58 { param($g) $g.DrawImage($iconImage, (New-Object System.Drawing.Rectangle 443, 8, 42, 42)) } 'banner.bmp'
    }
    finally {
        $iconImage.Dispose()
    }
}
finally {
    $source.Dispose()
}

# Picture of the Mendikat page, at the pixel size of its control (1 dialog unit = 4/3 px) and on the dialog grey, so
# transparent corners blend in.
function Save-Picture([string] $path, [int] $width, [int] $height, [string] $name) {
    $image = [System.Drawing.Image]::FromFile((Resolve-Path $path))
    $bitmap = New-Object System.Drawing.Bitmap $width, $height, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.Clear([System.Drawing.Color]::FromArgb(240, 240, 240))
        # Fit inside, keeping proportions, centred
        $scale = [Math]::Min($width / $image.Width, $height / $image.Height)
        $pw = [int]($image.Width * $scale); $ph = [int]($image.Height * $scale)
        $graphics.DrawImage($image, (New-Object System.Drawing.Rectangle ([int](($width - $pw) / 2)), ([int](($height - $ph) / 2)), $pw, $ph))
        $bitmap.Save((Join-Path $OutDir $name), [System.Drawing.Imaging.ImageFormat]::Bmp)
    }
    finally {
        $graphics.Dispose(); $bitmap.Dispose(); $image.Dispose()
    }
}
Save-Picture $Author 88 88 'author.bmp'

# Faces of the big buttons of the Mendikat page, at the pixel size of the control (1 dialog unit = 4/3 px): coloured
# background, white Segoe MDL2 icon and bold text, centred; the text shrinks until it fits. Bitmaps because MSI button
# texts are Windows-1252 (no heart symbol).
function Save-ButtonFace([string] $glyph, [string] $text, [System.Drawing.Color] $back, [int] $width, [int] $height, [string] $name) {
    $bitmap = New-Object System.Drawing.Bitmap $width, $height, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $iconFont = New-Object System.Drawing.Font 'Segoe MDL2 Assets', 16, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $format = [System.Drawing.StringFormat]::GenericTypographic
    $gap = 10
    $textFont = $null
    try {
        $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $graphics.Clear($back)
        $iconSize = $graphics.MeasureString($glyph, $iconFont, 1000, $format)
        for ($size = 15; ; $size--) {
            if ($textFont) { $textFont.Dispose() }
            $textFont = New-Object System.Drawing.Font 'Segoe UI', $size, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
            $textSize = $graphics.MeasureString($text, $textFont, 1000, $format)
            if ($size -le 11 -or $iconSize.Width + $gap + $textSize.Width -le $width - 16) { break }
        }
        $x = ($width - $iconSize.Width - $gap - $textSize.Width) / 2
        $brush = [System.Drawing.Brushes]::White
        $graphics.DrawString($glyph, $iconFont, $brush, $x, ($height - $iconSize.Height) / 2 + 1, $format)
        $graphics.DrawString($text, $textFont, $brush, $x + $iconSize.Width + $gap, ($height - $textSize.Height) / 2, $format)
        $bitmap.Save((Join-Path $OutDir $name), [System.Drawing.Imaging.ImageFormat]::Bmp)
    }
    finally {
        if ($textFont) { $textFont.Dispose() }
        $iconFont.Dispose(); $graphics.Dispose(); $bitmap.Dispose()
    }
}
$globe = [string][char]0xE774; $heart = [string][char]0xEB52
$blue = [System.Drawing.Color]::FromArgb(0, 103, 192)
$red = [System.Drawing.Color]::FromArgb(200, 40, 60)
# Mendikat page: 250x26 dialog units
Save-ButtonFace $globe 'https://www.mendikat.net' $blue 333 35 'button-web.bmp'
# Non-ASCII letters as char codes (see the note at the top).
$donate = @{
    es = "$([char]0xA1)Dona ahora!"
    en = 'Donate now!'
}
foreach ($language in $donate.Keys) { Save-ButtonFace $heart $donate[$language] $red 333 35 "button-donate.$language.bmp" }

# RTF: Windows-1252 escapes, Segoe UI 9 pt.
$cp1252 = [System.Text.Encoding]::GetEncoding(1252)
function ConvertTo-RtfText([string] $text) {
    $builder = New-Object System.Text.StringBuilder
    foreach ($char in $text.ToCharArray()) {
        switch ($char) {
            '\' { [void]$builder.Append('\\') }
            '{' { [void]$builder.Append('\{') }
            '}' { [void]$builder.Append('\}') }
            default {
                if ([int]$char -lt 128) { [void]$builder.Append($char) }
                else {
                    $bytes = $cp1252.GetBytes([string]$char)
                    [void]$builder.Append(('\''{0:x2}' -f $bytes[0]))
                }
            }
        }
    }
    $builder.ToString()
}
Get-ChildItem $LicenseDir -Filter 'licencia.*.txt' | ForEach-Object {
    $rtf = New-Object System.Text.StringBuilder
    [void]$rtf.Append('{\rtf1\ansi\ansicpg1252\deff0{\fonttbl{\f0\fswiss Segoe UI;}}\viewkind4\uc1\f0\fs18' + "`r`n")
    foreach ($line in [System.IO.File]::ReadAllLines($_.FullName, [System.Text.Encoding]::UTF8)) {
        if ($line.Trim() -eq '') { continue }
        if ($line.StartsWith('# ')) { [void]$rtf.Append('\pard\sa160\b\fs24 ' + (ConvertTo-RtfText $line.Substring(2)) + '\b0\fs18\par' + "`r`n") }
        elseif ($line.StartsWith('## ')) { [void]$rtf.Append('\pard\sb120\sa40\b ' + (ConvertTo-RtfText $line.Substring(3)) + '\b0\par' + "`r`n") }
        else { [void]$rtf.Append('\pard\sa80 ' + (ConvertTo-RtfText $line) + '\par' + "`r`n") }
    }
    [void]$rtf.Append('}')
    [System.IO.File]::WriteAllText((Join-Path $OutDir ($_.BaseName + '.rtf')), $rtf.ToString(), [System.Text.Encoding]::ASCII)
}
