#!/bin/sh
# Builds the firmware on macOS and Linux. Run setup.sh once first. Options are those of build.ps1:
#   ./build.sh -Boards        ./build.sh -New mymachine -Board "name"        ./build.sh -Machine mymachine
cd "$(dirname "$0")" || exit 1
pwsh=pwsh
if ! command -v pwsh >/dev/null 2>&1; then
    # The copy setup.sh fetched.
    pwsh=$(ls -d "$HOME"/.grblhal-powershell/*/pwsh 2>/dev/null | tail -1)
    [ -n "$pwsh" ] || { echo 'Not set up yet. Run ./setup.sh first.' >&2; exit 1; }
fi
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
exec "$pwsh" -NoProfile -File ./build.ps1 "$@"
