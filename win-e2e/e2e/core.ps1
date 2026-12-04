# windows.ps1 -Bin <cap-gpui.exe> -Out <dir>: end-to-end screenshot run on a Windows desktop session
# (hosted windows-2022 or an EC2/Azure console box). Same steps as linux.sh. Entry points use
# CAP_GPUI_AUTO_HOTKEY; drags/clicks are real input via SetCursorPos + mouse_event; Ctrl+S via
# keybd_event. The app is started through Start-Process (a Git Bash launch never reaches the
# interactive desktop on the hosted runner).
param([string]$Bin, [string]$Out)
$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
. "$Here\lib.ps1"
$txt = Join-Path $Out "text-target.txt"
"The quick brown fox jumps over the lazy dog 0123456789`r`nCapture text harness line two: Screenshots stay fast" | Set-Content $txt
$note = Start-Process notepad -ArgumentList $txt -PassThru; Start-Sleep 2

Store @(); Launch "full" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotDisplay" }; WaitLog "screenshot captured" 25 | Out-Null; Start-Sleep 2; Shot "full-card"
Check @("bundle", "file:png", "size:${SW}x${SH}", "log:screenshot captured", "log:screenshot saved"); Stop-App

Store @(); Launch "area" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotArea" }; Start-Sleep 4; Shot "area-picker"; Drag 600 300 1000 600
WaitLog "screenshot captured" 10 | Out-Null; Start-Sleep 2; Shot "area-card"; Check @("file:png", "size:400x300~6", "log:screenshot captured"); Stop-App

Store @(); Launch "prev" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotPreviousArea" }; WaitLog "screenshot captured" 12 | Out-Null; Start-Sleep 1
Check @("file:png", "size:400x300~6", "log:screenshot captured"); Stop-App

Store @(); Launch "window" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotWindow" }; Start-Sleep 4
$r = (Get-Process -Id $note.Id).MainWindowHandle; [In]::SetCursorPos(400, 300); Start-Sleep -Milliseconds 600; Shot "window-picker"; Click 400 300
WaitLog "screenshot captured" 10 | Out-Null; Start-Sleep 2; Check @("file:png", "log:screenshot captured"); Stop-App

Store @("screenshotCapture.selfTimerSeconds=3"); Launch "timer" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotSelfTimer" }; Start-Sleep 4; Drag 600 300 900 500
Start-Sleep 1; Shot "timer-countdown"; WaitLog "screenshot captured" 8 | Out-Null; Start-Sleep 2; Check @("file:png", "log:self-timer fired"); Stop-App

Store @(); Launch "aio" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotAllInOne" }; Start-Sleep 4; Shot "aio-hud"; Drag 600 300 1000 600; Start-Sleep -Milliseconds 500; Key 0x41
WaitLog "screenshot captured" 8 | Out-Null; Start-Sleep 2; Check @("log:All-In-One opened", "file:png"); Stop-App

Set-Clipboard -Value "none"
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Wn { [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); }
"@
Store @(); Launch "text" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotText" }
# The debug build's console opens on top of Notepad; bring Notepad (with the text) forward before the hotkey fires.
Start-Sleep -Milliseconds 900; $nh = (Get-Process -Id $note.Id).MainWindowHandle; [Wn]::MoveWindow($nh, 0, 0, 1100, 420, $true) | Out-Null
(New-Object -ComObject WScript.Shell).AppActivate($note.Id) | Out-Null; [Wn]::SetForegroundWindow($nh) | Out-Null
Start-Sleep 3; Drag 10 60 1000 140; Start-Sleep 5; Shot "text"
"text-clipboard`t$(if ((Get-Clipboard) -match 'quick brown|harness line two') { 'PASS' } else { 'FAIL' })`tclipboard=$((Get-Clipboard) -join ' ')`t" | Add-Content $Res
"text`tINFO`t$((Select-String -Path $script:Log, "$($script:Log).err" -Pattern 'capture text.{0,60}' | Select-Object -Last 2 | ForEach-Object { $_.Matches.Value }) -join ' ')`t" | Add-Content $Res; Stop-App
Store @(); Launch "scroll" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotScrolling" }; Start-Sleep 4; Shot "scroll"
"scrolling`tINFO`t$((Select-String -Path $script:Log, "$($script:Log).err" -Pattern 'scrolling capture.{0,60}' | Select-Object -Last 2 | ForEach-Object { $_.Matches.Value }) -join ' ')`t" | Add-Content $Res; Stop-App

Store @("screenshot_after_capture.save=false"); Launch "card" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotDisplay"; CAP_GPUI_AUTO_SCREENSHOT_CARD = "hover,save,wait,restore,wait,key:copy,wait" }
Start-Sleep 14; Shot "card-after"; Check @("log:screenshot card auto action", "file:png"); Stop-App

$newest = Get-ChildItem "$P\appdata\screenshots" -Directory | Sort-Object LastWriteTime | Select-Object -Last 1
Store @(); Launch "pin" @{ CAP_GPUI_AUTO_PIN = (Join-Path $newest.FullName "original.png"); CAP_GPUI_AUTO_PIN_STEPS = "log;wait:500;log"; CAP_GPUI_AUTO_PIN_LOG = (Join-Path $Out "pin.log") }
Start-Sleep 6; Shot "pin"; Check @("log:screenshot pinned"); Stop-App

Store @(); Launch "history" @{ CAP_GPUI_AUTO_HOTKEY = "openCaptureHistory" }; Start-Sleep 5; Shot "history"; Check @("log:capture history opened"); Stop-App

Store @(); Launch "editor" @{ CAP_GPUI_AUTO_SCREENSHOT_EDITOR = "1" }; Start-Sleep 8; Shot "editor"; Key 0x53 @(0x11); Start-Sleep 3; Shot "editor-saved"
Check @("nolog:screenshot render failed"); Stop-App

foreach ($spec in @(@("jpeg", "jpg"), @("webp", "webp"))) {
  Store @("screenshot_output.fileFormat=`"$($spec[0])`"", "screenshot_output.jpegQuality=80"); Launch "out-$($spec[0])" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotDisplay" }
  WaitLog "screenshot saved" 20 | Out-Null; Start-Sleep 1; Check @("file:$($spec[1])", "log:screenshot saved"); Stop-App
}
Store @("screenshot_output.addBorder=true", "screenshot_output.fileNameTemplate=`"e2e %y-%m-%d %H.%M.%S`""); Launch "out-border" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotDisplay" }
WaitLog "screenshot saved" 20 | Out-Null; Start-Sleep 1; Check @("file:png", "border", "name:e2e 20", "size:$($SW + 2)x$($SH + 2)~0"); Stop-App
Get-ChildItem "$P\export" | Select-Object Name, Length | Format-Table | Out-File (Join-Path $Out "export-files.txt")
Stop-Process -Id $note.Id -Force -ErrorAction SilentlyContinue
Get-Content $Res
