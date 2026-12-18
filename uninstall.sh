#!/usr/bin/env bash
set -Eeuo pipefail

if (( EUID != 0 )); then
    echo "Run this uninstaller with sudo or as root." >&2
    exit 1
fi

state_dir="/var/lib/music-media-downloader"
state_file="$state_dir/apt-packages-installed"
legacy_state_dir="/var/lib/spotify-music-downloader"
legacy_state_file="$legacy_state_dir/apt-packages-installed"
pending=()

is_python_runtime_package() {
    local package="${1%%:*}"
    [[ "$package" == "python3" || "$package" == "python3-minimal" || "$package" == "libpython3-stdlib" ]] && return 0
    [[ "$package" =~ ^python3\.[0-9]+(-minimal)?$ || "$package" =~ ^libpython3\.[0-9]+-(stdlib|minimal)$ ]]
}
for target in /usr/local/bin/music-media-downloader /usr/local/bin/spotify-music-downloader /usr/local/bin/music-downloader; do
    if [[ -e "$target" || -L "$target" ]]; then
        rm -f -- "$target"
        printf 'Removed %s\n' "$target"
    fi
done

for install_root in /opt/music-media-downloader /opt/spotify-music-downloader; do
    if [[ -d "$install_root" ]]; then
        rm -rf -- "$install_root"
        printf 'Removed %s\n' "$install_root"
    fi
done

if [[ -f "$state_file" || -f "$legacy_state_file" ]]; then
    mapfile -t pending < <(cat -- "$state_file" "$legacy_state_file" 2>/dev/null | sort -u)
    progress=true
    while [[ "$progress" == true && ${#pending[@]} -gt 0 ]]; do
        progress=false
        for package in "${pending[@]}"; do
            is_python_runtime_package "$package" && continue
            [[ "$package" =~ ^[a-z0-9][a-z0-9+.-]*(:[a-z0-9-]+)?$ ]] || continue
            dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null | grep -qx installed || continue
            simulation="$(apt-get -s purge "$package" 2>&1)" || continue
            mapfile -t removals < <(awk '$1 == "Remv" || $1 == "Purg" { print $2 }' <<< "$simulation")
            (( ${#removals[@]} )) || continue

            safe=true
            for removal in "${removals[@]}"; do
                if is_python_runtime_package "$removal" || [[ " ${pending[*]} " != *" $removal "* ]]; then
                    safe=false
                    break
                fi
            done
            [[ "$safe" == true ]] || continue

            if apt-get purge -y "$package"; then
                printf 'Removed package installed by this application: %s\n' "$package"
                progress=true
            fi
        done

        mapfile -t pending < <(
            for package in "${pending[@]}"; do
                is_python_runtime_package "$package" && continue
                if dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null | grep -qx installed; then
                    printf '%s\n' "$package"
                fi
            done | sort -u
        )
    done

    if (( ${#pending[@]} )); then
        printf 'Kept packages still required by other installed software: %s\n' "${pending[*]}" >&2
        mkdir -p "$state_dir"
        printf '%s\n' "${pending[@]}" > "$state_file"
    else
        rm -f -- "$state_file"
    fi
fi

for package_state_dir in "$state_dir" "$legacy_state_dir"; do
    if [[ -d "$package_state_dir" ]]; then
        find "$package_state_dir" -mindepth 1 -maxdepth 1 -type f ! -name 'apt-packages-installed' -delete
    fi
done
rm -f -- "$legacy_state_file"
if [[ ${#pending[@]} -gt 0 ]]; then
    [[ ! -d "$legacy_state_dir" ]] || rmdir --ignore-fail-on-non-empty "$legacy_state_dir"
else
    rm -f -- "$state_file"
    for package_state_dir in "$state_dir" "$legacy_state_dir"; do
        [[ ! -d "$package_state_dir" ]] || rmdir --ignore-fail-on-non-empty "$package_state_dir"
    done
fi

if [[ -n "${SUDO_USER:-}" ]]; then
    user_home="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
    if [[ -n "$user_home" && -d "$user_home" ]]; then
        video_dir="$(sudo -u "$SUDO_USER" env HOME="$user_home" xdg-user-dir VIDEOS 2>/dev/null || true)"
        if [[ -n "$video_dir" && "$video_dir" == /* ]]; then
            rm -f -- "$video_dir/.music-downloader-archive.txt"
        fi
        for spotdl_dir in "$user_home/.config/spotdl" "$user_home/.spotdl"; do
            if [[ -d "$spotdl_dir" ]]; then
                rm -rf -- "$spotdl_dir"
                printf 'Removed %s\n' "$spotdl_dir"
            fi
        done
    fi
fi

printf 'Removed application files and state. Downloaded music and videos were preserved.\n'
