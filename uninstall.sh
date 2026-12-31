#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# StormPulse Visualizer (WidgetStormVisualizer) — Selective Uninstaller
# Supports interactive menu (via /dev/tty) and non-interactive CLI flags.
# Safely removes the KDE Plasma 6 Plasmoid and/or BackgroundStorm.mp4 without
# touching unrelated user files.
# ==============================================================================

PLASMOID_ID="org.0xheisenbug.widgetstormvisualizer"
BG_FILENAME="BackgroundStorm.mp4"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/widgetstormvisualizer"
BG_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/wallpapers/WidgetStormVisualizer"
TMP_RUNTIME_DIR="/tmp/widgetstormvisualizer-$(id -u)"

UNINSTALL_MODE=""   # all | widget | background (empty = interactive menu if TTY)
AUTO_YES=0

PURPLE='\033[1;35m'
CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
DIM='\033[2m'
RESET='\033[0m'

info()    { printf "${CYAN}[INFO]${RESET} %s\n" "$*"; }
success() { printf "${GREEN}[OK]${RESET} %s\n" "$*"; }
warn()    { printf "${YELLOW}[WARN]${RESET} %s\n" "$*"; }
error()   { printf "${RED}[ERROR]${RESET} %s\n" "$*" >&2; }

usage() {
    cat <<EOF
StormPulse Visualizer (WidgetStormVisualizer) — Uninstaller

Usage:
  ./uninstall.sh [OPTIONS]
  curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash
  curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash -s -- [OPTIONS]

Options:
  --all                           Uninstall Widget + Live Background (BackgroundStorm.mp4)
  --widget-only, --widget         Uninstall KDE Plasma 6 Plasmoid widget only
  --background-only, --background, --bg
                                  Remove BackgroundStorm.mp4 only
  --bg-dir <path>                 Custom directory where BackgroundStorm.mp4 was saved
                                  (default: \${XDG_DATA_HOME:-\$HOME/.local/share}/wallpapers/WidgetStormVisualizer)
  -y, --yes                       Skip non-critical confirmation prompts
  -h, --help                      Show this help message and exit
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all)
                UNINSTALL_MODE="all"
                shift
                ;;
            --widget-only|--widget)
                UNINSTALL_MODE="widget"
                shift
                ;;
            --background-only|--background|--bg)
                UNINSTALL_MODE="background"
                shift
                ;;
            --bg-dir)
                if [[ $# -lt 2 || -z "${2:-}" ]]; then
                    error "Option '--bg-dir' requires a directory path."
                    exit 1
                fi
                BG_DIR="$2"
                shift 2
                ;;
            --bg-dir=*)
                BG_DIR="${1#*=}"
                if [[ -z "${BG_DIR}" ]]; then
                    error "Option '--bg-dir=' requires a non-empty directory path."
                    exit 1
                fi
                shift
                ;;
            -y|--yes)
                AUTO_YES=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                printf "Run with --help to see available options.\n" >&2
                exit 1
                ;;
        esac
    done
}

has_tty() {
    [[ -t 1 ]] && (: </dev/tty) 2>/dev/null
}

ask_yes_no() {
    local prompt="$1"
    local default="${2:-n}"
    local reply=""

    if [[ "${AUTO_YES}" -eq 1 ]]; then
        reply="${default}"
        [[ "${reply}" =~ ^[Yy]$ ]]
        return
    fi

    if has_tty; then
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

prompt_uninstall_mode() {
    if [[ -n "${UNINSTALL_MODE}" ]]; then
        return 0
    fi

    if ! has_tty; then
        info "Non-interactive session detected — defaulting to --all."
        UNINSTALL_MODE="all"
        return 0
    fi

    local choice=""
    while true; do
        printf "${CYAN}Select what you want to uninstall:${RESET}\n" > /dev/tty
        printf "  ${PURPLE}[1]${RESET} StormPulse Visualizer Widget only (KDE Plasma 6 Plasmoid)\n" > /dev/tty
        printf "  ${PURPLE}[2]${RESET} Storm Background only (BackgroundStorm.mp4)\n" > /dev/tty
        printf "  ${PURPLE}[3]${RESET} Uninstall ALL (Widget + Live Background)  ${DIM}[default]${RESET}\n" > /dev/tty
        printf "  ${PURPLE}[4]${RESET} Cancel\n\n" > /dev/tty
        printf "${PURPLE}[?]${RESET} Enter choice [1-4] (default: 3): " > /dev/tty
        IFS= read -r choice < /dev/tty || choice="3"
        choice="${choice:-3}"

        case "${choice}" in
            1) UNINSTALL_MODE="widget"; break ;;
            2) UNINSTALL_MODE="background"; break ;;
            3) UNINSTALL_MODE="all"; break ;;
            4)
                info "Uninstallation cancelled."
                exit 0
                ;;
            *)
                warn "Invalid selection '${choice}'. Please choose 1, 2, 3, or 4."
                ;;
        esac
    done
    printf "\n" > /dev/tty
}

uninstall_widget() {
    info "Stopping any active StormPulse audio bridge processes..."
    pkill -f "widgetstormvisualizer/contents/code/audio_bridge.py" 2>/dev/null || true
    pkill -f "widgetstormvisualizer-.*/cava_.*\.conf" 2>/dev/null || true
    success "Background audio helpers stopped."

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

    if [[ -d "${CONFIG_DIR}" ]]; then
        rm -rf "${CONFIG_DIR}"
        success "Removed config directory: ${CONFIG_DIR}"
    fi

    if [[ -d "${TMP_RUNTIME_DIR}" ]]; then
        rm -rf "${TMP_RUNTIME_DIR}"
        success "Removed temp runtime directory: ${TMP_RUNTIME_DIR}"
    fi
}

uninstall_background() {
    local bg_file="${BG_DIR}/${BG_FILENAME}"
    if [[ -f "${bg_file}" ]]; then
        rm -f "${bg_file}"
        success "Removed live background: ${bg_file}"
    else
        warn "Background file not found at ${bg_file}"
    fi

    # Remove directory ONLY if empty (never delete other user wallpapers)
    if [[ -d "${BG_DIR}" ]]; then
        if rmdir "${BG_DIR}" 2>/dev/null; then
            success "Removed empty wallpaper directory: ${BG_DIR}"
        else
            info "Kept ${BG_DIR} because it contains other files."
        fi
    fi
}

main() {
    parse_args "$@"

    printf "\n${PURPLE}⚡ StormPulse Visualizer Uninstaller${RESET}\n\n"

    prompt_uninstall_mode

    local do_widget=0
    local do_bg=0
    case "${UNINSTALL_MODE}" in
        all)        do_widget=1; do_bg=1 ;;
        widget)     do_widget=1 ;;
        background) do_bg=1 ;;
    esac

    if [[ "${do_widget}" -eq 1 ]]; then
        uninstall_widget
    fi

    if [[ "${do_bg}" -eq 1 ]]; then
        uninstall_background
    fi

    printf "\n${GREEN}Uninstall complete.${RESET}\n\n"

    if [[ "${do_widget}" -eq 1 ]] && command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell >/dev/null 2>&1; then
        if ask_yes_no "Restart plasmashell now to refresh your desktop?" "n"; then
            systemctl --user restart plasma-plasmashell
            success "plasmashell restarted."
        fi
    fi
}

main "$@"
