# show.ps1 -Image <png> -X <left> -Y <top>: a borderless, topmost window showing one image at 1:1
# pixels (process is DPI aware), so the harness knows exactly where every pixel of it is on screen.
param([string]$Image, [int]$X, [int]$Y)
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Dpi { [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v); }
"@
[Dpi]::SetProcessDpiAwarenessContext([IntPtr]-4) | Out-Null
$img = [System.Drawing.Image]::FromFile($Image)
$f = New-Object System.Windows.Forms.Form
$f.FormBorderStyle = "None"; $f.StartPosition = "Manual"; $f.TopMost = $true; $f.ShowInTaskbar = $false
$f.Location = New-Object System.Drawing.Point($X, $Y); $f.ClientSize = $img.Size; $f.AutoScaleMode = "None"
$pb = New-Object System.Windows.Forms.PictureBox; $pb.Dock = "Fill"; $pb.Image = $img; $pb.SizeMode = "Normal"
$f.Controls.Add($pb); $f.Text = "e2e-image"
[System.Windows.Forms.Application]::Run($f)
