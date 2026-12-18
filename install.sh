#!/usr/bin/env bash
set -Eeuo pipefail

if (( EUID != 0 )); then
    echo "Run this installer with sudo or as root." >&2
    exit 1
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source_script="$script_dir/music-media-downloader"
command_path="/usr/local/bin/music-media-downloader"
install_root="/opt/music-media-downloader"
venv="$install_root/venv"
state_dir="/var/lib/music-media-downloader"
state_file="$state_dir/apt-packages-installed"
packages=(python3 python3-venv ffmpeg xdg-user-dirs id3v2)

[[ -f "$source_script" ]] || { echo "Cannot find $source_script." >&2; exit 1; }

mkdir -p "$state_dir"
legacy_state_file="/var/lib/spotify-music-downloader/apt-packages-installed"
if [[ -f "$legacy_state_file" ]]; then
    cat -- "$legacy_state_file" >> "$state_file"
    sort -u -o "$state_file" "$state_file"
fi
before="$(mktemp)"
trap 'rm -f -- "$before"' EXIT
dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 2>/dev/null |
    awk '$1 == "installed" { print $2 }' | sort -u > "$before"

missing=()
for package in "${packages[@]}"; do
    if ! dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null | grep -qx installed; then
        missing+=("$package")
    fi
done

record_new_packages() {
    local state_tmp
    state_tmp="$(mktemp "$state_dir/.packages.XXXXXX")"
    {
        [[ ! -f "$state_file" ]] || cat -- "$state_file"
        dpkg-query -W -f='${db:Status-Status} ${binary:Package}\n' 2>/dev/null |
            awk '$1 == "installed" { print $2 }' |
            while IFS= read -r package; do
                grep -Fxq -- "$package" "$before" || printf '%s\n' "$package"
            done
    } | sort -u > "$state_tmp"
    install -m 0600 "$state_tmp" "$state_file"
    rm -f -- "$state_tmp"
}

if (( ${#missing[@]} )); then
    apt-get update
    if ! apt-get install -y --no-install-recommends "${missing[@]}"; then
        record_new_packages
        exit 1
    fi
    record_new_packages
fi

if [[ ! -x "$venv/bin/python" ]]; then
    rm -rf -- "$venv"
    install -d -m 0755 "$install_root"
    python3 -m venv "$venv"
fi

"$venv/bin/python" -m pip install --disable-pip-version-check --upgrade spotdl

legacy_deno="/opt/spotify-music-downloader/.config/spotdl/deno"
if [[ ! -x "$install_root/.config/spotdl/deno" && -x "$legacy_deno" ]]; then
    install -D -m 0755 "$legacy_deno" "$install_root/.config/spotdl/deno"
fi

if [[ ! -x "$install_root/.config/spotdl/deno" ]]; then
    if ! HOME="$install_root" "$venv/bin/python" -m spotdl --download-deno; then
        printf 'Warning: Deno could not be installed. Some YouTube downloads may fail.\n' >&2
    fi
fi

install -D -m 0755 "$source_script" "$command_path"
rm -f -- /usr/local/bin/spotify-music-downloader /usr/local/bin/music-downloader
rm -rf -- /opt/spotify-music-downloader
rm -f -- "$legacy_state_file"
rmdir --ignore-fail-on-non-empty /var/lib/spotify-music-downloader 2>/dev/null || true
printf 'Installed %s\n' "$command_path"
