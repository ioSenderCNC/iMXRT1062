#!/bin/sh
# Sets up a Mac, Linux computer or Raspberry Pi (64-bit) to build this firmware. Two ways to run it:
#
#   curl -fsSL https://raw.githubusercontent.com/ioSenderCNC/iMXRT1062/HEAD/setup.sh | sh
#       gets the source into iMXRT1062 in your home folder, then sets up
#   ./setup.sh
#       in a clone, now or any time later, to pick up newer tools
#
# setup.ps1 and build.ps1 do the work. They need PowerShell: if you do not have it, a copy goes in
# .grblhal-powershell in your home folder, used by nothing else. On Linux it also installs the few standard
# tools that are missing, and asks for your password to do so. Options are passed on to setup.ps1.

set -eu

REPO=iMXRT1062
NEEDS="git"
PWSH_VERSION=7.7.1

say() { printf '\033[36m==> %s\033[0m\n' "$1"; }
stop() { printf '\n%s\n' "$1" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
as_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }

# Everything is in a function so that a download cut short runs nothing.
main() {
    case "$(uname -s)" in
        Darwin) os=osx ;;
        Linux)  os=linux ;;
        *)      stop 'This is for macOS and Linux. On Windows use setup.ps1.' ;;
    esac
    case "$(uname -m)" in
        x86_64)        cpu=x64 ;;
        arm64|aarch64) cpu=arm64 ;;
        *)             cpu= ;;
    esac
    # A Raspberry Pi can run a 64-bit kernel under a 32-bit system.
    [ -n "$cpu" ] && [ "$(getconf LONG_BIT)" = 64 ] ||
        stop 'This needs a 64-bit system. On a Raspberry Pi, install the 64-bit Raspberry Pi OS.'

    get_tools

    # In a clone, or read from the web by sh?
    here=$(dirname "$0")
    if [ -f "$here/setup.ps1" ] && [ -f "$here/build.ps1" ]; then
        folder=$(cd "$here" && pwd)
    else
        folder=$HOME/$REPO
        get_source
    fi

    get_powershell
    cd "$folder"
    # Input comes from the pipe this script was read from, if any: nothing after it may read that.
    DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 "$pwsh" -NoProfile -File ./setup.ps1 "$@" </dev/null
}

get_tools() {
    if [ $os = osx ]; then
        xcode-select -p >/dev/null 2>&1 && return
        xcode-select --install || true
        stop "Git comes with Apple's command line tools. Finish that install, then run this again."
    fi
    missing=
    for tool in curl tar $NEEDS; do have "$tool" || missing="$missing $tool"; done
    [ -n "$missing" ] || return 0
    say "Installing$missing"
    if have apt-get; then
        packages=$(printf '%s' "$missing" | sed 's/ xz/ xz-utils/; s/ curl/ curl ca-certificates/')
        as_root apt-get update -q
        as_root env DEBIAN_FRONTEND=noninteractive apt-get install -yq $packages
    elif have dnf; then
        as_root dnf install -y $missing
    else
        stop "Install these with your package manager, then run this again:$missing"
    fi
}

get_source() {
    if [ -d "$folder/.git" ]; then
        case "$(git -C "$folder" remote get-url origin)" in
            */"$REPO"|*/"$REPO".git) ;;
            *) stop "$folder is a clone of something else. Move it, then run this again." ;;
        esac
        say "Updating $folder"
        git -C "$folder" pull -q --ff-only || echo "    Could not update it, probably because it has changes of yours: left as it is"
    elif [ -e "$folder" ]; then
        stop "$folder is already there and is not a clone. Move it, then run this again."
    else
        say "Getting the source into $folder"
        git clone -q ${GRBLHAL_BRANCH:+-b "$GRBLHAL_BRANCH"} "https://github.com/ioSenderCNC/$REPO.git" "$folder"
    fi
}

get_powershell() {
    if have pwsh; then pwsh=pwsh; return; fi
    dir=$HOME/.grblhal-powershell/$PWSH_VERSION
    pwsh=$dir/pwsh
    [ ! -x "$pwsh" ] || return 0
    case $os-$cpu in
        linux-x64)   sha=a65a8c81e51dbc4d4f492c737b0a0c635444107748bfb470b04819932dde79eb ;;
        linux-arm64) sha=e406d329edfec0a7c14b97acfce69c58365a4c709c8b682f1b4f71c0988d8ea1 ;;
        osx-x64)     sha=d81d48109194f69b072c2bb518d6adabb5d9b5e7e29df81f1356ab426fb84d90 ;;
        osx-arm64)   sha=3f52dfa9246041c054f5014f43662e0823c25ad4a0e61401c878ad15b7863e27 ;;
    esac
    say "Downloading PowerShell $PWSH_VERSION"
    # Moved into place last, so a half-finished download never looks like a finished one.
    rm -rf "$dir.new" "$dir"
    mkdir -p "$dir.new"
    curl -fsSL --retry 3 -o "$dir.new/pwsh.tar.gz" \
        "https://github.com/PowerShell/PowerShell/releases/download/v$PWSH_VERSION/powershell-$PWSH_VERSION-$os-$cpu.tar.gz"
    if have sha256sum; then got=$(sha256sum "$dir.new/pwsh.tar.gz"); else got=$(shasum -a 256 "$dir.new/pwsh.tar.gz"); fi
    [ "${got%% *}" = $sha ] || stop "The PowerShell download is not the expected file. Run this again."
    tar -xzf "$dir.new/pwsh.tar.gz" -C "$dir.new"
    rm "$dir.new/pwsh.tar.gz"
    chmod +x "$dir.new/pwsh"
    mv "$dir.new" "$dir"
}

main "$@"
