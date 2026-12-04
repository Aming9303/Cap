# viewer.ps1 -Image <png>: a borderless window over the whole primary display holding a scrollable panel
# with <png> at 1:1 at its top-left. Mouse wheel over it scrolls it like any app.
param([string]$Image)
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Dpi3 { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
"@
[Dpi3]::SetProcessDPIAware() | Out-Null
$img = [System.Drawing.Image]::FromFile($Image)
$f = New-Object System.Windows.Forms.Form
$f.FormBorderStyle = "None"; $f.StartPosition = "Manual"; $f.TopMost = $true; $f.AutoScaleMode = "None"; $f.Text = "e2e-viewer"
$f.Bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$panel = New-Object System.Windows.Forms.Panel; $panel.Dock = "Fill"; $panel.AutoScroll = $true; $panel.BackColor = "White"
$pb = New-Object System.Windows.Forms.PictureBox; $pb.Image = $img; $pb.SizeMode = "AutoSize"; $pb.Location = New-Object System.Drawing.Point(0, 0)
$panel.Controls.Add($pb); $f.Controls.Add($panel)
$f.Add_Shown({ $panel.Focus() | Out-Null })
[System.Windows.Forms.Application]::Run($f)
