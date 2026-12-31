#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# StormPulse Visualizer (WidgetStormVisualizer) — Uninstaller
# Removes the KDE Plasma 6 Plasmoid, stops background audio helpers, and
# cleans up configuration & temporary runtime files.
# ==============================================================================

PLASMOID_ID="org.0xheisenbug.widgetstormvisualizer"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/widgetstormvisualizer"
TMP_RUNTIME_DIR="/tmp/widgetstormvisualizer-$(id -u)"
AUTO_YES=0

for arg in "$@"; do
    case "${arg}" in
        -y|--yes) AUTO_YES=1 ;;
    esac
done

PURPLE='\033[1;35m'
CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RESET='\033[0m'

info()    { printf "${CYAN}[INFO]${RESET} %s\n" "$*"; }
success() { printf "${GREEN}[OK]${RESET} %s\n" "$*"; }
warn()    { printf "${YELLOW}[WARN]${RESET} %s\n" "$*"; }

ask_yes_no() {
    local prompt="$1"
    local default="${2:-n}"
    local reply=""

    if [[ "${AUTO_YES}" -eq 1 ]]; then
        reply="${default}"
        [[ "${reply}" =~ ^[Yy]$ ]]
        return
    fi

    if [[ -t 1 ]] && (: </dev/tty) 2>/dev/null; then
        if [[ "${default}" == "y" ]]; then
            printf "${PURPLE}[?]${RESET} %s [Y/n]: " "${prompt}" > /dev/tty
        else
            printf "${PURPLE}[?]${RESET} %s [y/N]: " "${prompt}" > /dev/tty
        fi
        IFS= read -r reply < /dev/tty || reply=""
    else
        reply="${default}"
    fi

    reply="${reply:-$default}"
    [[ "${reply}" =~ ^[Yy]$ ]]
}

main() {
    printf "\n${PURPLE}⚡ StormPulse Visualizer Uninstaller${RESET}\n\n"

    # 1. Stop any running audio_bridge.py or widget-owned cava processes
    info "Stopping any active StormPulse audio bridge processes..."
    pkill -f "widgetstormvisualizer/contents/code/audio_bridge.py" 2>/dev/null || true
    pkill -f "widgetstormvisualizer-.*/cava_.*\.conf" 2>/dev/null || true
    success "Background audio helpers stopped."

    # 2. Remove Plasmoid via kpackagetool6
    if command -v kpackagetool6 >/dev/null 2>&1; then
        if kpackagetool6 -t Plasma/Applet -s "${PLASMOID_ID}" >/dev/null 2>&1; then
            info "Removing Plasmoid (${PLASMOID_ID})..."
            kpackagetool6 -t Plasma/Applet -r "${PLASMOID_ID}"
            success "Plasmoid removed."
        else
            warn "Plasmoid ${PLASMOID_ID} is not currently installed."
        fi
    else
        warn "'kpackagetool6' not found; removing user plasmoid directory directly if present."
        rm -rf "${HOME}/.local/share/plasma/plasmoids/${PLASMOID_ID}"
    fi

    # 3. Clean up config & temp files
    if [[ -d "${CONFIG_DIR}" ]]; then
        rm -rf "${CONFIG_DIR}"
        success "Removed config directory: ${CONFIG_DIR}"
    fi

    if [[ -d "${TMP_RUNTIME_DIR}" ]]; then
        rm -rf "${TMP_RUNTIME_DIR}"
        success "Removed temp runtime directory: ${TMP_RUNTIME_DIR}"
    fi

    printf "\n${GREEN}StormPulse Visualizer has been completely uninstalled.${RESET}\n\n"

    if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell >/dev/null 2>&1; then
        if ask_yes_no "Restart plasmashell now to refresh your desktop?" "n"; then
            systemctl --user restart plasma-plasmashell
            success "plasmashell restarted."
        fi
    fi
}

main "$@"
