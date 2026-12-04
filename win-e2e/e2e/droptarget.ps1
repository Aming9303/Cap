# droptarget.ps1 -Log <file> -X -Y -W -H: a topmost window that accepts file drops and appends every
# dropped path (CF_HDROP) to <Log>, one per line.
param([string]$Log, [int]$X, [int]$Y, [int]$W = 400, [int]$H = 300)
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Dpi2 { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
"@
[Dpi2]::SetProcessDPIAware() | Out-Null
$f = New-Object System.Windows.Forms.Form
$f.Text = "e2e-drop"; $f.StartPosition = "Manual"; $f.TopMost = $true; $f.AllowDrop = $true; $f.AutoScaleMode = "None"
$f.Tag = $Log
$f.Location = New-Object System.Drawing.Point($X, $Y); $f.Size = New-Object System.Drawing.Size($W, $H); $f.BackColor = "LightYellow"
$f.Add_DragEnter({ param($s, $e) Add-Content -Path $s.Tag -Value "ENTER formats=$($e.Data.GetFormats() -join ',')"; if ($e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $e.Effect = [System.Windows.Forms.DragDropEffects]::Copy } })
$f.Add_DragDrop({ param($s, $e)
  $files = $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
  if (-not $files) { Add-Content -Path $s.Tag -Value "NOFILES formats=$($e.Data.GetFormats() -join ',')"; return }
  foreach ($p in $files) { Add-Content -Path $s.Tag -Value $p } })
[System.Windows.Forms.Application]::Run($f)
