# lib.ps1: helpers shared by core.ps1 and feat.ps1 (dot-sourced; needs $Bin, $Out, $Here).
$P = Join-Path $Out "profile"
Remove-Item -Recurse -Force $P -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path "$P\appdata", "$P\recordings", "$P\export" | Out-Null
$Res = Join-Path $Out "e2e.tsv"
"step`tverdict`tchecks`terrors" | Set-Content $Res

Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class In {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
[In]::SetProcessDPIAware() | Out-Null
$B = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$SW = $B.Width; $SH = $B.Height
"display ${SW}x${SH}" | Tee-Object -FilePath (Join-Path $Out "run.log")

function Shot($name) {
  $bmp = New-Object System.Drawing.Bitmap $SW, $SH
  $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $bmp.Size)
  $bmp.Save((Join-Path $Out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
}
# Typed: a bare negative argument (Drag -1500 ...) arrives as a string, and "-1500" + 75 concatenates.
function Drag([int]$x0, [int]$y0, [int]$x1, [int]$y1) {
  [In]::SetCursorPos($x0, $y0); Start-Sleep -Milliseconds 80
  [In]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
  for ($s = 1; $s -le 8; $s++) { [In]::SetCursorPos($x0 + ($x1 - $x0) * $s / 8, $y0 + ($y1 - $y0) * $s / 8); Start-Sleep -Milliseconds 20 }
  Start-Sleep -Milliseconds 100; [In]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
}
function Click($x, $y) { [In]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 80; [In]::mouse_event(0x0002,0,0,0,[UIntPtr]::Zero); Start-Sleep -Milliseconds 60; [In]::mouse_event(0x0004,0,0,0,[UIntPtr]::Zero) }
function Key($vk, [byte[]]$mods = @()) {
  foreach ($m in $mods) { [In]::keybd_event($m, 0, 0, [UIntPtr]::Zero) }
  [In]::keybd_event($vk, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40; [In]::keybd_event($vk, 0, 2, [UIntPtr]::Zero)
  foreach ($m in $mods) { [In]::keybd_event($m, 0, 2, [UIntPtr]::Zero) }
}
function Store([string[]]$extra) { & python "$Here\steps.py" store "$P\store" ("screenshot_output.exportPath=" + (ConvertTo-Json "$P\export")) @extra }
$script:App = $null; $script:Log = $null; $script:Step = $null
function Launch($step, [hashtable]$envs = @{}) {
  $script:Step = $step; $script:Log = Join-Path $Out "$step.log"; Set-Content -Path "$P\.launched" -Value (Get-Date -Format o)
  $env:CAP_GPUI_APP_DATA_DIR = "$P\appdata"; $env:CAP_GPUI_TAURI_STORE = "$P\store"; $env:CAP_GPUI_RECORDINGS_DIR = "$P\recordings"
  $env:RUST_LOG = "info"; $env:NO_COLOR = "1"
  foreach ($k in $envs.Keys) { Set-Item -Path "env:$k" -Value $envs[$k] }
  $script:App = Start-Process -FilePath $Bin -PassThru -RedirectStandardOutput $script:Log -RedirectStandardError "$($script:Log).err"
  foreach ($k in $envs.Keys) { Remove-Item -Path "env:$k" -ErrorAction SilentlyContinue }
}
function Stop-App { if ($script:App) { Stop-Process -Id $script:App.Id -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1 } }
function WaitLog($text, $secs = 10) { for ($i = 0; $i -lt $secs * 10; $i++) { if ((Test-Path $script:Log) -and (Select-String -Path $script:Log, "$($script:Log).err" -SimpleMatch $text -Quiet -ErrorAction SilentlyContinue)) { return $true }; Start-Sleep -Milliseconds 100 }; return $false }
function Check([string[]]$exp) {
  # The app may log to stdout or stderr depending on the build; check both.
  $all = "$($script:Log).all"; Get-Content $script:Log, "$($script:Log).err" -ErrorAction SilentlyContinue | Set-Content $all
  $row = & python "$Here\steps.py" check $script:Step $P $all @exp; $row | Add-Content $Res; $row }

