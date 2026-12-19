param(
  [string]$Action = "shot",
  [int]$X = 0,
  [int]$Y = 0,
  [string]$Keys = ""
)
# Plan B de control de pantalla: focus | shot | click -X -Y | keys -Keys (SendKeys). Captura en out\screen.png
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class W {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int dx, int dy, int d, int e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, int f, int e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
[W]::SetProcessDPIAware() | Out-Null

function Show-Studio {
  $p = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($p) {
    [W]::ShowWindow($p.MainWindowHandle, 3) | Out-Null
    [W]::keybd_event(0x12, 0, 0, 0); [W]::keybd_event(0x12, 0, 2, 0)
    [W]::SetForegroundWindow($p.MainWindowHandle) | Out-Null
    Start-Sleep -Milliseconds 600
  }
}

function Save-Shot {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $dir = Join-Path $PSScriptRoot "out"
  New-Item -ItemType Directory -Force $dir | Out-Null
  $f = Join-Path $dir "screen.png"
  $bmp.Save($f, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  Write-Output $f
}

switch ($Action) {
  "focus" { Show-Studio; Save-Shot }
  "shot" { Save-Shot }
  "click" {
    Show-Studio
    [W]::SetCursorPos($X, $Y) | Out-Null
    Start-Sleep -Milliseconds 150
    [W]::mouse_event(0x02, 0, 0, 0, 0); [W]::mouse_event(0x04, 0, 0, 0, 0)
    Start-Sleep -Milliseconds 900
    Save-Shot
  }
  "keys" {
    Show-Studio
    [System.Windows.Forms.SendKeys]::SendWait($Keys)
    Start-Sleep -Milliseconds 900
    Save-Shot
  }
}
