# holdkey.ps1 -Log <file>: registers Print Screen (no modifiers) as a global hotkey of this process's own
# window, the way another screenshot app would, writes "held=<bool> err=<code>" to <Log>, keeps it until killed.
param([string]$Log)
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Hk { [DllImport("user32.dll", SetLastError = true)] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk); }
"@
$f = New-Object System.Windows.Forms.Form; $f.ShowInTaskbar = $false; $f.WindowState = "Minimized"
$f.Add_Shown({
  $held = [Hk]::RegisterHotKey($f.Handle, 0x4350, 0, 0x2C)
  "held=$held err=$([System.Runtime.InteropServices.Marshal]::GetLastWin32Error())" | Set-Content $Log
})
[System.Windows.Forms.Application]::Run($f)
