# rig.ps1 -Out <dir> [-Scale 150] [-Side left|right|above]: adds one virtual 1920x1080 display (signed Virtual
# Display Driver, installed with nefcon), places it beside the primary (left = negative origin) and sets its
# scale. Prints the layout before and after. Leaves the primary as it is.
param([string]$Out, [int]$Scale = 150, [string]$Side = "left")
$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
Add-Type -Path "$Here\Display.cs"
[Disp]::Aware()
"== before"; [Disp]::List()
$w = Join-Path $env:RUNNER_TEMP "vdd"; New-Item -ItemType Directory -Force -Path $w | Out-Null
Invoke-WebRequest -UseBasicParsing "https://github.com/nefarius/nefcon/releases/download/v1.21.1/nefcon_v1.21.1.zip" -OutFile "$w\nefcon.zip"
Invoke-WebRequest -UseBasicParsing "https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.5.2/Signed-Driver-v24.12.24-x64.zip" -OutFile "$w\vdd.zip"
Expand-Archive "$w\nefcon.zip" "$w\nefcon" -Force; Expand-Archive "$w\vdd.zip" "$w\vdd" -Force
Get-ChildItem -Recurse "$w\vdd" | Select-Object FullName, Length | Format-Table -AutoSize | Out-String -Width 300
$inf = Get-ChildItem -Recurse "$w\vdd" -Filter *.inf | Select-Object -First 1
$hwid = (Select-String -Path $inf.FullName -Pattern 'Root\\[A-Za-z0-9_]+' | Select-Object -First 1).Matches.Value
"inf=$($inf.FullName) hwid=$hwid"
foreach ($cer in Get-ChildItem -Recurse "$w\vdd" -Include *.cer, *.crt) { certutil -addstore -f TrustedPublisher $cer.FullName | Out-Null; certutil -addstore -f Root $cer.FullName | Out-Null; "cert $($cer.Name)" }
$cat = Get-ChildItem -Recurse "$w\vdd" -Filter *.cat | Select-Object -First 1
if ($cat) {
  $sig = Get-AuthenticodeSignature $cat.FullName; "catalog signer: $($sig.SignerCertificate.Subject) status=$($sig.Status)"
  # Trust the publisher up front, or PnP stops on "Would you like to install this device software?".
  $cer = Join-Path $w "signer.cer"; [System.IO.File]::WriteAllBytes($cer, $sig.SignerCertificate.Export("Cert"))
  certutil -addstore -f TrustedPublisher $cer | Out-Null; "trusted publisher added"
}
New-Item -ItemType Directory -Force -Path "C:\VirtualDisplayDriver" | Out-Null
Copy-Item (Join-Path $inf.DirectoryName "vdd_settings.xml") "C:\VirtualDisplayDriver\vdd_settings.shipped.xml" -ErrorAction SilentlyContinue
@"
<?xml version='1.0' encoding='utf-8'?>
<vdd_settings>
  <monitors><count>1</count></monitors>
  <gpu><friendlyname>default</friendlyname></gpu>
  <global><g_refresh_rate>60</g_refresh_rate></global>
  <resolutions><resolution><width>1920</width><height>1080</height><refresh_rate>60</refresh_rate></resolution></resolutions>
</vdd_settings>
"@ | Set-Content "C:\VirtualDisplayDriver\vdd_settings.xml"
"1" | Set-Content "C:\VirtualDisplayDriver\option.txt"
$nef = Get-ChildItem -Recurse "$w\nefcon" -Filter nefconc.exe | Where-Object { $_.FullName -match 'x64' } | Select-Object -First 1
& $nef.FullName --create-device-node --class-name Display --class-guid "4D36E968-E325-11CE-BFC1-08002BE10318" --hardware-id $hwid
$p = Start-Process $nef.FullName -ArgumentList @("--install-driver", "--inf-path", "`"$($inf.FullName)`"") -PassThru -NoNewWindow
if (-not $p.WaitForExit(120000)) { "nefcon install timed out"; Stop-Process -Id $p.Id -Force; pnputil /add-driver $inf.FullName /install }
else { "nefcon exit $($p.ExitCode)" }
Start-Sleep 10
pnputil /enum-devices /class Display | Out-String -Width 300
"== after install"; $list = [Disp]::List(); $list
$second = ($list -split "`n" | Where-Object { $_ -match "^(\\\\\.\\DISPLAY\d+) '([^']*)'" -and $_ -notmatch "flags=0x[0-9a-f]*[4567cdef]\b" -and $_ -match 'Virtual|Mtt|IddCx|VDD' } | Select-Object -First 1)
if (-not $second) { $second = ($list -split "`n" | Where-Object { $_ -match "^\\\\\.\\DISPLAY\d+ '[^']*(Virtual|Mtt|IddCx|VDD)" } | Select-Object -First 1) }
"second: $second"
if ($second -match "^(\\\\\.\\DISPLAY\d+)") {
  $dev = $Matches[1]
  $x = switch ($Side) { "left" { -1920 } "right" { 1920 } default { 0 } }; $y = if ($Side -eq "above") { -1080 } else { 0 }
  "place $dev at $x,$y -> $([Disp]::Place($dev, $x, $y, 1920, 1080))"
  Start-Sleep 3
  "scale: $([Disp]::SetScale($dev, $Scale))"
  Start-Sleep 3
  "== final"; [Disp]::List()
  $dev | Set-Content (Join-Path $Out "second.txt")
}
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
$vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bmp = New-Object System.Drawing.Bitmap $vs.Width, $vs.Height; $g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($vs.X, $vs.Y, 0, 0, $bmp.Size); $bmp.Save((Join-Path $Out "virtual-screen.png")); "virtual screen grab $($vs)"
