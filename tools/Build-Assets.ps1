# Renders the XAML logos to assets/logo.png (512 px) and assets/logo.ico (16-256 px, PNG frames).
# Under 32 px the simplified logo is used, as PLAN.md section 7 asks.
$root = Split-Path -Parent $PSScriptRoot
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$win = [Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $root 'xaml/MainWindow.xaml'), [Text.Encoding]::UTF8))

function ConvertTo-PngBytes([Windows.Media.ImageSource]$Image, [int]$Size) {
    $dv = [Windows.Media.DrawingVisual]::new()
    $dc = $dv.RenderOpen()
    $dc.DrawImage($Image, [Windows.Rect]::new(0, 0, $Size, $Size))
    $dc.Close()
    $bmp = [Windows.Media.Imaging.RenderTargetBitmap]::new($Size, $Size, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($dv)
    $enc = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $ms = [IO.MemoryStream]::new()
    $enc.Save($ms)
    , $ms.ToArray()
}

[IO.File]::WriteAllBytes((Join-Path $root 'assets/logo.png'), (ConvertTo-PngBytes $win.Resources['Logo'] 512))

# ICO = 6-byte header + 16-byte directory entry per image + PNG data (supported since Windows Vista).
$sizes = 16, 24, 32, 48, 64, 128, 256
$images = foreach ($s in $sizes) { , (ConvertTo-PngBytes $win.Resources[$(if ($s -lt 32) { 'LogoSmall' } else { 'Logo' })] $s) }
$ms = [IO.MemoryStream]::new()
$w = [IO.BinaryWriter]::new($ms)
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $dim = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }   # 0 means 256 in the ICO format
    $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($img in $images) { $w.Write($img) }
$w.Flush()
[IO.File]::WriteAllBytes((Join-Path $root 'assets/logo.ico'), $ms.ToArray())
Write-Output "assets/logo.png and assets/logo.ico written"
