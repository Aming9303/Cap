using System; using System.Runtime.InteropServices; using System.Text;
public static class Disp {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
    public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields;
    public int dmPositionX, dmPositionY; public int dmDisplayOrientation, dmDisplayFixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
    public short dmLogPixels; public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
    public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
  }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public struct DISPLAY_DEVICE { public int cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString; public int StateFlags;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevices(string dev, int i, ref DISPLAY_DEVICE d, int f);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsEx(string dev, ref DEVMODE dm, IntPtr h, int flags, IntPtr p);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsEx(string dev, IntPtr dm, IntPtr h, int flags, IntPtr p);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
  [DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(POINT p, int f);
  [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int t, out uint x, out uint y);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint f, out uint p, out uint m);
  [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint f, ref uint np, byte[] paths, ref uint nm, byte[] modes, IntPtr t);
  [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(byte[] packet);
  [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(byte[] packet);
  public static void Aware() { SetProcessDpiAwarenessContext(new IntPtr(-4)); }
  public static string List() {
    var sb = new StringBuilder();
    for (int i = 0; ; i++) {
      var d = new DISPLAY_DEVICE(); d.cb = Marshal.SizeOf(d);
      if (!EnumDisplayDevices(null, i, ref d, 0)) break;
      var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(dm);
      bool has = EnumDisplaySettings(d.DeviceName, -1, ref dm);
      uint dx = 0, dy = 0;
      if (has && (d.StateFlags & 1) != 0) { var m = MonitorFromPoint(new POINT { X = dm.dmPositionX + 1, Y = dm.dmPositionY + 1 }, 0); if (m != IntPtr.Zero) GetDpiForMonitor(m, 0, out dx, out dy); }
      sb.AppendFormat("{0} '{1}' flags=0x{2:x} {3}x{4} at {5},{6} dpi={7}\n", d.DeviceName, d.DeviceString, d.StateFlags, dm.dmPelsWidth, dm.dmPelsHeight, dm.dmPositionX, dm.dmPositionY, dx);
    }
    sb.AppendFormat("virtual screen {0},{1} {2}x{3}\n", GetSystemMetrics(76), GetSystemMetrics(77), GetSystemMetrics(78), GetSystemMetrics(79));
    return sb.ToString();
  }
  // Moves (and attaches) display `dev` to x,y at w x h. Returns the ChangeDisplaySettingsEx result.
  public static int Place(string dev, int x, int y, int w, int h) {
    var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(dm);
    EnumDisplaySettings(dev, -2, ref dm);
    dm.dmPositionX = x; dm.dmPositionY = y; dm.dmPelsWidth = w; dm.dmPelsHeight = h; dm.dmFields = 0x20 | 0x80000 | 0x100000;
    int r = ChangeDisplaySettingsEx(dev, ref dm, IntPtr.Zero, 0x1 | 0x10000000, IntPtr.Zero);
    ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
    return r;
  }
  // Makes display `dev` the only active one: primary at 0,0 at w x h, every other attached display detached.
  public static string OnlyPrimary(string dev, int w, int h) {
    var sb = new StringBuilder();
    var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(dm); EnumDisplaySettings(dev, -2, ref dm);
    dm.dmPositionX = 0; dm.dmPositionY = 0; dm.dmPelsWidth = w; dm.dmPelsHeight = h; dm.dmFields = 0x20 | 0x80000 | 0x100000;
    sb.AppendFormat("primary {0}={1}; ", dev, ChangeDisplaySettingsEx(dev, ref dm, IntPtr.Zero, 0x1 | 0x10 | 0x10000000, IntPtr.Zero));
    for (int i = 0; ; i++) {
      var d = new DISPLAY_DEVICE(); d.cb = Marshal.SizeOf(d);
      if (!EnumDisplayDevices(null, i, ref d, 0)) break;
      if (d.DeviceName == dev || (d.StateFlags & 1) == 0) continue;
      var off = new DEVMODE(); off.dmSize = (short)Marshal.SizeOf(off);
      off.dmFields = 0x20 | 0x80000 | 0x100000; off.dmPelsWidth = 0; off.dmPelsHeight = 0;
      sb.AppendFormat("detach {0}={1}; ", d.DeviceName, ChangeDisplaySettingsEx(d.DeviceName, ref off, IntPtr.Zero, 0x1 | 0x10000000, IntPtr.Zero));
    }
    sb.AppendFormat("apply={0}", ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero));
    return sb.ToString();
  }
  static readonly int[] Scales = { 100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500 };
  // Sets the scale of every active source whose GDI name is `dev` (\\.\DISPLAYn) to `percent`.
  public static string SetScale(string dev, int percent) {
    uint np, nm; GetDisplayConfigBufferSizes(2, out np, out nm);
    var paths = new byte[np * 72]; var modes = new byte[nm * 64];
    int q = QueryDisplayConfig(2, ref np, paths, ref nm, modes, IntPtr.Zero);
    var sb = new StringBuilder("query=" + q + " paths=" + np + "; ");
    for (int i = 0; i < np; i++) {
      int o = i * 72; uint low = BitConverter.ToUInt32(paths, o); int high = BitConverter.ToInt32(paths, o + 4); uint id = BitConverter.ToUInt32(paths, o + 8);
      // DISPLAYCONFIG_SOURCE_DEVICE_NAME (type 1): header(20) + viewGdiDeviceName[32 wchar]
      var name = new byte[20 + 64]; BitConverter.GetBytes(1).CopyTo(name, 0); BitConverter.GetBytes(name.Length).CopyTo(name, 4);
      BitConverter.GetBytes(low).CopyTo(name, 8); BitConverter.GetBytes(high).CopyTo(name, 12); BitConverter.GetBytes(id).CopyTo(name, 16);
      DisplayConfigGetDeviceInfo(name); string gdi = Encoding.Unicode.GetString(name, 20, 64).TrimEnd('\0');
      var get = new byte[32]; BitConverter.GetBytes(-3).CopyTo(get, 0); BitConverter.GetBytes(32).CopyTo(get, 4);
      BitConverter.GetBytes(low).CopyTo(get, 8); BitConverter.GetBytes(high).CopyTo(get, 12); BitConverter.GetBytes(id).CopyTo(get, 16);
      int g = DisplayConfigGetDeviceInfo(get); int min = BitConverter.ToInt32(get, 20), cur = BitConverter.ToInt32(get, 24), max = BitConverter.ToInt32(get, 28);
      sb.AppendFormat("{0} get={1} min={2} cur={3} max={4}", gdi, g, min, cur, max);
      if (gdi == dev) {
        int want = Array.IndexOf(Scales, percent); int rel = want + min; // recommended index = -min
        var set = new byte[24]; BitConverter.GetBytes(-4).CopyTo(set, 0); BitConverter.GetBytes(24).CopyTo(set, 4);
        BitConverter.GetBytes(low).CopyTo(set, 8); BitConverter.GetBytes(high).CopyTo(set, 12); BitConverter.GetBytes(id).CopyTo(set, 16); BitConverter.GetBytes(rel).CopyTo(set, 20);
        sb.AppendFormat(" set rel={0} -> {1}", rel, DisplayConfigSetDeviceInfo(set));
      }
      sb.Append("; ");
    }
    return sb.ToString();
  }
}
