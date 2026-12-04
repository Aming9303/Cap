# holdkey.ps1 -Log <file>: registers Print Screen (no modifiers) as a global hotkey of this process, the way
# another screenshot app would, writes "held=<bool>" to <Log>, and keeps it until killed.
param([string]$Log)
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Hk { [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk); }
"@
$held = [Hk]::RegisterHotKey([IntPtr]::Zero, 0x4350, 0x4000, 0x2C)
"held=$held" | Set-Content $Log
[System.Windows.Forms.Application]::Run()
