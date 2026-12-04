# feat.ps1 -Bin <cap-gpui.exe> -Out <dir> -Steps <comma list> [-Label head|base]: the Windows feature
# steps of the windows-features branch. One TSV row per check in <Out>\feat.tsv.
param([string]$Bin, [string]$Out, [string]$Steps = "qr", [string]$Label = "head")
$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class PerMon { [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v); }
"@
# Per-monitor aware: cursor, window rects and screen grabs in physical pixels on every display.
[PerMon]::SetProcessDpiAwarenessContext([IntPtr]-4) | Out-Null
. "$Here\lib.ps1"
$Res = Join-Path $Out "feat.tsv"
"step`tverdict`tchecks`terrors" | Set-Content $Res
function Row($step, $ok, $notes) { $r = "$Label/$step`t$(if ($ok) { 'PASS' } else { 'FAIL' })`t$notes`t"; $r | Add-Content $Res; $r }
function ShowImage($png, $x, $y) {
  $p = Start-Process pwsh -ArgumentList @("-NoProfile", "-File", "$Here\show.ps1", "-Image", $png, "-X", $x, "-Y", $y) -PassThru -WindowStyle Hidden
  Start-Sleep 3; $p
}
function LogLines($pattern) { (Select-String -Path $script:Log, "$($script:Log).err" -Pattern $pattern -ErrorAction SilentlyContinue | Select-Object -Last 3 | ForEach-Object { $_.Line.Trim() }) -join ' | ' }
Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class Wins {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  public static uint PidAt(int x, int y) { uint p; GetWindowThreadProcessId(WindowFromPoint(new POINT { X = x, Y = y }), out p); return p; }
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  // Minimizes Cap's main window (by size) and every console window (the debug build opens one).
  public static int Calm(uint pid, int w, int h) {
    int n = 0;
    EnumWindows((hw, l) => { uint p; GetWindowThreadProcessId(hw, out p); RECT r; var c = new StringBuilder(64); GetClassName(hw, c, 64);
      bool main = p == pid && IsWindowVisible(hw) && GetWindowRect(hw, out r) && Math.Abs(r.R - r.L - w) <= 40 && Math.Abs(r.B - r.T - h) <= 40;
      bool console = IsWindowVisible(hw) && c.ToString() == "ConsoleWindowClass";
      if (main || console) { ShowWindow(hw, 7); n++; } return true; }, IntPtr.Zero);
    return n;
  }
  public static List<int[]> Of(uint pid) {
    var all = new List<int[]>();
    EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); RECT r;
      if (p == pid && IsWindowVisible(h) && GetWindowRect(h, out r)) all.Add(new int[] { r.L, r.T, r.R - r.L, r.B - r.T }); return true; }, IntPtr.Zero);
    return all;
  }
}
"@
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Wn { [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); }
"@
# Cap's main window (about 376x443 at 100%) and console windows out of the way, as a user would.
# The main window's size in pixels follows the primary display's scale (LAYOUT_SCALE, set below).
function Calm { Start-Sleep -Milliseconds 300; [void][Wins]::Calm([uint32]$script:App.Id, [int](376 * $S), [int](443 * $S)); Start-Sleep -Milliseconds 400 }
function AppWindows { [Wins]::Of([uint32]$script:App.Id) | ForEach-Object { ,@($_) } }
function SlowDrag([int]$x0, [int]$y0, [int]$x1, [int]$y1, [int]$steps = 30) {
  [In]::SetCursorPos($x0, $y0); Start-Sleep -Milliseconds 150
  [In]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 120
  for ($s = 1; $s -le $steps; $s++) { [In]::SetCursorPos([int]($x0 + ($x1 - $x0) * $s / $steps), [int]($y0 + ($y1 - $y0) * $s / $steps)); Start-Sleep -Milliseconds 30 }
  Start-Sleep -Milliseconds 400; [In]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
}
# LAYOUT_SCALE: the primary display's scale (1 or 1.5); margins, pin sizes and scroll regions scale with it.
$S = if ($env:LAYOUT_SCALE) { [double]$env:LAYOUT_SCALE } else { 1.0 }
$StepList = $Steps.Split(",") | ForEach-Object { $_.Trim() }

if ($StepList -contains "qr") {
  # A QR code alone in the selection: its payload lands on the clipboard exactly as encoded.
  $payload = "https://cap.so/e2e-qr?x=1&y=two"
  $png = Join-Path $Out "qr.png"
  & python -c "import qrcode,sys; q=qrcode.make(sys.argv[1], box_size=8, border=4); q=getattr(q, 'get_image', lambda: q)(); q.convert('RGB').save(sys.argv[2])" $payload $png
  $win = ShowImage $png 200 200
  Set-Clipboard -Value "none"
  Store @(); Launch "qr-alone" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotText" }
  Start-Sleep 1; Calm; Start-Sleep 3; Drag 205 205 490 490; Start-Sleep 6; Shot "$Label-qr-alone"
  $clip = (Get-Clipboard) -join "`n"
  Row "qr-alone" ($clip -eq $payload) "clipboard=$clip; $(LogLines 'code scan done|text recognised|capture text')"
  Stop-App
  Stop-Process -Id $win.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "drag") {
  # Card drag-out into a real Explorer folder window and into a plain OLE drop target; pin drag-out
  # from its handle into the drop target. Each checks the dropped file's bytes against the capture.
  $dropDir = Join-Path $Out "explorer-drop"; New-Item -ItemType Directory -Force -Path $dropDir | Out-Null
  $dropLog = Join-Path $Out "drop.log"; Remove-Item $dropLog -ErrorAction SilentlyContinue
  $target = Start-Process pwsh -ArgumentList @("-NoProfile", "-STA", "-File", "$Here\droptarget.ps1", "-Log", $dropLog, "-X", 100, "-Y", 100, "-W", 500, "-H", 350) -PassThru -WindowStyle Hidden
  $exp = Start-Process explorer.exe -ArgumentList $dropDir -PassThru; Start-Sleep 4
  $shell = New-Object -ComObject Shell.Application
  $ew = $shell.Windows() | Where-Object { $_.Document -and $_.Document.Folder.Self.Path -eq $dropDir } | Select-Object -First 1
  if ($ew) { [Wn]::MoveWindow([IntPtr]$ew.HWND, 700, 100, 700, 450, $true) | Out-Null; [Wn]::SetForegroundWindow([IntPtr]$ew.HWND) | Out-Null }
  Start-Sleep 1

  foreach ($case in @(@("card-to-explorer", 1050, 330), @("card-to-target", 350, 270))) {
    Store @("screenshot_after_capture.save=false", "screenshot_after_capture.copy=false")
    Launch $case[0] @{ CAP_GPUI_AUTO_HOTKEY = "screenshotDisplay" }; WaitLog "screenshot cards shown" 25 | Out-Null; Start-Sleep 2; Calm
    $wins = AppWindows; "$($case[0]) windows: $(($wins | ForEach-Object { $_ -join 'x' }) -join ' ')" | Add-Content (Join-Path $Out "run.log")
    # The card is the lowest small window (the first-screenshot tip sits above it).
    $card = $wins | Where-Object { $_[2] -lt 600 -and $_[3] -lt 600 } | Sort-Object { $_[1] + $_[3] } | Select-Object -Last 1
    if (-not $card) { Row $case[0] $false "no card window"; Stop-App; continue }
    $cx = $card[0] + [int]($card[2] / 2); $cy = $card[1] + [int]($card[3] / 2)
    [In]::SetCursorPos($cx, $cy); Start-Sleep -Milliseconds 700; Shot "$Label-$($case[0])-before"
    $beforeFiles = @(Get-ChildItem $dropDir -File).Count; $beforeLog = if (Test-Path $dropLog) { @(Get-Content $dropLog).Count } else { 0 }
    SlowDrag $cx $cy $case[1] $case[2]; Start-Sleep 3; Shot "$Label-$($case[0])-after"
    $bundle = Get-ChildItem "$P\appdata\screenshots" -Recurse -Filter original.png | Sort-Object LastWriteTime | Select-Object -Last 1
    if ($case[0] -eq "card-to-explorer") { $got = Get-ChildItem $dropDir -File | Sort-Object LastWriteTime | Select-Object -Last 1; $new = @(Get-ChildItem $dropDir -File).Count -gt $beforeFiles }
    else { $lines = if (Test-Path $dropLog) { @(Get-Content $dropLog | Where-Object { $_ -notlike "NOFILES*" -and $_ -notlike "ENTER*" }) } else { @() }; $new = $lines.Count -gt $beforeLog; $got = if ($new) { Get-Item $lines[-1] } else { $null } }
    $same = $false; if ($new -and $got -and $bundle) { $same = (Get-FileHash $got.FullName).Hash -eq (Get-FileHash $bundle.FullName).Hash }
    $cardGone = -not ((AppWindows) | Where-Object { $_[0] -eq $card[0] -and $_[1] -eq $card[1] -and $_[2] -eq $card[2] })
    Row $case[0] ($new -and $same) "dropped=$($got.Name); bytes_match_capture=$same; card_closed=$cardGone; $(LogLines 'card drag|file drag out')"
    Stop-App
  }

  # A small image, so the pin does not cover the drop target.
  $pinPng = Join-Path $Out "pin-source.png"
  & python -c "from PIL import Image; Image.new('RGB', (400, 300), (40, 160, 90)).save(r'$pinPng')"
  Store @(); Launch "pin-drag" @{ CAP_GPUI_AUTO_PIN = $pinPng }; WaitLog "screenshot pinned" 20 | Out-Null; Start-Sleep 2; Calm
  $wins = AppWindows; "pin windows: $(($wins | ForEach-Object { $_ -join 'x' }) -join ' ')" | Add-Content (Join-Path $Out "run.log")
  $pin = $wins | Where-Object { [math]::Abs($_[2] - 400) -le 2 -and [math]::Abs($_[3] - 300) -le 2 } | Select-Object -First 1
  if (-not $pin) { $pin = $wins | Sort-Object { $_[2] * $_[3] } | Select-Object -Last 1 }
  $hx = $pin[0] + [int]($pin[2] / 2); $hy = $pin[1] + $pin[3] - 10 - 11
  [In]::SetCursorPos($hx, $hy - 60); Start-Sleep -Milliseconds 400; [In]::SetCursorPos($hx, $hy); Start-Sleep -Milliseconds 900; Shot "$Label-pin-hover"
  $beforeLog = if (Test-Path $dropLog) { @(Get-Content $dropLog).Count } else { 0 }
  # A plain click on the handle must not drop or close the pin.
  Click $hx $hy; Start-Sleep 2
  $afterClick = if (Test-Path $dropLog) { @(Get-Content $dropLog).Count } else { 0 }
  $pinAfterClick = @((AppWindows) | Where-Object { $_[2] -eq $pin[2] -and $_[3] -eq $pin[3] }).Count -gt 0
  Row "pin-click-no-drop" (($afterClick -eq $beforeLog) -and $pinAfterClick) "drops_after_click=$($afterClick - $beforeLog); pin_still_open=$pinAfterClick"
  [In]::SetCursorPos($hx, $hy); Start-Sleep -Milliseconds 900
  $beforeFiles = @(Get-ChildItem $dropDir -File).Count
  SlowDrag $hx $hy 1050 330; Start-Sleep 3; Shot "$Label-pin-after"
  $got = Get-ChildItem $dropDir -File | Sort-Object LastWriteTime | Select-Object -Last 1
  $new = @(Get-ChildItem $dropDir -File).Count -gt $beforeFiles
  $same = $new -and $got -and ((Get-FileHash $got.FullName).Hash -eq (Get-FileHash $pinPng).Hash)
  $pinGone = @((AppWindows) | Where-Object { $_[2] -eq $pin[2] -and $_[3] -eq $pin[3] }).Count -eq 0
  Row "pin-to-explorer" ($new -and $same -and $pinGone) "dropped=$(if ($new) { $got.Name }); bytes_match_pin=$same; pin_closed=$pinGone; $(LogLines 'pin dragged out|file drag out')"
  Stop-App
  Stop-Process -Id $target.Id -Force -ErrorAction SilentlyContinue
  if ($ew) { $ew.Quit() }
}

if ($StepList -contains "cursor") {
  # Fullscreen and Timer with "Show cursor" on: the arrow is drawn with its hotspot on the pointer's
  # pixel; with it off (the default) nothing is drawn. Field = a flat magenta window.
  $field = Join-Path $Out "magenta.png"
  & python -c "from PIL import Image; Image.new('RGB', (900, 600), (255, 0, 255)).save(r'$field')"
  Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Cur {
  [StructLayout(LayoutKind.Sequential)] public struct CURSORINFO { public int cbSize; public int flags; public IntPtr h; public int x, y; }
  [DllImport("user32.dll")] public static extern bool GetCursorInfo(ref CURSORINFO c);
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEKEYS { public int cbSize, dwFlags, iMaxSpeed, iTimeToMaxSpeed, iCtrlSpeed, dwReserved1, dwReserved2; }
  [DllImport("user32.dll")] public static extern bool SystemParametersInfo(int a, int b, ref MOUSEKEYS m, int w);
  public static int Flags() { var c = new CURSORINFO(); c.cbSize = Marshal.SizeOf(c); GetCursorInfo(ref c); return c.flags; }
  // Mouse Keys on: Windows then shows the pointer even with no mouse attached (hosted VMs have none).
  public static bool ShowWithoutMouse() { var m = new MOUSEKEYS(); m.cbSize = Marshal.SizeOf(m); m.dwFlags = 0x1 | 0x2; m.iMaxSpeed = 40; m.iTimeToMaxSpeed = 3000; return SystemParametersInfo(0x37, m.cbSize, ref m, 3); }
}
"@
  "cursor flags before: $([Cur]::Flags())" | Add-Content (Join-Path $Out "run.log")
  [Cur]::ShowWithoutMouse() | Out-Null; [In]::SetCursorPos(1250, 700); Start-Sleep 1
  "cursor flags with mouse keys: $([Cur]::Flags())" | Add-Content (Join-Path $Out "run.log")
  $win = ShowImage $field 400 200
  foreach ($case in @(@("cursor-full-on", "screenshotDisplay", "true"), @("cursor-full-off", "screenshotDisplay", "false"), @("cursor-timer-on", "screenshotSelfTimer", "true"))) {
    $name = $case[0]; $timer = $case[1] -eq "screenshotSelfTimer"
    Store @("screenshotCapture.showCursor=$($case[2])", "screenshotCapture.selfTimerSeconds=3", "screenshot_after_capture.showCard=false")
    # Real relative mouse input (not SetCursorPos) brings a suppressed pointer back on screen.
    [In]::SetCursorPos(1250, 700); [In]::mouse_event(0x0001, 1, 0, 0, [UIntPtr]::Zero); [In]::mouse_event(0x0001, [uint32]4294967295, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 300
    [In]::SetCursorPos(1250, 700); Start-Sleep -Milliseconds 200
    Launch $name @{ CAP_GPUI_AUTO_HOTKEY = $case[1] }
    if ($timer) { Start-Sleep 4; Drag 450 250 1250 750; Start-Sleep -Milliseconds 300; [In]::SetCursorPos(1000, 600); [In]::mouse_event(0x0001, 1, 0, 0, [UIntPtr]::Zero); [In]::mouse_event(0x0001, [uint32]4294967295, 0, 0, [UIntPtr]::Zero) }
    WaitLog "screenshot saved" 25 | Out-Null; Start-Sleep 1
    $png = Get-ChildItem "$P\export" -File | Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $png) { Row $name $false "no export"; Stop-App; continue }
    if ($timer) { $hx = 1000 - 450; $hy = 600 - 250 } else { $hx = 1250; $hy = 700 }
    $r = & python "$Here\pix.py" cursor $png.FullName $hx $hy
    $n = [int](($r -split ' ' | Where-Object { $_ -like 'cursor_px=*' }) -replace 'cursor_px=', '')
    $want = $case[2] -eq "true"
    $r = "$r flags=$([Cur]::Flags())"
    Row $name ((($n -gt 40) -eq $want)) "$($png.Name) $(& python "$Here\pix.py" size $png.FullName) hotspot=($hx,$hy) $r"
    Copy-Item $png.FullName (Join-Path $Out "$Label-$name.png")
    Stop-App
  }
  Stop-Process -Id $win.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "printscreen") {
  # Print Screen takeover: nothing changes without consent; "decline" leaves the Windows switch and
  # Cap's bindings alone; "accept" turns the switch off, binds Print Screen to Capture Area, and a
  # real Print Screen press then opens the area picker and captures a 400x300 drag.
  $kb = "HKCU:\Control Panel\Keyboard"
  function SnipValue { (Get-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -ErrorAction SilentlyContinue).PrintScreenKeyForSnippingEnabled }
  function AreaBinding { try { (Get-Content "$P\store" -Raw | ConvertFrom-Json).hotkeys.hotkeys.screenshotArea | ConvertTo-Json -Compress } catch { "?" } }
  Set-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -Value 1 -Type DWord
  $build = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").CurrentBuildNumber
  Store @(); Launch "ps-untouched"; Start-Sleep 8
  Row "ps-untouched" ((SnipValue) -eq 1 -and (AreaBinding) -match 'Digit1') "build=$build snip=$(SnipValue) area=$(AreaBinding)"; Stop-App
  if ($Label -ne "base") {
    Store @(); Launch "ps-decline" @{ CAP_GPUI_AUTO_PRINT_SCREEN = "decline" }; WaitLog "print screen takeover" 15 | Out-Null; Start-Sleep 2
    Row "ps-decline" ((SnipValue) -eq 1 -and (AreaBinding) -match 'Digit1') "snip=$(SnipValue) area=$(AreaBinding); $(LogLines 'print screen takeover')"; Stop-App
    Store @(); Launch "ps-accept" @{ CAP_GPUI_AUTO_PRINT_SCREEN = "accept" }; WaitLog "print screen takeover done" 15 | Out-Null; Start-Sleep 2
    Row "ps-accept" ((SnipValue) -eq 0 -and (AreaBinding) -match 'PrintScreen') "snip=$(SnipValue) area=$(AreaBinding); $(LogLines 'print screen takeover')"; Stop-App
    # The store helper re-applies the harness bindings; keep the one Cap just wrote.
    $keep = (Get-Content "$P\store" -Raw | ConvertFrom-Json).hotkeys.hotkeys.screenshotArea | ConvertTo-Json -Compress
    Store @("hotkeys.hotkeys={}"); & python -c "import json,sys; p=sys.argv[1]; s=json.load(open(p)); s['hotkeys']['hotkeys']={'screenshotArea': json.loads(sys.argv[2])}; json.dump(s, open(p,'w'))" "$P\store" $keep
    Launch "ps-press"; Start-Sleep 6
    Key 0x2C; Start-Sleep 4; Shot "$Label-ps-picker"; Drag 600 300 1000 600
    WaitLog "screenshot captured" 10 | Out-Null; Start-Sleep 2
    $png = Get-ChildItem "$P\export" -File | Sort-Object LastWriteTime | Select-Object -Last 1
    $size = if ($png) { & python "$Here\pix.py" size $png.FullName } else { "none" }
    Row "ps-press" ((LogLines 'screenshot captured') -ne '' -and $size -match '^(39[4-9]|40[0-6])x(29[4-9]|30[0-6])$') "export=$size; $(LogLines 'hotkey|screenshot captured')"; Stop-App
  }
  Set-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -Value 1 -Type DWord
}

if ($StepList -contains "shadow") {
  # Pin shadow: a white 400x300 pin over a flat grey field. Screen pixels just outside each edge are
  # darker by the shadow's falloff (heavier below: 2 pt down), nothing past the 28 pt margin, the
  # pin's own pixels untouched, clicks on the shadow go to what is under it, and it follows a move.
  $field = Join-Path $Out "grey.png"; $white = Join-Path $Out "white.png"
  & python -c "from PIL import Image; Image.new('RGB', (1500, 950), (200, 200, 200)).save(r'$field'); Image.new('RGB', (400, 300), (255, 255, 255)).save(r'$white')"
  $win = ShowImage $field 60 60
  foreach ($case in @(@("shadow-on", $true), @("shadow-off", $false))) {
    $name = $case[0]
    New-Item -ItemType Directory -Force -Path "$P\appdata" | Out-Null
    "{`"pinned_screenshots`":{`"shadow`":$($case[1].ToString().ToLower())}}" | Set-Content "$P\appdata\gpui-state.json"
    Store @(); Launch $name @{ CAP_GPUI_AUTO_PIN = $white }; WaitLog "screenshot pinned" 20 | Out-Null; Start-Sleep 2; Calm; Start-Sleep 1
    [In]::SetCursorPos(1800, 1000); Start-Sleep 1
    $wins = @(AppWindows); "$name windows: $(($wins | ForEach-Object { $_ -join 'x' }) -join ' ')" | Add-Content (Join-Path $Out "run.log")
    # The pin is the 4:3 window (the shadow window around it is not); its size depends on the scale.
    $pin = $wins | Where-Object { $_[2] -gt 100 -and [math]::Abs($_[2] * 3 - $_[3] * 4) -le 6 } | Sort-Object { $_[2] } | Select-Object -First 1
    if (-not $pin) { Row $name $false "no 4:3 pin window"; Stop-App; continue }
    $mg = [int][math]::Round(28 * $S)
    Shot "$Label-$name"; Start-Sleep -Milliseconds 300
    if (-not (Test-Path (Join-Path $Out "$Label-$name.png"))) { Shot "$Label-$name" }
    $r = & python "$Here\pix.py" edges (Join-Path $Out "$Label-$name.png") $pin[0] $pin[1] $pin[2] $pin[3] $S
    $shadowWin = @($wins | Where-Object { $_[2] -eq $pin[2] + 2 * $mg -and $_[3] -eq $pin[3] + 2 * $mg }).Count
    $below = [int](($r -split ' ' | Where-Object { $_ -like 'below2=*' }) -replace 'below2=', '')
    $far = [int](($r -split ' ' | Where-Object { $_ -like 'far=*' }) -replace 'far=', '')
    $inside = [int](($r -split ' ' | Where-Object { $_ -like 'inside=*' }) -replace 'inside=', '')
    $click = [Wins]::PidAt($pin[0] + 200, $pin[1] + $pin[3] + 6) -ne [uint32]$script:App.Id
    if ($case[1]) { $ok = $below -ge 15 -and $far -le 2 -and $inside -eq 0 -and $shadowWin -eq 1 -and $click }
    else { $ok = $below -le 2 -and $inside -eq 0 }
    $note = "pin=$($pin -join ',') shadow_windows=$shadowWin clickthrough=$click $r"
    if ($case[1]) {
      # Move the pin by dragging its body; the shadow window must stay framed around it.
      SlowDrag ($pin[0] + 150) ($pin[1] + 150) ($pin[0] + 350) ($pin[1] + 250) 20; Start-Sleep 2; [In]::SetCursorPos(1800, 1000); Start-Sleep 1
      $wins = @(AppWindows); $moved = $wins | Where-Object { $_[2] -eq $pin[2] -and $_[3] -eq $pin[3] } | Select-Object -First 1
      $shw = $wins | Where-Object { $_[2] -eq $pin[2] + 2 * $mg } | Select-Object -First 1
      $follows = $moved -and $shw -and $shw[0] -eq $moved[0] - $mg -and $shw[1] -eq $moved[1] - $mg -and $moved[0] -ne $pin[0]
      Shot "$Label-$name-moved"; $ok = $ok -and $follows
      $note += " moved_pin=$($moved -join ',') shadow=$($shw -join ',') follows=$follows"
    }
    Row $name $ok $note; Stop-App
  }
  Remove-Item "$P\appdata\gpui-state.json" -ErrorAction SilentlyContinue
  Stop-Process -Id $win.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "scroll") {
  # Scrolling capture over a borderless full-screen viewer of a tall noise texture. Every row of the
  # stitched result must equal the source at one offset (exact pixels: no Cap panel, no seam).
  #  scroll-auto-full: a region the full display height with Auto-Scroll; the bar sits inside it and
  #    is left out by capture exclusion, so the first frame is the full 1080 rows.
  #  scroll-manual: a 1200x700 region scrolled by real wheel turns over it.
  $tex = Join-Path $Out "texture.png"; & python "$Here\stitch.py" make $tex 1800 9000
  $view = Start-Process pwsh -ArgumentList @("-NoProfile", "-File", "$Here\viewer.ps1", "-Image", $tex) -PassThru -WindowStyle Hidden; Start-Sleep 5
  $fullPt = [int][math]::Round(1080 / $S); $wPt = if ($S -gt 1) { 1000 } else { 1200 }
  foreach ($case in @(@("scroll-auto-full", "100,0,$wPt,$fullPt,auto,done=30", $false), @("scroll-manual", "100,100,$wPt,700,done=22", $true))) {
    $name = $case[0]
    # Back to the top of the page between cases.
    [In]::SetCursorPos(900, 500); for ($i = 0; $i -lt 120; $i++) { [In]::mouse_event(0x0800, 0, 0, 120, [UIntPtr]::Zero) }; Start-Sleep 1
    Store @("screenshot_after_capture.showCard=false", "screenshot_after_capture.openEditor=false")
    Launch $name @{ CAP_GPUI_AUTO_SCROLLING = $case[1] }; Start-Sleep 2; Calm
    # The page a user scrolls is the app they are in: give the viewer focus (a click passes the
    # click-through backdrop), as some Windows setups send the wheel to the focused window.
    WaitLog "scrolling capture started" 40 | Out-Null; Start-Sleep 1; Click 700 450; Start-Sleep -Milliseconds 500
    if ($case[2]) {
      Start-Sleep 1; [In]::SetCursorPos(700, 450)
      for ($i = 0; $i -lt 12; $i++) { [In]::mouse_event(0x0800, 0, 0, [uint32]4294967176, [UIntPtr]::Zero); Start-Sleep -Milliseconds 600 }
    } else { Start-Sleep 3; [In]::SetCursorPos(700, 450); Start-Sleep 4; Shot "$Label-$name-running" }
    WaitLog "screenshot captured" 40 | Out-Null; Start-Sleep 2
    $bundle = Get-ChildItem "$P\appdata\screenshots" -Recurse -Filter original.png | Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $bundle -or $bundle.LastWriteTime -lt (Get-Item "$P\.launched").LastWriteTime) { Row $name $false "no capture; $(LogLines 'scrolling capture')"; Stop-App; continue }
    Copy-Item $bundle.FullName (Join-Path $Out "$Label-$name.png")
    $r = & python "$Here\stitch.py" check $bundle.FullName $tex ([int][math]::Round(100 * $S))
    $h = [int](($r -split ' ' | Where-Object { $_ -like 'height=*' }) -replace 'height=', '')
    $mis = [int](($r -split ' ' | Where-Object { $_ -like 'mismatch=*' }) -replace 'mismatch=', '')
    $first = $h
    if ($name -eq "scroll-auto-full") { $ok = $h -ge 2160 -and $mis -le 2 } else { $ok = $h -ge 1400 -and $mis -le 2 }
    Row $name $ok "$r; $(LogLines 'scrolling capture region chosen|auto|scrolling capture done|scrolling capture (finished|saved)')"
    Stop-App
  }
  Stop-Process -Id $view.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "multi") {
  # Two displays: primary 1920x1080 at 100% at 0,0 and a virtual 1920x1080 at 150% at -1920,0 (rig.ps1).
  # Each shows its own coordinate-unique texture at 1:1, so every capture is checked pixel for pixel
  # against the texture region it should hold.
  $fa = Join-Path $Out "fixture-primary.png"; $fb = Join-Path $Out "fixture-second.png"
  & python "$Here\stitch.py" make $fa 1920 1080; & python -c "import sys,random; from PIL import Image; im=Image.open(sys.argv[1]); im.transpose(Image.FLIP_LEFT_RIGHT).transpose(Image.FLIP_TOP_BOTTOM).save(sys.argv[2])" $fa $fb
  $wa = ShowImage $fa 0 0; $wb = ShowImage $fb -1920 0
  Shot "$Label-multi-desktop"
  $vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $bmp = New-Object System.Drawing.Bitmap $vs.Width, $vs.Height; $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($vs.X, $vs.Y, 0, 0, $bmp.Size); $bmp.Save((Join-Path $Out "$Label-multi-virtual.png")); $g.Dispose(); $bmp.Dispose()
  function Newest { Get-ChildItem "$P\appdata\screenshots" -Recurse -Filter original.png -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge (Get-Item "$P\.launched").LastWriteTime } | Sort-Object LastWriteTime | Select-Object -Last 1 }
  function CheckCrop($name, $fixture, $x, $y, $w, $h) {
    $png = Newest
    if (-not $png) { Row $name $false "no capture; $(LogLines 'screenshot|error')"; return }
    Copy-Item $png.FullName (Join-Path $Out "$Label-$name.png")
    $r = & python "$Here\pix.py" crop $png.FullName $fixture $x $y
    $ok = ($r -match "size=${w}x${h} ") -and ($r -match 'mismatch=0 ')
    Row $name $ok "want ${w}x${h} at $x,$y of $(Split-Path -Leaf $fixture): $r"
  }
  function CardOn($name, $left, $right) {
    $wins = @(AppWindows) | Where-Object { $_[2] -lt 700 -and $_[3] -lt 700 }
    $card = $wins | Sort-Object { $_[2] * $_[3] } | Select-Object -First 1
    $inside = $card -and $card[0] -ge $left -and ($card[0] + $card[2]) -le $right
    Row "$name-card" $inside "card=$(if ($card) { $card -join ',' } else { 'none' }) expected x in [$left,$right]"
  }
  # Fullscreen on each display: the display under the pointer, 1920x1080 physical, pixel for pixel.
  foreach ($case in @(@("multi-full-second", -960, 540, $fb, -1920), @("multi-full-primary", 960, 540, $fa, 0))) {
    Store @(); [In]::SetCursorPos($case[1], $case[2]); Start-Sleep -Milliseconds 300
    Launch $case[0] @{ CAP_GPUI_AUTO_HOTKEY = "screenshotDisplay" }; WaitLog "screenshot captured" 25 | Out-Null; Start-Sleep 3
    if ($case[0] -eq "multi-full-primary") {
      # The primary also shows the taskbar and Cap's own main window (right of x=760): compare the rest.
      $png = Newest; Copy-Item $png.FullName (Join-Path $Out "$Label-$($case[0]).png")
      $r = & python "$Here\pix.py" cropsub $png.FullName $case[3] 0 0 0 0 760 1030
      Row $case[0] (($r -match 'size=1920x1080 ') -and ($r -match 'mismatch=0 ')) "left 760x1030 of the primary vs fixture: $r"
    } else { CheckCrop $case[0] $case[3] 0 0 1920 1080 }
    CardOn $case[0] $case[4] ($case[4] + 1920); Stop-App
  }
  # Area on the 150% display (negative origin): a 600x400 physical drag at -1500,300.
  Store @(); [In]::SetCursorPos(-1200, 500); Start-Sleep -Milliseconds 300
  Launch "multi-area-second" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotArea"; RUST_LOG = "info,cap_gpui::target_overlay=debug,cap_gpui::capture_overlay=debug" }; Start-Sleep 5
  "area picker windows: $((@(AppWindows) | ForEach-Object { $_ -join 'x' }) -join ' ')" | Add-Content (Join-Path $Out "run.log")
  $bmp = New-Object System.Drawing.Bitmap $vs.Width, $vs.Height; $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($vs.X, $vs.Y, 0, 0, $bmp.Size); $bmp.Save((Join-Path $Out "$Label-multi-area-picker-virtual.png")); $g.Dispose(); $bmp.Dispose()
  [In]::SetCursorPos(-1500, 300); Start-Sleep -Milliseconds 300; [In]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
  for ($st = 1; $st -le 8; $st++) { [In]::SetCursorPos(-1500 + 600 * $st / 8, 300 + 400 * $st / 8); Start-Sleep -Milliseconds 30 }
  Start-Sleep -Milliseconds 300
  $bmp = New-Object System.Drawing.Bitmap $vs.Width, $vs.Height; $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($vs.X, $vs.Y, 0, 0, $bmp.Size); $bmp.Save((Join-Path $Out "$Label-multi-area-dragging-virtual.png")); $g.Dispose(); $bmp.Dispose()
  [In]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero); WaitLog "screenshot captured" 12 | Out-Null; Start-Sleep 3
  CheckCrop "multi-area-second" $fb 420 300 600 400; CardOn "multi-area-second" -1920 0
  # Pin the capture on the display it came from (pointer there), at 1:1 pixels.
  [In]::SetCursorPos(-1200, 500); Key 0x50 @(0x11, 0x12); Start-Sleep 3
  $pin = @(AppWindows) | Where-Object { [math]::Abs($_[2] - 600) -le 2 -and [math]::Abs($_[3] - 400) -le 2 } | Select-Object -First 1
  $pinOn = $pin -and $pin[0] -ge -1920 -and ($pin[0] + $pin[2]) -le 0
  Row "multi-pin-second" $pinOn "pin=$(if ($pin) { $pin -join ',' } else { 'none: ' + ((@(AppWindows) | ForEach-Object { $_ -join 'x' }) -join ' ') }) expected 600x400 inside [-1920,0]; $(LogLines 'pinned')"
  Stop-App
  # Previous Area replays the same region on the same display.
  Store @(); Launch "multi-prev-second" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotPreviousArea" }; WaitLog "screenshot captured" 15 | Out-Null; Start-Sleep 2
  CheckCrop "multi-prev-second" $fb 420 300 600 400; Stop-App
  # The same area pressed 80 ms after the pointer lands (an earlier run caught a shift at that pace).
  foreach ($try in 1..3) {
    Store @(); [In]::SetCursorPos(-1200, 500); Start-Sleep -Milliseconds 300
    Launch "multi-area-second-fast$try" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotArea"; RUST_LOG = "info,cap_gpui::target_overlay=debug" }; Start-Sleep 5
    Drag -1500 300 -900 700; WaitLog "screenshot captured" 12 | Out-Null; Start-Sleep 2
    CheckCrop "multi-area-second-fast$try" $fb 420 300 600 400; Stop-App
  }
  # Area on the primary while the second display exists.
  Store @(); [In]::SetCursorPos(900, 500); Start-Sleep -Milliseconds 300
  Launch "multi-area-primary" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotArea" }; Start-Sleep 5
  Drag 600 300 1000 600; WaitLog "screenshot captured" 12 | Out-Null; Start-Sleep 3
  CheckCrop "multi-area-primary" $fa 600 300 400 300; CardOn "multi-area-primary" 0 1920; Stop-App
  Stop-Process -Id $wa.Id, $wb.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "psreal") {
  # On a Windows that answers Print Screen itself (Server 2025, Windows 11): the switch at its default,
  # Print Screen opens the system capture; Cap untouched leaves that so; Cap declined leaves it so; after
  # accept, Print Screen opens Cap's area picker, the system capture stays closed, and a drag captures.
  $kb = "HKCU:\Control Panel\Keyboard"
  Remove-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -ErrorAction SilentlyContinue
  function SnipValue { (Get-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -ErrorAction SilentlyContinue).PrintScreenKeyForSnippingEnabled }
  function AreaBinding { try { (Get-Content "$P\store" -Raw | ConvertFrom-Json).hotkeys.hotkeys.screenshotArea | ConvertTo-Json -Compress } catch { "?" } }
  $sys = @("ScreenClippingHost", "SnippingTool", "ScreenSketch")
  function KillSys { Get-Process -Name $sys -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep 1 }
  # Polls up to PSREAL_WAIT seconds (default 4) for the system capture to start.
  $psWait = if ($env:PSREAL_WAIT) { [int]$env:PSREAL_WAIT } else { 4 }
  # The system capture counts as open when one of its processes starts or the screen dims under its overlay
  # (mean brightness of a 40x24 sample grid drops by a tenth); a still of the screen is kept either way.
  function ScreenMean {
    $bmp = New-Object System.Drawing.Bitmap $SW, $SH; $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $bmp.Size)
    $sum = 0; for ($gx = 0; $gx -lt 40; $gx++) { for ($gy = 0; $gy -lt 24; $gy++) { $c = $bmp.GetPixel([int](($gx + 0.5) * $SW / 40), [int](($gy + 0.5) * $SH / 24)); $sum += $c.R + $c.G + $c.B } }
    $g.Dispose(); $bmp.Dispose(); $sum / (40 * 24 * 3)
  }
  $script:psN = 0
  function PressPrint {
    KillSys; Start-Sleep 2; $m0 = ScreenMean; Key 0x2C; $hit = $false; $why = ""
    for ($k = 0; $k -lt $psWait * 2; $k++) {
      Start-Sleep -Milliseconds 500
      if (@(Get-Process -Name $sys -ErrorAction SilentlyContinue).Count -gt 0) { $hit = $true; $why = "process"; break }
      $m1 = ScreenMean; if ($m0 -gt 20 -and $m1 -lt $m0 * 0.9) { $hit = $true; $why = "dimmed $([int]$m0)->$([int]$m1)"; break }
    }
    $script:psN++; Shot "$Label-psreal-press-$($script:psN)"
    Add-Content (Join-Path $Out "psreal-detect.log") "$($script:psN) hit=$hit why=$why m0=$([int]$m0) procs=$((Get-Process -Name $sys -ErrorAction SilentlyContinue | ForEach-Object Name) -join ',')"
    $hit
  }
  $os = (Get-CimInstance Win32_OperatingSystem); $osName = "$($os.Caption) $($os.BuildNumber)"
  $alone = PressPrint
  Row "psreal-system-default" $alone "os=$osName snip=$(SnipValue) system_capture_opened=$alone"
  KillSys
  Store @(); Launch "psreal-untouched"; Start-Sleep 8; Calm
  $sysOpened = PressPrint; $capOpened = (LogLines 'global hotkey action=ScreenshotArea') -ne ''
  Row "psreal-untouched" ($sysOpened -and -not $capOpened -and (AreaBinding) -match 'Digit1') "system_capture_opened=$sysOpened cap_area=$capOpened snip=$(SnipValue) area=$(AreaBinding)"; Stop-App; KillSys
  Store @(); Launch "psreal-decline" @{ CAP_GPUI_AUTO_PRINT_SCREEN = "decline" }; WaitLog "print screen takeover" 20 | Out-Null; Start-Sleep 2
  $sysOpened = PressPrint
  Row "psreal-decline" ($sysOpened -and $null -eq (SnipValue) -and (AreaBinding) -match 'Digit1') "system_capture_opened=$sysOpened snip=$(SnipValue) area=$(AreaBinding); $(LogLines 'print screen takeover')"; Stop-App; KillSys
  Store @(); Launch "psreal-accept" @{ CAP_GPUI_AUTO_PRINT_SCREEN = "accept" }; WaitLog "print screen takeover done" 20 | Out-Null; Start-Sleep 2
  $keep = (Get-Content "$P\store" -Raw | ConvertFrom-Json).hotkeys.hotkeys.screenshotArea | ConvertTo-Json -Compress
  $sysOpened = PressPrint
  $capOpened = (LogLines 'global hotkey action=ScreenshotArea') -ne ''
  Shot "$Label-psreal-accept-press"
  Row "psreal-accept" ((SnipValue) -eq 0 -and $keep -match 'PrintScreen' -and -not $sysOpened -and $capOpened) "snip=$(SnipValue) area=$keep system_capture_opened=$sysOpened cap_area=$capOpened; $(LogLines 'print screen takeover|global hotkey')"
  Key 0x1B; Start-Sleep 1; Stop-App; KillSys
  # A fresh launch with the binding Cap wrote: Print Screen then a drag gives the area.
  & python -c "import json,sys; p=sys.argv[1]; s=json.load(open(p)); s['hotkeys']['hotkeys']={'screenshotArea': json.loads(sys.argv[2])}; json.dump(s, open(p,'w'))" "$P\store" $keep
  Launch "psreal-press"; Start-Sleep 8; Calm
  KillSys; Key 0x2C; WaitLog "screenshot picker entry step=`"overlays opened`"" 20 | Out-Null; Start-Sleep 2; $sysOpened = @(Get-Process -Name $sys -ErrorAction SilentlyContinue).Count -gt 0
  Shot "$Label-psreal-picker"; Drag 600 300 1000 600; WaitLog "screenshot captured" 25 | Out-Null; Start-Sleep 3
  $png = Get-ChildItem "$P\export" -File | Sort-Object LastWriteTime | Select-Object -Last 1
  $size = if ($png) { & python "$Here\pix.py" size $png.FullName } else { "none" }
  Row "psreal-press" ((-not $sysOpened) -and $size -match '^(39[4-9]|40[0-6])x(29[4-9]|30[0-6])$') "export=$size system_capture_opened=$sysOpened; $(LogLines 'global hotkey|screenshot captured')"
  Stop-App; KillSys
  Remove-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -ErrorAction SilentlyContinue
}

if ($StepList -contains "fastdrag") {
  # Fast area drags (press 80 ms after the pointer lands, 8 moves x 20 ms, release 100 ms later), the
  # pace that went wrong, N times on each display; each export checked against its fixture region.
  # FASTDRAG_N sets the count; FASTDRAG_SHIFT=1 also runs the primary with Shift held (snapping off).
  $n = if ($env:FASTDRAG_N) { [int]$env:FASTDRAG_N } else { 3 }
  $fa = Join-Path $Out "fixture-primary.png"; $fb = Join-Path $Out "fixture-second.png"
  & python "$Here\stitch.py" make $fa 1920 1080; & python -c "import sys; from PIL import Image; im=Image.open(sys.argv[1]); im.transpose(Image.FLIP_LEFT_RIGHT).transpose(Image.FLIP_TOP_BOTTOM).save(sys.argv[2])" $fa $fb
  $vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $wa = ShowImage $fa 0 0; $two = $vs.X -lt 0; if ($two) { $wb = ShowImage $fb -1920 0 }
  $cases = @(,@("primary", 600, 300, 1000, 600, $fa, 600, 300, 400, 300, @()))
  if ($two) { $cases += ,@("second", -1500, 300, -900, 700, $fb, 420, 300, 600, 400, @()) }
  if ($env:FASTDRAG_SHIFT) { $cases += ,@("primary-shift", 600, 300, 1000, 600, $fa, 600, 300, 400, 300, @(0x10)) }
  # FASTDRAG_CALM=1: the primary again with the debug console minimized first (it is a snap target).
  if ($env:FASTDRAG_CALM) { $cases += ,@("primary-calm", 600, 300, 1000, 600, $fa, 600, 300, 400, 300, @()) }
  foreach ($c in $cases) {
    $ok = 0; $sizes = @()
    foreach ($i in 1..$n) {
      $name = "fast-$($c[0])-$i"
      Store @(); [In]::SetCursorPos(($c[1] + 300), ($c[2] + 200)); Start-Sleep -Milliseconds 300
      Launch $name @{ CAP_GPUI_AUTO_HOTKEY = "screenshotArea"; CAP_GPUI_TRACE_POINTER = "1"; RUST_LOG = "info,cap_gpui::target_overlay=debug" }
      WaitLog "screenshot picker entry step=`"overlays opened`"" 20 | Out-Null; Start-Sleep 2
      if ($c[0] -eq "primary-calm") { Calm; Start-Sleep 1 }
      if ($i -eq 1) { "$name windows: $((@(AppWindows) | ForEach-Object { $_ -join 'x' }) -join ' ')" | Add-Content (Join-Path $Out "run.log") }
      foreach ($m in $c[10]) { [In]::keybd_event([byte]$m, 0, 0, [UIntPtr]::Zero) }
      Drag $c[1] $c[2] $c[3] $c[4]
      foreach ($m in $c[10]) { [In]::keybd_event([byte]$m, 0, 2, [UIntPtr]::Zero) }
      WaitLog "screenshot captured" 15 | Out-Null; Start-Sleep 1
      $png = Get-ChildItem "$P\appdata\screenshots" -Recurse -Filter original.png -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge (Get-Item "$P\.launched").LastWriteTime } | Sort-Object LastWriteTime | Select-Object -Last 1
      $r = if ($png) { & python "$Here\pix.py" crop $png.FullName $c[5] $c[6] $c[7] } else { "no capture" }
      if ($r -match "size=$($c[8])x$($c[9]) " -and $r -match 'mismatch=0 ') { $ok++ }
      $sizes += (($r -split ' ')[0] -replace 'size=', '')
      Stop-App
    }
    Row "fastdrag-$($c[0])" ($ok -eq $n) "$ok/$n exact; sizes=$($sizes -join ',')"
  }
  Stop-Process -Id $wa.Id -Force -ErrorAction SilentlyContinue; if ($two) { Stop-Process -Id $wb.Id -Force -ErrorAction SilentlyContinue }
}

if ($StepList -contains "scrollrep") {
  # Manual scrolling repeated SCROLLREP_N times (default 30): exact rows and the session's lost frames.
  $n = if ($env:SCROLLREP_N) { [int]$env:SCROLLREP_N } else { 30 }
  $tex = Join-Path $Out "texture.png"; & python "$Here\stitch.py" make $tex 1800 9000
  $view = Start-Process pwsh -ArgumentList @("-NoProfile", "-File", "$Here\viewer.ps1", "-Image", $tex) -PassThru -WindowStyle Hidden; Start-Sleep 5
  # SCROLLREP_AB=1: interleave sessions with capture exclusion forced off (the trim path, no panels in the
  # region) against the default, same job, to see whether in-region panels cost frames.
  $ab = [bool]$env:SCROLLREP_AB
  $tallies = @{ "on" = @(0, 0); "off" = @(0, 0) }
  $exact = 0; $lost = 0; $detail = @()
  foreach ($j in 1..($(if ($ab) { 2 * $n } else { $n }))) {
    $i = $j; $mode = "on"
    if ($ab) { $i = [int][math]::Ceiling($j / 2); $mode = if ($j % 2) { "on" } else { "off" } }
    $name = "scrollrep-$mode-$i"
    [In]::SetCursorPos(900, 500); for ($k = 0; $k -lt 120; $k++) { [In]::mouse_event(0x0800, 0, 0, 120, [UIntPtr]::Zero) }; Start-Sleep 1
    Store @("screenshot_after_capture.showCard=false", "screenshot_after_capture.openEditor=false")
    $envs = @{ CAP_GPUI_AUTO_SCROLLING = "100,100,1200,700,done=22" }
    if ($mode -eq "off") { $envs["CAP_WINDOW_CAPTURE_EXCLUSION"] = "off" }
    if ($env:SCROLLREP_TRACE) { $envs["CAP_GPUI_SCROLL_TRACE"] = (Join-Path $Out "$name.trace.log"); $envs["RUST_LOG"] = "info,cap_gpui::scrolling_capture=debug" }
    if ($env:SCROLLREP_DUMP) { $envs["CAP_GPUI_SCROLL_DUMP"] = (Join-Path $Out "dump-$name") }
    if ($env:SCROLLREP_POINTER) { $envs["CAP_GPUI_TRACE_POINTER"] = "1" }
    Launch $name $envs; Start-Sleep 2; Calm
    WaitLog "scrolling capture started" 40 | Out-Null; Start-Sleep 1; Click 700 450; Start-Sleep -Milliseconds 500
    [In]::SetCursorPos(700, 450)
    for ($k = 0; $k -lt 12; $k++) { [In]::mouse_event(0x0800, 0, 0, [uint32]4294967176, [UIntPtr]::Zero); Start-Sleep -Milliseconds 600 }
    WaitLog "screenshot captured" 40 | Out-Null; Start-Sleep 2
    $bundle = Get-ChildItem "$P\appdata\screenshots" -Recurse -Filter original.png | Where-Object { $_.LastWriteTime -ge (Get-Item "$P\.launched").LastWriteTime } | Sort-Object LastWriteTime | Select-Object -Last 1
    $r = if ($bundle) { & python "$Here\stitch.py" check $bundle.FullName $tex 100 } else { "height=0 mismatch=999" }
    $stats = (Select-String -Path $script:Log, "$($script:Log).err" -Pattern 'stopped: .*' -ErrorAction SilentlyContinue | Select-Object -Last 1).Matches.Value
    $l = if ($stats -match 'lost=(\d+)') { [int]$Matches[1] } else { -1 }
    $mis = [int](($r -split ' ' | Where-Object { $_ -like 'mismatch=*' }) -replace 'mismatch=', '')
    $h = [int](($r -split ' ' | Where-Object { $_ -like 'height=*' }) -replace 'height=', '')
    $good = $mis -eq 0 -and $h -ge 1400
    if ($good) { $exact++ }
    if ($l -gt 0) { $lost++ }
    $t = $tallies[$mode]; $tallies[$mode] = @(($t[0] + [int]$good), ($t[1] + [int]($l -gt 0)))
    $detail += "${mode}${i}:h=${h},mis=${mis},lost=${l}"
    "$Label $name $r | $stats" | Add-Content (Join-Path $Out "scrollrep.log")
    Stop-App
  }
  if ($ab) { Row "scrollrep-ab" ($exact -eq 2 * $n) "exclusion on: $($tallies['on'][0])/$n exact, $($tallies['on'][1]) with a lost frame; exclusion off: $($tallies['off'][0])/$n exact, $($tallies['off'][1]) with a lost frame; $($detail -join ' ')" }
  else { Row "scrollrep" ($exact -eq $n) "$exact/$n exact; sessions with a lost frame=$lost; $($detail -join ' ')" }
  Stop-Process -Id $view.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "stills") {
  # 1. Settings > Shortcuts scrolled to its Options row, where the Print Screen offer sits.
  Store @(); Launch "still-settings" @{ CAP_GPUI_AUTO_SETTINGS = "hotkeys" }; Start-Sleep 8; Calm; Start-Sleep 1
  # Arrays of one array unroll in PowerShell: pick the largest visible window by hand.
  $wins = [System.Collections.ArrayList]::new(); $sw0 = $null
  foreach ($w in [Wins]::Of([uint32]$script:App.Id)) {
    if ($w[0] -gt -30000) { [void]$wins.Add(($w -join 'x')); if (-not $sw0 -or $w[2] * $w[3] -gt $sw0[2] * $sw0[3]) { $sw0 = $w } }
  }
  "settings windows: $($wins -join ' ')" | Add-Content (Join-Path $Out "run.log")
  if ($sw0) {
    [In]::SetCursorPos($sw0[0] + [int]($sw0[2] * 0.6), $sw0[1] + [int]($sw0[3] / 2)); Start-Sleep -Milliseconds 300
    for ($k = 0; $k -lt 200; $k++) { [In]::mouse_event(0x0800, 0, 0, [uint32]4294967176, [UIntPtr]::Zero); Start-Sleep -Milliseconds 25 }
    [In]::SetCursorPos(5, 5); Start-Sleep 2
    $bmp = New-Object System.Drawing.Bitmap $sw0[2], $sw0[3]; $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($sw0[0], $sw0[1], 0, 0, $bmp.Size); $bmp.Save((Join-Path $Out "still-settings-shortcuts.png")); $g.Dispose(); $bmp.Dispose()
  }
  Row "still-settings" ([bool]$sw0) "window=$($sw0 -join ',')"
  Stop-App
  # 2. Another app holds Print Screen: accepting the offer shows the in-use alert and leaves everything as it was.
  # With the Windows switch on, Windows itself holds the key (RegisterHotKey fails with 1409), so the other
  # app is set up the way it really would be: switch off, then that app takes Print Screen.
  $kb = "HKCU:\Control Panel\Keyboard"
  Set-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -Value 0 -Type DWord
  $holdLog = Join-Path $Out "hold.log"
  $holder = Start-Process pwsh -ArgumentList @("-NoProfile", "-STA", "-File", "$Here\holdkey.ps1", "-Log", $holdLog) -PassThru; Start-Sleep 4
  Store @(); Launch "still-in-use" @{ CAP_GPUI_AUTO_PRINT_SCREEN = "accept" }; WaitLog "takeover undone" 25 | Out-Null; Start-Sleep 3; Calm; Start-Sleep 1
  # The alert is Cap's small top-level window; the still is cropped to it with a margin.
  $dlg = @(AppWindows) | Where-Object { $_[0] -gt -30000 -and $_[2] -lt 700 -and $_[3] -lt 400 -and $_[2] -gt 150 } | Select-Object -First 1
  "in-use windows: $((@(AppWindows) | ForEach-Object { $_ -join 'x' }) -join ' ')" | Add-Content (Join-Path $Out "run.log")
  Shot "still-in-use-alert"
  if ($dlg) { & python -c "import sys; from PIL import Image; x,y,w,h=map(int,sys.argv[2:6]); m=int(60*float(sys.argv[6])); im=Image.open(sys.argv[1]); im.crop((max(0,x-m),max(0,y-m),min(im.width,x+w+m),min(im.height,y+h+m))).save(sys.argv[1].replace('.png','-crop.png'))" (Join-Path $Out "still-in-use-alert.png") $dlg[0] $dlg[1] $dlg[2] $dlg[3] $S }
  $snip = (Get-ItemProperty -Path $kb -Name PrintScreenKeyForSnippingEnabled -ErrorAction SilentlyContinue).PrintScreenKeyForSnippingEnabled
  $area = try { (Get-Content "$P\store" -Raw | ConvertFrom-Json).hotkeys.hotkeys.screenshotArea | ConvertTo-Json -Compress } catch { "?" }
  $undone = (LogLines 'takeover undone') -ne ''
  Row "still-in-use" ($undone -and $snip -eq 0 -and $area -match 'Digit1') "$(Get-Content $holdLog) undone=$undone snip_after=$snip area_after=$area; $(LogLines 'print screen')"
  Key 0x0D; Start-Sleep 1; Stop-App
  Stop-Process -Id $holder.Id -Force -ErrorAction SilentlyContinue
}

if ($StepList -contains "areaab") {
  # The core Area step (fresh profile, picker by hotkey, drag 600,300 -> 1000,600 four seconds after launch),
  # AREAAB_N times, with the picker's input logged.
  $n = if ($env:AREAAB_N) { [int]$env:AREAAB_N } else { 5 }
  $okc = 0; $notes = @()
  foreach ($i in 1..$n) {
    Remove-Item "$P\store" -ErrorAction SilentlyContinue
    Store @(); Launch "areaab-$i" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotArea"; RUST_LOG = "info,cap_gpui::target_overlay=debug" }; Start-Sleep 4
    Drag 600 300 1000 600; WaitLog "screenshot captured" 10 | Out-Null; Start-Sleep 2
    $down = (LogLines 'area mouse down') -ne ''; $cap = (LogLines 'screenshot captured') -ne ''
    if ($cap) { $okc++ }
    Stop-App
    # Previous Area right after, waiting up to 30 s for its export.
    Store @(); Launch "areaab-prev-$i" @{ CAP_GPUI_AUTO_HOTKEY = "screenshotPreviousArea" }
    $t0 = Get-Date; $saved = WaitLog "screenshot saved" 30; $dt = [int]((Get-Date) - $t0).TotalMilliseconds
    $pcap = (LogLines 'screenshot captured') -ne ''
    $notes += "${i}:down=$down,captured=$cap,prev_captured=$pcap,prev_saved=$saved(${dt}ms)"
    Stop-App
  }
  Row "areaab" ($okc -eq $n) "$okc/$n captured; $($notes -join ' ')"
}

Get-Content $Res
