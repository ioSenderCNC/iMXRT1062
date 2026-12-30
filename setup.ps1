<#
.SYNOPSIS
    Installs everything needed to build this firmware, and brings it up to date. Then run build.ps1.

.DESCRIPTION
    Works on Windows, macOS and Linux. Run it as often as you like: it fetches only what is missing or
    out of date. The tool versions are fixed in scripts/toolchain.ps1, so everybody builds with the same
    ones; after a git pull that moves to newer tools, running this again installs them.

      Windows:      powershell -ExecutionPolicy Bypass -File setup.ps1
      macOS/Linux:  ./setup.sh, which gets PowerShell first if need be

    Without a clone, on Windows, this gets the source into iMXRT1062 in your home folder and then sets up:

      powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/ioSenderCNC/iMXRT1062/HEAD/setup.ps1 | iex"

    Installs VS Code with the extensions this project recommends, and PlatformIO, which fetches the
    compiler and the Teensy libraries. They go in the .grblhal-teensy and .platformio folders in your home
    folder. Nothing is added to your PATH, and no Python of your own is needed or touched.

.PARAMETER NoVSCode
    Leave VS Code and its extensions alone. build.ps1 does not need them.
#>
[CmdletBinding()]
param([switch]$NoVSCode)

# Read from the web and not from a file: get the source, then run the copy in it.
if (-not $PSScriptRoot) {
    & {
        $ErrorActionPreference = 'Stop'
        $repo = 'iMXRT1062'
        $folder = Join-Path $HOME $repo
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            if (Get-Command winget -ErrorAction SilentlyContinue) {
                Write-Host '==> Installing Git' -ForegroundColor Cyan
                & winget install --id Git.Git -e --silent --accept-source-agreements --accept-package-agreements
                $env:Path += ";$env:ProgramFiles\Git\cmd"
            }
            if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Git is needed. Install it (https://git-scm.com/downloads), then run this again.' }
        }
        if (Test-Path "$folder/.git") {
            if ((& git -C $folder remote get-url origin) -notmatch "/$repo(\.git)?$") { throw "$folder is a clone of something else. Move it, then run this again." }
            Write-Host "==> Updating $folder" -ForegroundColor Cyan
            & git -C $folder pull -q --ff-only
            if ($LASTEXITCODE -ne 0) { Write-Host '    Could not update it, probably because it has changes of yours: left as it is' -ForegroundColor Yellow }
        }
        elseif (Test-Path $folder) { throw "$folder is already there and is not a clone. Move it, then run this again." }
        else {
            Write-Host "==> Getting the source into $folder" -ForegroundColor Cyan
            $branch = @(); if ($env:GRBLHAL_BRANCH) { $branch = '-b', $env:GRBLHAL_BRANCH }
            & git clone -q @branch "https://github.com/ioSenderCNC/$repo.git" $folder
            if ($LASTEXITCODE -ne 0) { throw 'Could not get the source. The reason is above.' }
        }
        $more = @(); if ($NoVSCode) { $more = @('-NoVSCode') }
        Set-Location $folder
        & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $folder 'setup.ps1') @more
        if ($LASTEXITCODE -ne 0) { throw 'Setup did not finish. The reason is above.' }
    }
    return
}

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'    # the progress bar makes 5.1 downloads crawl
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

. (Join-Path $PSScriptRoot 'scripts/toolchain.ps1')
$tc = Get-Toolchain

function Say($text) { Write-Host "==> $text" -ForegroundColor Cyan }
function Stop-Setup($text) { Write-Host ''; Write-Host $text -ForegroundColor Yellow; exit 1 }
function Test-Tool($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

# Runs a program and stops the setup if it fails.
function Invoke-Tool($what, $program, $arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) { Stop-Setup "$what failed (exit code $LASTEXITCODE). Run setup.ps1 again; it carries on where it stopped." }
}

function Get-Download($url, $file) {
    for ($try = 1; ; $try++) {
        try { Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing; return }
        catch {
            if ($try -ge 3) { Stop-Setup "Could not download $url`n$($_.Exception.Message)" }
            Start-Sleep -Seconds (3 * $try)
        }
    }
}

# Unpacks into a temporary folder and moves it into place last, so a half-finished install never looks
# like a finished one.
function Install-Package($p) {
    if (Test-Path "$($p.Dir)/$($p.Marker)") { Write-Host "    $($p.Name): already there"; return }
    $url, $sha = $p.Get[$tc.Key]
    Say "Downloading $($p.Name)"

    $parent = Split-Path $p.Dir
    New-Item -ItemType Directory -Force $parent | Out-Null
    $work = Join-Path $parent ('setup-' + [IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory "$work/files" | Out-Null
    try {
        $archive = Join-Path $work (Split-Path $url -Leaf)
        Get-Download $url $archive
        $got = (Get-FileHash $archive -Algorithm SHA256).Hash
        if ($got -ne $sha) { Stop-Setup "$($p.Name): the download is not the expected file.`n  from     $url`n  expected $sha`n  got      $got" }

        # Windows and macOS tar also open zip files; Linux tar does not.
        $tar = 'tar'
        if ($tc.OS -eq 'win') { $tar = "$env:SystemRoot\System32\tar.exe" }
        if ($tc.OS -eq 'lin' -and $archive -like '*.zip') { [IO.Compression.ZipFile]::ExtractToDirectory($archive, "$work/files") }
        else { Invoke-Tool "Unpacking $($p.Name)" $tar @('-xf', $archive, '-C', "$work/files") }

        # Some archives hold one top folder, some do not.
        $from = "$work/files"
        if (-not (Test-Path "$from/$($p.Marker)")) {
            $from = Get-ChildItem $from -Directory | Where-Object { Test-Path "$($_.FullName)/$($p.Marker)" } |
                    Select-Object -First 1 -ExpandProperty FullName
            if (-not $from) { Stop-Setup "$($p.Name): $($p.Marker) is not in the download." }
        }
        if ($tc.OS -ne 'win') { & chmod +x "$from/$($p.Marker)" }
        if (Test-Path $p.Dir) { Remove-Item $p.Dir -Recurse -Force }    # an earlier, broken install
        Move-Item $from $p.Dir
    }
    finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
}

function Install-PlatformIO {
    if (-not (Get-MissingTools $tc)) { Write-Host "    PlatformIO $($tc.PioVersion): already there"; return }
    Say "Downloading Python and PlatformIO $($tc.PioVersion)"
    if (Test-Path $tc.PioEnv) { Remove-Item $tc.PioEnv -Recurse -Force }    # an earlier, broken install
    $env:UV_PYTHON_INSTALL_DIR = $tc.PythonDir
    $env:UV_NO_CONFIG = '1'
    Invoke-Tool 'Installing Python' $tc.Uv @('venv', '-q', '--no-cache', '--managed-python', '--python', $tc.PythonWant, $tc.PioEnv)
    Invoke-Tool 'Installing PlatformIO' $tc.Uv @('pip', 'install', '-q', '--no-cache', '--python', $tc.Python,
        '--default-index', 'https://pypi.org/simple', '--exclude-newer', $tc.PioAsOf, "platformio==$($tc.PioVersion)")
    [IO.File]::WriteAllText($tc.PioReady, "$($tc.PioVersion)`n")
}

# PlatformIO checks each download itself, and says so when there is nothing to do.
function Install-TeensyTools {
    Say 'Teensy compiler and libraries'
    $env:PLATFORMIO_SETTING_ENABLE_TELEMETRY = 'no'
    $env:GIT_TERMINAL_PROMPT = '0'
    foreach ($board in 'teensy41', 'teensy40') {
        Invoke-Tool "Fetching the tools for the $board" $tc.Pio @('pkg', 'install', '-d', (Join-Path $PSScriptRoot 'grblHAL_Teensy4'), '-e', $board)
    }
}

function Find-Code {
    $c = Get-Command code -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    $places = switch ($tc.OS) {
        'win' { "$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin\code.cmd"; "$env:ProgramFiles\Microsoft VS Code\bin\code.cmd" }
        'mac' { '/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code' }
        default { '/usr/bin/code'; '/snap/bin/code' }
    }
    $places | Where-Object { Test-Path $_ } | Select-Object -First 1
}

function Install-VSCode {
    $page = 'https://code.visualstudio.com/download'
    $url = 'https://update.code.visualstudio.com/latest/'
    $work = Join-Path ([IO.Path]::GetTempPath()) ('vscode-' + [IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory $work | Out-Null
    try {
        if ($tc.OS -eq 'win') {
            Say 'Installing VS Code'
            Get-Download "${url}win32-x64-user/stable" "$work\vscode.exe"
            $p = Start-Process "$work\vscode.exe" -ArgumentList '/VERYSILENT', '/NORESTART', '/MERGETASKS=!runcode' -Wait -PassThru
            if ($p.ExitCode -ne 0) { Write-Warning "The VS Code installer ended with code $($p.ExitCode). Get it from $page" }
        }
        elseif ($tc.OS -eq 'mac') {
            Say 'Installing VS Code'
            Get-Download "${url}darwin-universal/stable" "$work/vscode.zip"
            & ditto -x -k "$work/vscode.zip" /Applications
            if ($LASTEXITCODE -ne 0) { Write-Warning "Could not put VS Code in Applications. Get it from $page" }
        }
        else {
            $cpu = 'x64'; if ($tc.Key -eq 'lin-arm') { $cpu = 'arm64' }
            $kind = $null
            if (Test-Tool apt-get) { $kind = 'deb' } elseif (Test-Tool dnf) { $kind = 'rpm' }
            if (-not $kind) { Write-Warning "Install VS Code yourself from $page, then run setup.ps1 again for its extensions."; return }
            Say 'Installing VS Code (asks for your password)'
            Get-Download "${url}linux-$kind-$cpu/stable" "$work/vscode.$kind"
            & chmod -R a+rX $work
            if ($kind -eq 'deb') { & sudo env DEBIAN_FRONTEND=noninteractive apt-get install -yq "$work/vscode.deb" }
            else { & sudo dnf install -y "$work/vscode.rpm" }
            if ($LASTEXITCODE -ne 0) { Write-Warning "VS Code did not install. Get it from $page" }
        }
    }
    finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
}

function Install-Extensions($code) {
    $want = (Get-Content (Join-Path $PSScriptRoot '.vscode/extensions.json') -Raw | ConvertFrom-Json).recommendations
    $env:NODE_NO_WARNINGS = '1'
    $have = @(& $code --list-extensions)
    foreach ($e in $want) {
        $what = 'Installing'; if ($have -contains $e) { $what = 'Checking for updates to' }
        Write-Host "    $what $e"
        & $code --install-extension $e --force | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warning "Extension $e did not install. VS Code offers it again when you open this folder." }
    }
}

# --- the system's own tools ------------------------------------------------------------------------

if ($tc.OS -eq 'mac') {
    & xcode-select -p *> $null
    if ($LASTEXITCODE -ne 0) {
        & xcode-select --install
        Stop-Setup "Git comes with Apple's command line tools. Finish that install, then run setup.ps1 again."
    }
    # The Teensy compiler is made for Intel Macs only.
    & arch -x86_64 /usr/bin/true *> $null
    if ($LASTEXITCODE -ne 0) {
        Stop-Setup "The Teensy compiler is an Intel program, so this Mac needs Apple's Rosetta to run it. Install it from an administrator account with the line below, then run this again.`n  softwareupdate --install-rosetta"
    }
}
if (-not (Test-Tool git)) {
    if ($tc.OS -eq 'win' -and (Test-Tool winget)) {
        Say 'Installing Git'
        & winget install --id Git.Git -e --silent --accept-source-agreements --accept-package-agreements
        $env:Path += ";$env:ProgramFiles\Git\cmd"
    }
    if (-not (Test-Tool git)) { Stop-Setup 'Git is needed. Install it (https://git-scm.com/downloads), then run setup.ps1 again.' }
}
if (-not (Test-Path (Join-Path $PSScriptRoot '.git'))) {
    Stop-Setup "This folder is a download, not a clone, so parts of the firmware are missing. Get it with:`n  git clone --recurse-submodules https://github.com/ioSenderCNC/iMXRT1062.git"
}

# --- the rest of the firmware source ---------------------------------------------------------------

$parts = @(& git -C $PSScriptRoot submodule status)
$fetch = @($parts | Where-Object { $_ -like '-*' } | ForEach-Object { ($_ -split '\s+')[1] })

# After a git pull a part can be older than the firmware expects ('+'). Move it up only when that loses
# nothing: no edits, no branch of your own, and nothing in it that the expected version lacks.
foreach ($part in @($parts | Where-Object { $_ -like '+*' } | ForEach-Object { ($_ -split '\s+')[1] })) {
    $dir = Join-Path $PSScriptRoot $part
    $wanted = ((& git -C $PSScriptRoot ls-files -s -- $part) -split '\s+')[1]
    & git -C $dir symbolic-ref -q HEAD | Out-Null
    $onBranch = $LASTEXITCODE -eq 0
    $behind = $false
    if (-not $onBranch -and -not (& git -C $dir status --porcelain)) {
        & git -C $dir fetch -q
        & git -C $dir merge-base --is-ancestor HEAD $wanted
        $behind = $LASTEXITCODE -eq 0
    }
    if ($behind) { $fetch += $part }
    else { Write-Host "    $part is not at the version the firmware expects, but has work of yours in it: left alone" -ForegroundColor Yellow }
}
if ($fetch) {
    Say "Fetching $($fetch.Count) parts of the firmware source"
    Invoke-Tool 'Fetching the firmware source' git (@('-C', $PSScriptRoot, 'submodule', '-q', 'update', '--init', '--recursive', '--') + $fetch)
}

# --- the build tools -------------------------------------------------------------------------------

Say "Build tools in $($tc.Root)"
foreach ($p in $tc.Packages) { Install-Package $p }
Install-PlatformIO
Install-TeensyTools

# --- the editor ------------------------------------------------------------------------------------

if (-not $NoVSCode) {
    Say 'VS Code'
    $code = Find-Code
    if (-not $code) { Install-VSCode; $code = Find-Code }
    if ($code) { Install-Extensions $code }
}

$left = @(Get-MissingTools $tc)
if ($left) { Stop-Setup "Still missing: $($left -join ', ')" }

$run = './build.sh'
if ($tc.OS -eq 'win') { $run = 'powershell -ExecutionPolicy Bypass -File build.ps1' }
Write-Host ''
Write-Host 'Ready. Build the firmware with:' -ForegroundColor Green
Write-Host "  cd `"$PSScriptRoot`""
Write-Host "  $run"
Write-Host 'or open that folder in VS Code and press Ctrl+Shift+B (Cmd+Shift+B on a Mac).'
exit 0
