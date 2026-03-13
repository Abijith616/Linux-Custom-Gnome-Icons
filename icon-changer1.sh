#!/bin/bash

# ═══════════════════════════════════════════════════════════════
#  linux-icon-changer
#  Easily replace app & folder icons on any Linux desktop
#  Supports: GNOME, KDE, XFCE, Cinnamon, MATE, Budgie, LXQt
#  Author: https://github.com/yourusername/linux-icon-changer
#  License: MIT
# ═══════════════════════════════════════════════════════════════

set -uo pipefail

VERSION="1.0.0"

# ── Colors ──────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ── Detect Desktop Environment ───────────────────────────────────
detect_de() {
    local de="${XDG_CURRENT_DESKTOP:-}"
    de="${de,,}"  # lowercase

    if [[ "$de" == *"gnome"* ]]; then echo "gnome"
    elif [[ "$de" == *"kde"* || "$de" == *"plasma"* ]]; then echo "kde"
    elif [[ "$de" == *"xfce"* ]]; then echo "xfce"
    elif [[ "$de" == *"cinnamon"* ]]; then echo "cinnamon"
    elif [[ "$de" == *"mate"* ]]; then echo "mate"
    elif [[ "$de" == *"budgie"* ]]; then echo "budgie"
    elif [[ "$de" == *"lxqt"* ]]; then echo "lxqt"
    elif [[ "$de" == *"lxde"* ]]; then echo "lxde"
    elif [[ "$de" == *"unity"* ]]; then echo "unity"
    else echo "unknown"
    fi
}

# ── Detect current icon theme ────────────────────────────────────
detect_icon_theme() {
    local de
    de=$(detect_de)

    case "$de" in
        gnome|budgie|unity)
            gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'" || echo "hicolor"
            ;;
        cinnamon)
            gsettings get org.cinnamon.desktop.interface icon-theme 2>/dev/null | tr -d "'" || echo "hicolor"
            ;;
        mate)
            gsettings get org.mate.interface icon-theme 2>/dev/null | tr -d "'" || echo "hicolor"
            ;;
        kde)
            # KDE stores in kdeglobals
            grep "^Theme=" "$HOME/.config/kdeglobals" 2>/dev/null | cut -d= -f2 || echo "breeze"
            ;;
        xfce)
            xfconf-query -c xsettings -p /Net/IconThemeName 2>/dev/null || echo "hicolor"
            ;;
        *)
            # Fallback: check gtk settings
            grep "gtk-icon-theme-name" "$HOME/.config/gtk-3.0/settings.ini" 2>/dev/null \
                | cut -d= -f2 | tr -d ' ' || echo "hicolor"
            ;;
    esac
}

# ── Collect all visible apps ─────────────────────────────────────
declare -A APP_NAME_MAP   # display name → desktop file path
declare -A APP_ICON_MAP   # display name → current icon value
declare -a APP_LIST       # ordered list of display names

collect_apps() {
    APP_NAME_MAP=()
    APP_ICON_MAP=()
    APP_LIST=()

    local dirs=(
        "/usr/share/applications"
        "/usr/local/share/applications"
        "$HOME/.local/share/applications"
        "/var/lib/snapd/desktop/applications"   # Snap apps
        "/var/lib/flatpak/exports/share/applications"  # Flatpak (system)
        "$HOME/.local/share/flatpak/exports/share/applications"  # Flatpak (user)
    )

    local seen=()

    while IFS= read -r desktop_file; do
        [[ -f "$desktop_file" ]] || continue

        # Skip NoDisplay / Hidden
        grep -qi "^NoDisplay=true" "$desktop_file" 2>/dev/null && continue
        grep -qi "^Hidden=true" "$desktop_file" 2>/dev/null && continue

        # Skip non-Application types (links, dirs)
        local dtype
        dtype=$(grep -m1 "^Type=" "$desktop_file" 2>/dev/null | cut -d= -f2-)
        [[ "$dtype" != "Application" ]] && continue

        local name icon
        name=$(grep -m1 "^Name=" "$desktop_file" 2>/dev/null | cut -d= -f2-)
        icon=$(grep -m1 "^Icon=" "$desktop_file" 2>/dev/null | cut -d= -f2-)

        [[ -z "$name" || -z "$icon" ]] && continue

        # Deduplicate by name
        local key="$name"
        if [[ " ${seen[*]} " == *" $key "* ]]; then continue; fi
        seen+=("$key")

        APP_NAME_MAP["$name"]="$desktop_file"
        APP_ICON_MAP["$name"]="$icon"
        APP_LIST+=("$name")
    done < <(find "${dirs[@]}" -maxdepth 1 -name "*.desktop" 2>/dev/null | sort)

    # Sort alphabetically
    IFS=$'\n' APP_LIST=($(sort <<<"${APP_LIST[*]}")); unset IFS

    # Add folder entry at the top
    APP_LIST=("📁  Folders (Global Theme)" "${APP_LIST[@]}")
    APP_NAME_MAP["📁  Folders (Global Theme)"]="__FOLDER__"
    APP_ICON_MAP["📁  Folders (Global Theme)"]="folder"
}

# ── Arrow-key interactive selector ──────────────────────────────
CHOSEN=""

select_app() {
    local items=("$@")
    local count=${#items[@]}
    local selected=0
    local page_size=18
    local page_start=0

    # Save terminal state and switch to raw mode
    local old_tty
    old_tty=$(stty -g)
    stty raw -echo

    # Cleanup on any exit
    cleanup() {
        stty "$old_tty"
        tput cnorm
        echo -e "\033[?25h"  # show cursor fallback
    }
    trap cleanup EXIT INT TERM

    tput civis 2>/dev/null || true

    render() {
        # Move to top-left and redraw — no flicker from clear
        tput cup 0 0 2>/dev/null || printf '\033[H'

        local de theme
        de=$(detect_de)
        theme=$(detect_icon_theme)

        printf "${BOLD}${CYAN}"
        printf "  ╔════════════════════════════════════════════════════╗\n"
        printf "  ║          🎨  Linux Icon Changer v%-6s            ║\n" "${VERSION}"
        printf "  ║    ↑ ↓  navigate   Enter  select   q  quit        ║\n"
        printf "  ╚════════════════════════════════════════════════════╝\n"
        printf "${RESET}\n"
        printf "  ${DIM}DE: %-10s  Theme: %-20s  Apps: %d${RESET}\n" "${de^}" "$theme" "$count"
        printf "\n"

        local page_end=$(( page_start + page_size ))
        if [[ $page_end -gt $count ]]; then page_end=$count; fi

        printf "  ${DIM}─── %d–%d of %d ───${RESET}\n\n" "$(( page_start + 1 ))" "$page_end" "$count"

        for (( i=page_start; i<page_end; i++ )); do
            local app="${items[$i]}"
            local icon="${APP_ICON_MAP[$app]:-}"
            if [[ $i -eq $selected ]]; then
                printf "  ${GREEN}${BOLD}▶  %-45s${RESET}  ${DIM}%s${RESET}\n" "$app" "$icon"
            else
                printf "  ${DIM}   %-45s${RESET}\n" "$app"
            fi
        done

        # Pad remaining lines to avoid stale text
        local drawn=$(( page_end - page_start ))
        for (( i=drawn; i<page_size; i++ )); do
            printf "  %-60s\n" " "
        done

        printf "\n"
        if [[ $page_end -lt $count ]]; then
            printf "  ${DIM}↓ more below (Page Down to scroll faster)...${RESET}\n"
        else
            printf "  %-60s\n" " "
        fi
    }

    # Initial full clear once
    tput clear 2>/dev/null || printf '\033[2J'

    while true; do
        # Adjust page window
        if [[ $selected -lt $page_start ]]; then
            page_start=$selected
        elif [[ $selected -ge $(( page_start + page_size )) ]]; then
            page_start=$(( selected - page_size + 1 ))
        fi

        render

        # Read one byte
        local k1
        k1=$(dd bs=1 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')

        case "$k1" in
            1b)  # ESC — start of escape sequence
                local k2 k3
                k2=$(dd bs=1 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')
                if [[ "$k2" == "5b" ]]; then  # [
                    k3=$(dd bs=1 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')
                    case "$k3" in
                        41)  # A = Up arrow
                            if [[ $selected -gt 0 ]]; then selected=$(( selected - 1 )); fi
                            ;;
                        42)  # B = Down arrow
                            if [[ $selected -lt $(( count - 1 )) ]]; then selected=$(( selected + 1 )); fi
                            ;;
                        35)  # 5 = Page Up prefix
                            dd bs=1 count=1 2>/dev/null >/dev/null  # consume ~
                            selected=$(( selected - page_size ))
                            if [[ $selected -lt 0 ]]; then selected=0; fi
                            ;;
                        36)  # 6 = Page Down prefix
                            dd bs=1 count=1 2>/dev/null >/dev/null  # consume ~
                            selected=$(( selected + page_size ))
                            if [[ $selected -ge $count ]]; then selected=$(( count - 1 )); fi
                            ;;
                    esac
                fi
                ;;
            0d|0a)  # Enter (CR or LF)
                cleanup
                trap - EXIT INT TERM
                CHOSEN="${items[$selected]}"
                tput clear 2>/dev/null || printf '\033[2J'
                return 0
                ;;
            71|51)  # q or Q
                cleanup
                trap - EXIT INT TERM
                tput clear 2>/dev/null || printf '\033[2J'
                printf "${YELLOW}  Bye! 👋${RESET}\n\n"
                exit 0
                ;;
        esac
    done
}

# ── Update icon cache for the right DE ──────────────────────────
update_cache() {
    local de
    de=$(detect_de)

    # Always update hicolor
    gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor/" 2>/dev/null || true

    # Also update current theme cache if writable
    local theme
    theme=$(detect_icon_theme)
    local theme_dir="/usr/share/icons/${theme}"
    if [[ -w "$theme_dir" ]]; then
        gtk-update-icon-cache -f -t "$theme_dir" 2>/dev/null || true
    fi

    # KDE: additionally run kbuildsycoca
    if [[ "$de" == "kde" ]]; then
        kbuildsycoca5 --noincremental 2>/dev/null || kbuildsycoca6 --noincremental 2>/dev/null || true
    fi

    # XFCE: refresh via xfce4-panel
    if [[ "$de" == "xfce" ]]; then
        xfce4-panel --restart 2>/dev/null || true
    fi
}

# ── Apply folder icon ────────────────────────────────────────────
apply_folder_icon() {
    local new_icon_path="$1"
    local ext="${new_icon_path##*.}"

    # Sanitize extension
    ext="${ext//[^a-zA-Z0-9]/}"
    if [[ -z "$ext" ]]; then
        echo -e "  ${RED}✘ Could not determine file extension.${RESET}"
        return 1
    fi

    local dest_dir="$HOME/.local/share/icons/hicolor/scalable/places"
    mkdir -p "$dest_dir"

    # Common folder icon names across distros/themes
    local folder_names=(
        folder
        folder-documents
        folder-downloads
        folder-music
        folder-pictures
        folder-videos
        folder-publicshare
        folder-templates
        folder-saved-search
        folder-remote
        folder-home
        user-home
        user-desktop
        inode-directory
    )

    echo -e "\n  ${CYAN}Installing folder icons...${RESET}"
    for name in "${folder_names[@]}"; do
        cp -- "$new_icon_path" "${dest_dir}/${name}.${ext}"
        echo -e "  ${DIM}✔ ${name}.${ext}${RESET}"
    done

    update_cache
    echo -e "\n  ${GREEN}${BOLD}✔  Folder icon updated globally!${RESET}"
    echo -e "  ${DIM}Log out and back in to see all folder changes.${RESET}\n"
}

# ── Apply app icon ───────────────────────────────────────────────
apply_app_icon() {
    local app_name="$1"
    local new_icon_path="$2"
    local desktop_file="${APP_NAME_MAP[$app_name]}"
    local ext="${new_icon_path##*.}"
    local icon_name
    icon_name=$(basename "$new_icon_path" ".${ext}")

    # Sanitize icon_name: allow only alphanumeric, dash, underscore, dot
    icon_name="${icon_name//[^a-zA-Z0-9._-]/_}"

    # Guard against empty or traversal names
    if [[ -z "$icon_name" || "$icon_name" == .* ]]; then
        echo -e "  ${RED}✘ Invalid icon filename.${RESET}"
        return 1
    fi

    # Install icon into local hicolor theme
    local icon_dest_dir="$HOME/.local/share/icons/hicolor/scalable/apps"
    mkdir -p "$icon_dest_dir"
    cp -- "$new_icon_path" "${icon_dest_dir}/${icon_name}.${ext}"

    # Copy .desktop file locally if it's a system one
    local desktop_basename
    desktop_basename=$(basename "$desktop_file")
    local local_desktop="$HOME/.local/share/applications/${desktop_basename}"
    mkdir -p "$HOME/.local/share/applications"
    [[ "$desktop_file" != "$local_desktop" ]] && cp -- "$desktop_file" "$local_desktop"

    # Update Icon= line safely using a temp file (avoids sed injection)
    local tmp
    tmp=$(mktemp)
    while IFS= read -r line; do
        if [[ "$line" =~ ^Icon= ]]; then
            printf 'Icon=%s\n' "$icon_name"
        else
            printf '%s\n' "$line"
        fi
    done < "$local_desktop" > "$tmp"
    mv "$tmp" "$local_desktop"

    update_cache

    echo -e "\n  ${GREEN}${BOLD}✔  Icon for '${app_name}' changed!${RESET}"
    echo -e "  ${DIM}Restart the app or re-login to see the change.${RESET}\n"
}

# ── Validate icon file ───────────────────────────────────────────
validate_icon() {
    local path="$1"
    [[ ! -f "$path" ]] && { echo -e "  ${RED}✘ File not found: $path${RESET}"; return 1; }
    local ext="${path##*.}"
    [[ "$ext" != "svg" && "$ext" != "png" && "$ext" != "xpm" ]] && {
        echo -e "  ${YELLOW}⚠  Warning: '$ext' may not be supported. SVG or PNG recommended.${RESET}"
    }
    return 0
}

# ── Check dependencies ───────────────────────────────────────────
check_deps() {
    local missing=()
    command -v gtk-update-icon-cache &>/dev/null || missing+=("gtk-update-icon-cache (libgtk-3-bin / gtk-update-icon-cache)")
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo -e "${YELLOW}  ⚠  Missing optional tools:${RESET}"
        for m in "${missing[@]}"; do
            echo -e "  ${DIM}  - $m${RESET}"
        done
        echo ""
    fi
}

# ── Undo last change ─────────────────────────────────────────────
UNDO_LOG="$HOME/.cache/linux-icon-changer/undo.log"

save_undo() {
    mkdir -p "$(dirname "$UNDO_LOG")"
    echo "$1|$2|$3" >> "$UNDO_LOG"
}

# ── Main ─────────────────────────────────────────────────────────
main() {
    # Check if running in a terminal
    [[ ! -t 0 ]] && { echo "Please run this script in a terminal."; exit 1; }

    check_deps

    echo -e "\n${CYAN}  Scanning installed apps...${RESET}"
    collect_apps

    while true; do
        select_app "${APP_LIST[@]}"

        clear
        echo -e "\n  ${BOLD}Selected:${RESET} ${GREEN}${BOLD}${CHOSEN}${RESET}"
        echo -e "  ${DIM}Current icon: ${APP_ICON_MAP[$CHOSEN]}${RESET}\n"
        echo -e "  ${YELLOW}Enter the full path to your new icon${RESET} ${DIM}(SVG or PNG):${RESET}"
        echo -ne "  > "
        read -r new_path

        # Clean up the path
        new_path="${new_path//\'/}"
        new_path="${new_path//\"/}"
        new_path="${new_path/#\~/$HOME}"

        # Resolve to absolute path and block traversal
        new_path=$(realpath -m -- "$new_path" 2>/dev/null || echo "$new_path")
        if [[ "$new_path" == *".."* ]]; then
            echo -e "  ${RED}✘ Path traversal detected. Aborting.${RESET}"
            sleep 2
            continue
        fi

        if ! validate_icon "$new_path"; then
            sleep 2
            continue
        fi

        if [[ "${APP_NAME_MAP[$CHOSEN]}" == "__FOLDER__" ]]; then
            apply_folder_icon "$new_path"
        else
            apply_app_icon "$CHOSEN" "$new_path"
        fi

        echo -ne "  ${CYAN}Change another icon? (y/n):${RESET} "
        read -r again
        [[ "$again" =~ ^[Yy]$ ]] || break
    done

    clear
    echo -e "\n  ${GREEN}${BOLD}All done! 🎉${RESET}"
    echo -e "  ${DIM}Changes saved to ~/.local/share/icons/ and ~/.local/share/applications/${RESET}\n"
}

main
