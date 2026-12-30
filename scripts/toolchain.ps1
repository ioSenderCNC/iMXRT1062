# What the firmware is built with: exact versions, where each comes from and where it goes.
# Read by setup.ps1 and build.ps1. Works in Windows PowerShell 5.1 and in PowerShell 7 on any system.
#
# uv fetches Python, and PlatformIO goes in a Python environment of its own, all under ~/.grblhal-teensy.
# PlatformIO then fetches the compiler and the Teensy libraries named in grblHAL_Teensy4/platformio.ini and
# keeps them in ~/.platformio, shared with the PlatformIO extension for VS Code if you have it.

function Get-Toolchain {
    # Windows PowerShell 5.1 has no $IsWindows, and only runs on Windows.
    $os = 'win'
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        if ($IsMacOS) { $os = 'mac' } elseif ($IsLinux) { $os = 'lin' }
    }
    $arm = $false
    if ($os -ne 'win') { $arm = (& uname -m) -match '^(arm64|aarch64)$' }

    $root = Join-Path $HOME '.grblhal-teensy'
    $exe  = ''; if ($os -eq 'win') { $exe = '.exe' }
    $key  = $os; if ($arm) { $key = "$os-arm" }
    $uvUrl = 'https://github.com/astral-sh/uv/releases/download/0.14.0/uv-'

    # name, folder, file that proves it is there, then per system: download, SHA-256
    $packages = @(
        @{ Name = 'uv 0.14.0'; Dir = "$root/uv/0.14.0"; Marker = "uv$exe"; Get = @{
            'win'     = @("${uvUrl}x86_64-pc-windows-msvc.zip",         '4599e5fcab7f4eb1c1524c2ead0a95f825971b5d32015cdc22477193b4b7e27f')
            'mac'     = @("${uvUrl}x86_64-apple-darwin.tar.gz",         '07fdb9ee2c47f75a690aa112499a47795d16f4d4c6003e1fb039d129a7f75f45')
            'mac-arm' = @("${uvUrl}aarch64-apple-darwin.tar.gz",        '9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1')
            'lin'     = @("${uvUrl}x86_64-unknown-linux-gnu.tar.gz",    '5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9')
            'lin-arm' = @("${uvUrl}aarch64-unknown-linux-gnu.tar.gz",   '8c02faed8eca1fba99194a9ee56c4795ff78d894bb28559cc2898257d7a88fef') } }
    )

    $env = "$root/platformio/6.2.0"
    $bin = "$env/bin"; if ($os -eq 'win') { $bin = "$env/Scripts" }
    @{
        OS          = $os
        Key         = $key
        Root        = $root
        Packages    = $packages
        Uv          = "$root/uv/0.14.0/uv$exe"
        PythonWant  = '3.12'
        PythonDir   = "$root/python"
        PioVersion  = '6.2.0'
        # What PlatformIO itself uses is taken as it was on this day, so it is the same for everybody.
        PioAsOf     = '2026-12-01T00:00:00Z'
        PioEnv      = $env
        PioReady    = "$env/ready"
        Pio         = "$bin/pio$exe"
        Python      = "$bin/python$exe"
    }
}

# The names of whatever is not installed yet. Empty means ready to build. The compiler and libraries are
# not looked at: PlatformIO fetches any that are gone when it builds.
function Get-MissingTools($tc) {
    if (-not (Test-Path $tc.PioReady) -or -not (Test-Path $tc.Pio)) { "PlatformIO $($tc.PioVersion)" }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { 'Git' }
}
