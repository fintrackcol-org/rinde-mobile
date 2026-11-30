# Enciende el emulador (si no está) y deja las ventanas armadas:
# VS Code a la izquierda y el emulador angosto a la derecha, sin taparse.
# Lo llama VS Code antes de F5 («Rinde · Emulador»); también se puede correr solo:
#   powershell -ExecutionPolicy Bypass -File tool/emulador.ps1
param(
  [string]$Avd = 'Medium_Phone_API_36',
  # Ancho del emulador, en fracción de la pantalla (el resto queda para VS Code).
  [double]$Fraccion = 0.26
)
$ErrorActionPreference = 'Stop'

Add-Type @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class Ventanas {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int alto, uint flags);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  public delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr p);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  public static IntPtr Buscar(string inicio) {
    IntPtr hallada = IntPtr.Zero;
    EnumWindows((h, p) => {
      if (!IsWindowVisible(h)) return true;
      var s = new StringBuilder(256); GetWindowText(h, s, 256);
      if (s.ToString().StartsWith(inicio)) { hallada = h; return false; }
      return true;
    }, IntPtr.Zero);
    return hallada;
  }
}
'@
[Ventanas]::SetProcessDPIAware() | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea  # en píxeles reales

$sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$adb = Join-Path $sdk 'platform-tools\adb.exe'
$emulador = Join-Path $sdk 'emulator\emulator.exe'

function EmuladorListo {
  $dispositivos = & $adb devices 2>$null
  return [bool]($dispositivos | Select-String -Pattern '^emulator-\d+\s+device')
}

if (-not (EmuladorListo)) {
  # Tamaño: que el teléfono quepa a lo alto de la pantalla (el emulador recuerda esta escala).
  $ini = Join-Path $env:USERPROFILE ".android\avd\$((Get-Content (Join-Path $env:USERPROFILE ".android\avd\$Avd.ini") | Select-String '^path=').ToString().Split('\')[-1])\emulator-user.ini"
  if (Test-Path $ini) {
    # El emulador multiplica su escala por el zoom de Windows (125 %, 150 %…): se descuenta.
    $zoom = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero).DpiY / 96
    $escala = [math]::Round(($area.Height * 0.86) / 2400 / $zoom, 3)
    (Get-Content $ini) -replace '^window\.scale = .*', "window.scale = $escala" | Set-Content $ini
  }
  Write-Host "Encendiendo el emulador $Avd..."
  Start-Process -FilePath $emulador -ArgumentList "-avd $Avd -no-boot-anim" -WindowStyle Hidden
  $limite = (Get-Date).AddMinutes(4)
  while (-not (EmuladorListo)) {
    if ((Get-Date) -gt $limite) { throw 'El emulador no respondió en 4 minutos.' }
    Start-Sleep -Seconds 2
  }
  while (((& $adb -e shell getprop sys.boot_completed 2>$null) -join '').Trim() -ne '1') {
    if ((Get-Date) -gt $limite) { throw 'El emulador no terminó de arrancar en 4 minutos.' }
    Start-Sleep -Seconds 2
  }
  Write-Host 'Emulador listo.'
}

# Que la pantalla no se duerma mientras se trabaja (si no, se ve negra).
& $adb -e shell input keyevent KEYCODE_WAKEUP 2>$null | Out-Null
& $adb -e shell svc power stayon true 2>$null | Out-Null
& $adb -e shell wm dismiss-keyguard 2>$null | Out-Null

# Acomodar: el emulador a la derecha, VS Code en el resto.
$anchoEmulador = [int]($area.Width * $Fraccion)
$xEmulador = $area.Right - $anchoEmulador
$ventanaEmulador = [IntPtr]::Zero
for ($i = 0; $i -lt 20 -and $ventanaEmulador -eq [IntPtr]::Zero; $i++) {
  $ventanaEmulador = [Ventanas]::Buscar('Android Emulator')
  if ($ventanaEmulador -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 500 }
}
if ($ventanaEmulador -ne [IntPtr]::Zero) {
  $r = New-Object Ventanas+RECT
  [Ventanas]::GetWindowRect($ventanaEmulador, [ref]$r) | Out-Null
  # Solo se mueve (cambiarle el tamaño desde fuera deforma la pantalla): pegado arriba a la derecha,
  # dejando el espacio de la barra lateral del emulador.
  $barra = [int](80 * $area.Height / 1032)
  $x = $area.Right - ($r.Right - $r.Left) - $barra
  [Ventanas]::SetWindowPos($ventanaEmulador, [IntPtr]::Zero, $x, $area.Top, 0, 0, 0x0001 -bor 0x0004) | Out-Null
  $xEmulador = $x
}

$code = Get-Process -Name Code -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($code) {
  [Ventanas]::ShowWindow($code.MainWindowHandle, 9) | Out-Null  # restaurar si estaba maximizada
  [Ventanas]::SetWindowPos($code.MainWindowHandle, [IntPtr]::Zero, $area.Left, $area.Top, $xEmulador - $area.Left, $area.Height, 0x0004) | Out-Null
}
Write-Host 'Ventanas acomodadas: VS Code a la izquierda, emulador a la derecha.'
