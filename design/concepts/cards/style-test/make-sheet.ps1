# Builds sheet.png (3x3, styles as rows) and sheet-small.png (same at in-hand card size).
# Run: powershell -NoProfile -File make-sheet.ps1
Add-Type -AssemblyName System.Drawing
$root = $PSScriptRoot
$styles = @(@('painterly','A  Painterly (arena concept)'), @('flat','B  Bold flat colour + ink'), @('dark','C  Dark dramatic close-up'))
$cards  = @(@('pounce','Pounce (attack)'), @('hop','Hop (climb)'), @('brace','Brace (block)'))

function Make($cw, $ch, $out, $fontSize) {
  $label = 260 * $cw / 310; $head = 40 * $ch / 435; $pad = 10
  $W = [int]($label + 3 * ($cw + $pad) + $pad); $H = [int]($head + 3 * ($ch + $pad) + $pad)
  $bmp = New-Object System.Drawing.Bitmap $W, $H
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
  $g.Clear([System.Drawing.Color]::FromArgb(24, 20, 28))
  $f = New-Object System.Drawing.Font 'Segoe UI', $fontSize, ([System.Drawing.FontStyle]::Bold)
  $b = [System.Drawing.Brushes]::White
  for ($c = 0; $c -lt 3; $c++) { $g.DrawString($cards[$c][1], $f, $b, [float]($label + $pad + $c * ($cw + $pad)), [float]4) }
  for ($r = 0; $r -lt 3; $r++) {
    $y = $head + $pad + $r * ($ch + $pad)
    $rect = New-Object System.Drawing.RectangleF 6, $y, ($label - 8), $ch
    $g.DrawString($styles[$r][1], $f, $b, $rect)
    for ($c = 0; $c -lt 3; $c++) {
      $p = Join-Path $root ("{0}\{1}.png" -f $styles[$r][0], $cards[$c][0])
      $im = [System.Drawing.Image]::FromFile($p)
      $g.DrawImage($im, [int]($label + $pad + $c * ($cw + $pad)), [int]$y, [int]$cw, [int]$ch)
      $im.Dispose()
    }
  }
  $bmp.Save((Join-Path $root $out), [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
}
Make 310 413 'sheet.png' 16
Make 120 160 'sheet-small.png' 8
