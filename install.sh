#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# StormPulse Visualizer (WidgetStormVisualizer) — Selective Installer
# Supports interactive menu (via /dev/tty) and non-interactive CLI flags.
# Compatible with Bash, Zsh, and Fish (via `curl -fsSL ... | bash`)
# Target: KDE Plasma 6 (Garuda Linux Dr460nized, Arch, Fedora, Debian/Ubuntu)
# ==============================================================================

PLASMOID_ID="org.0xheisenbug.widgetstormvisualizer"
REPO_URL="https://github.com/0xHeisenbug/WidgetStormVisualizer"
ARCHIVE_URL="${REPO_URL}/archive/refs/heads/main.tar.gz"
BG_RAW_URL="https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/background/BackgroundStorm.mp4"
BG_FILENAME="BackgroundStorm.mp4"

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/widgetstormvisualizer"
BG_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/wallpapers/WidgetStormVisualizer"

TEMP_DIR=""
PACKAGE_DIR=""
LOCAL_BG_FILE=""
INSTALL_MODE=""   # all | widget | background (empty = interactive menu if TTY)
AUTO_YES=0

# Colors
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

cleanup() {
    if [[ -n "${TEMP_DIR}" && -d "${TEMP_DIR}" ]]; then
        rm -rf "${TEMP_DIR}"
    fi
}
trap cleanup EXIT

usage() {
    cat <<EOF
StormPulse Visualizer (WidgetStormVisualizer) — Installer

Usage:
  ./install.sh [OPTIONS]
  curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash
  curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash -s -- [OPTIONS]

Options:
  --all                           Install Widget + Live Background (BackgroundStorm.mp4)
  --widget-only, --widget         Install KDE Plasma 6 Plasmoid widget only
  --background-only, --background, --bg
                                  Install Live Background (BackgroundStorm.mp4) only
  --bg-dir <path>                 Custom directory for BackgroundStorm.mp4
                                  (default: \${XDG_DATA_HOME:-\$HOME/.local/share}/wallpapers/WidgetStormVisualizer)
  -y, --yes                       Skip non-critical confirmation prompts
  -h, --help                      Show this help message and exit
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all)
                INSTALL_MODE="all"
                shift
                ;;
            --widget-only|--widget)
                INSTALL_MODE="widget"
                shift
                ;;
            --background-only|--background|--bg)
                INSTALL_MODE="background"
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
    local default="${2:-y}"
    local reply=""

    if [[ "${AUTO_YES}" -eq 1 ]]; then
        info "${prompt} -> auto-confirmed (--yes)"
        return 0
    fi

    if has_tty; then
        if [[ "${default}" == "y" ]]; then
            printf "${PURPLE}[?]${RESET} %s [Y/n]: " "${prompt}" > /dev/tty
        else
            printf "${PURPLE}[?]${RESET} %s [y/N]: " "${prompt}" > /dev/tty
        fi
        IFS= read -r reply < /dev/tty || reply=""
    else
        info "Non-interactive session detected — using default '${default}' for: ${prompt}"
        reply="${default}"
    fi

    reply="${reply:-$default}"
    [[ "${reply}" =~ ^[Yy]$ ]]
}

prompt_install_mode() {
    if [[ -n "${INSTALL_MODE}" ]]; then
        return 0
    fi

    if ! has_tty; then
        info "Non-interactive session detected — defaulting to --all (Widget + Live Background)."
        INSTALL_MODE="all"
        return 0
    fi

    local choice=""
    while true; do
        printf "${CYAN}Select what you want to install:${RESET}\n" > /dev/tty
        printf "  ${PURPLE}[1]${RESET} StormPulse Visualizer Widget only (KDE Plasma 6 Plasmoid)\n" > /dev/tty
        printf "  ${PURPLE}[2]${RESET} Storm Background only (BackgroundStorm.mp4)\n" > /dev/tty
        printf "  ${PURPLE}[3]${RESET} Install ALL (Widget + Live Background)  ${DIM}[default]${RESET}\n" > /dev/tty
        printf "  ${PURPLE}[4]${RESET} Cancel\n\n" > /dev/tty
        printf "${PURPLE}[?]${RESET} Enter choice [1-4] (default: 3): " > /dev/tty
        IFS= read -r choice < /dev/tty || choice="3"
        choice="${choice:-3}"

        case "${choice}" in
            1) INSTALL_MODE="widget"; break ;;
            2) INSTALL_MODE="background"; break ;;
            3) INSTALL_MODE="all"; break ;;
            4)
                info "Installation cancelled."
                exit 0
                ;;
            *)
                warn "Invalid selection '${choice}'. Please choose 1, 2, 3, or 4."
                ;;
        esac
    done
    printf "\n" > /dev/tty
}

detect_distro() {
    DISTRO_ID="unknown"
    DISTRO_LIKE=""
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        source /etc/os-release
        DISTRO_ID="${ID:-unknown}"
        DISTRO_LIKE="${ID_LIKE:-}"
    fi

    PKG_MGR="unknown"
    if command -v pacman >/dev/null 2>&1; then
        PKG_MGR="pacman"
    elif command -v apt-get >/dev/null 2>&1; then
        PKG_MGR="apt"
    elif command -v dnf >/dev/null 2>&1; then
        PKG_MGR="dnf"
    elif command -v zypper >/dev/null 2>&1; then
        PKG_MGR="zypper"
    fi
}

install_pkg() {
    local pkg="$1"
    case "${PKG_MGR}" in
        pacman)
            if command -v paru >/dev/null 2>&1; then
                paru -S --needed --noconfirm "${pkg}" || sudo pacman -S --needed "${pkg}"
            elif command -v yay >/dev/null 2>&1; then
                yay -S --needed --noconfirm "${pkg}" || sudo pacman -S --needed "${pkg}"
            else
                sudo pacman -S --needed "${pkg}"
            fi
            ;;
        apt)
            sudo apt-get update -qq && sudo apt-get install -y "${pkg}"
            ;;
        dnf)
            sudo dnf install -y "${pkg}"
            ;;
        zypper)
            sudo zypper install -y "${pkg}"
            ;;
        *)
            return 1
            ;;
    esac
}

check_widget_dependencies() {
    info "Detected distro: ${DISTRO_ID} (package manager: ${PKG_MGR})"

    # 1. kpackagetool6 (Required for KDE Plasma 6)
    if ! command -v kpackagetool6 >/dev/null 2>&1; then
        warn "'kpackagetool6' not found (required for KDE Plasma 6 Plasmoids)."
        case "${PKG_MGR}" in
            pacman)
                if ask_yes_no "Install 'kpackage' via pacman?" "y"; then
                    install_pkg kpackage
                fi
                ;;
            apt)
                if ask_yes_no "Install 'kpackagetool6' via apt?" "y"; then
                    install_pkg kpackagetool6 || install_pkg libkf6package-bin
                fi
                ;;
            dnf)
                if ask_yes_no "Install 'kf6-kpackage' via dnf?" "y"; then
                    install_pkg kf6-kpackage
                fi
                ;;
            *)
                error "Please install KDE Frameworks 6 'kpackagetool6' using your distro's package manager."
                exit 1
                ;;
        esac
    fi

    if ! command -v kpackagetool6 >/dev/null 2>&1; then
        error "'kpackagetool6' is still missing. Make sure you are running KDE Plasma 6."
        exit 1
    fi
    success "kpackagetool6 found."

    # 2. python3 (Required for audio_bridge.py)
    if ! command -v python3 >/dev/null 2>&1; then
        warn "'python3' not found."
        if ask_yes_no "Install 'python3'?" "y"; then
            if [[ "${PKG_MGR}" == "pacman" ]]; then
                install_pkg python
            else
                install_pkg python3
            fi
        fi
    fi

    if ! command -v python3 >/dev/null 2>&1; then
        error "'python3' is required for the audio bridge."
        exit 1
    fi
    success "python3 found ($(python3 --version 2>&1))."

    # 3. cava (Primary audio engine; parec/pw-cat act as fallback)
    if ! command -v cava >/dev/null 2>&1; then
        warn "'cava' is not installed (recommended primary audio capture engine)."
        if [[ "${PKG_MGR}" != "unknown" ]] && ask_yes_no "Install 'cava' automatically via ${PKG_MGR}?" "y"; then
            install_pkg cava || warn "Automatic 'cava' install failed. StormPulse will fall back to PipeWire/PulseAudio monitor if available."
        else
            warn "Skipping 'cava'. StormPulse will attempt to use 'parec' or 'pw-cat' as fallback."
        fi
    else
        success "cava found."
    fi
}

detect_local_paths() {
    local script_dir=""
    if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
        script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    fi

    if [[ -n "${script_dir}" && -f "${script_dir}/package/metadata.json" ]]; then
        PACKAGE_DIR="${script_dir}/package"
    elif [[ -f "${PWD}/package/metadata.json" ]]; then
        PACKAGE_DIR="${PWD}/package"
    fi

    if [[ -n "${script_dir}" && -f "${script_dir}/background/${BG_FILENAME}" ]]; then
        LOCAL_BG_FILE="${script_dir}/background/${BG_FILENAME}"
    elif [[ -f "${PWD}/background/${BG_FILENAME}" ]]; then
        LOCAL_BG_FILE="${PWD}/background/${BG_FILENAME}"
    fi
}

resolve_package_dir() {
    if [[ -n "${PACKAGE_DIR}" && -f "${PACKAGE_DIR}/metadata.json" ]]; then
        info "Using local package directory: ${PACKAGE_DIR}"
        return 0
    fi

    # Remote one-liner execution (`curl -fsSL ... | bash`)
    TEMP_DIR="$(mktemp -d -t widgetstormvisualizer-XXXXXX)"
    info "Downloading WidgetStormVisualizer into temporary directory..."

    if command -v git >/dev/null 2>&1; then
        git clone --depth 1 "${REPO_URL}.git" "${TEMP_DIR}/repo" >/dev/null 2>&1
        PACKAGE_DIR="${TEMP_DIR}/repo/package"
        if [[ -z "${LOCAL_BG_FILE}" && -f "${TEMP_DIR}/repo/background/${BG_FILENAME}" ]]; then
            LOCAL_BG_FILE="${TEMP_DIR}/repo/background/${BG_FILENAME}"
        fi
    elif command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
        curl -fsSL "${ARCHIVE_URL}" | tar -xz -C "${TEMP_DIR}"
        PACKAGE_DIR="$(find "${TEMP_DIR}" -maxdepth 2 -type d -name "package" | head -n 1)"
        if [[ -z "${LOCAL_BG_FILE}" ]]; then
            LOCAL_BG_FILE="$(find "${TEMP_DIR}" -maxdepth 3 -type f -name "${BG_FILENAME}" | head -n 1 || true)"
        fi
    else
        error "Either 'git' or 'curl' + 'tar' is required for remote installation."
        exit 1
    fi

    if [[ -z "${PACKAGE_DIR:-}" || ! -f "${PACKAGE_DIR}/metadata.json" ]]; then
        error "Failed to locate package/metadata.json in downloaded source."
        exit 1
    fi
}

create_default_config() {
    mkdir -p "${CONFIG_DIR}"
    local cava_cfg="${CONFIG_DIR}/cava.conf"
    if [[ ! -f "${cava_cfg}" ]]; then
        cat > "${cava_cfg}" <<'EOF'
# Default CAVA configuration for StormPulse Visualizer (WidgetStormVisualizer)
# Audio bridge auto-selects PipeWire or PulseAudio by default; edit only if needed.

[general]
framerate = 60
bars = 48
autosens = 1
sensitivity = 100
lower_cutoff_freq = 40
higher_cutoff_freq = 14000

[input]
method = pipewire
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 1000
bar_delimiter = 59
frame_delimiter = 10

[smoothing]
monstercat = 0
waves = 0
noise_reduction = 28
EOF
        success "Created default configuration at ${cava_cfg}"
    else
        info "Existing configuration preserved at ${cava_cfg}"
    fi
}

install_plasmoid() {
    chmod +x "${PACKAGE_DIR}/contents/code/audio_bridge.py" 2>/dev/null || true

    # Stop any stale audio bridge before upgrading
    pkill -f "widgetstormvisualizer/contents/code/audio_bridge.py" 2>/dev/null || true

    if kpackagetool6 -t Plasma/Applet -s "${PLASMOID_ID}" >/dev/null 2>&1; then
        info "Existing installation detected — upgrading ${PLASMOID_ID}..."
        kpackagetool6 -t Plasma/Applet -u "${PACKAGE_DIR}"
        success "StormPulse Visualizer upgraded!"
    else
        info "Installing ${PLASMOID_ID}..."
        kpackagetool6 -t Plasma/Applet -i "${PACKAGE_DIR}"
        success "StormPulse Visualizer installed!"
    fi
}

install_background() {
    mkdir -p "${BG_DIR}"
    local dest_file="${BG_DIR}/${BG_FILENAME}"
    local tmp_file="${BG_DIR}/.${BG_FILENAME}.part.$$"

    rm -f "${tmp_file}"

    if [[ -n "${LOCAL_BG_FILE}" && -s "${LOCAL_BG_FILE}" ]]; then
        info "Copying local live background from ${LOCAL_BG_FILE}..."
        if ! cp -f "${LOCAL_BG_FILE}" "${tmp_file}"; then
            rm -f "${tmp_file}"
            error "Failed to copy ${BG_FILENAME} to ${BG_DIR}."
            exit 1
        fi
    else
        info "Downloading ${BG_FILENAME} from GitHub..."
        if command -v curl >/dev/null 2>&1; then
            if ! curl -fL --progress-bar -o "${tmp_file}" "${BG_RAW_URL}"; then
                rm -f "${tmp_file}"
                error "Download failed via curl. Check your internet connection or URL: ${BG_RAW_URL}"
                exit 1
            fi
        elif command -v wget >/dev/null 2>&1; then
            if ! wget -q --show-progress -O "${tmp_file}" "${BG_RAW_URL}"; then
                rm -f "${tmp_file}"
                error "Download failed via wget. Check your internet connection or URL: ${BG_RAW_URL}"
                exit 1
            fi
        else
            error "Neither 'curl' nor 'wget' is available to download ${BG_FILENAME}."
            exit 1
        fi
    fi

    if [[ ! -s "${tmp_file}" ]]; then
        rm -f "${tmp_file}"
        error "Downloaded background file is empty or corrupted. Aborting."
        exit 1
    fi

    mv -f "${tmp_file}" "${dest_file}"
    success "Live background saved to: ${dest_file}"
}

detect_video_wallpaper_plugin() {
    local user_wp_dir="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/wallpapers"
    local sys_wp_dir="/usr/share/plasma/wallpapers"

    if [[ -d "${user_wp_dir}/luisbocanegra.smart.video.wallpaper.reborn" || \
          -d "${sys_wp_dir}/luisbocanegra.smart.video.wallpaper.reborn" ]]; then
        VIDEO_WP_PLUGIN_FOUND=1
        return 0
    fi

    if compgen -G "${user_wp_dir}/*video*wallpaper*" >/dev/null 2>&1 || \
       compgen -G "${sys_wp_dir}/*video*wallpaper*" >/dev/null 2>&1; then
        VIDEO_WP_PLUGIN_FOUND=1
        return 0
    fi

    VIDEO_WP_PLUGIN_FOUND=0
}

print_summary() {
    local installed_widget="$1"
    local installed_bg="$2"

    printf "\n${GREEN}==============================================================${RESET}\n"
    printf "${GREEN}  Installation Complete!${RESET}\n"
    printf "${GREEN}==============================================================${RESET}\n\n"

    if [[ "${installed_widget}" -eq 1 ]]; then
        printf "  ${CYAN}How to add StormPulse Visualizer to your desktop:${RESET}\n"
        printf "    1. Right-click on your desktop -> ${PURPLE}Add Widgets...${RESET}\n"
        printf "    2. Search for ${PURPLE}StormPulse Visualizer${RESET}\n"
        printf "    3. Drag & drop it onto your desktop (e.g. bottom-right corner)\n"
        printf "    4. Right-click the widget -> ${PURPLE}Configure StormPulse Visualizer${RESET}\n"
        printf "       to customize colors, ECG/Lightning mode, sensitivity & FPS.\n\n"
        printf "  ${DIM}Quick standalone test (Bash / Zsh / Fish):${RESET}\n"
        printf "    ${CYAN}plasmawindowed %s${RESET}\n\n" "${PLASMOID_ID}"
    fi

    if [[ "${installed_bg}" -eq 1 ]]; then
        detect_video_wallpaper_plugin
        printf "  ${CYAN}Storm Live Background Location:${RESET}\n"
        printf "    ${PURPLE}%s/%s${RESET}\n\n" "${BG_DIR}" "${BG_FILENAME}"

        if [[ "${VIDEO_WP_PLUGIN_FOUND}" -eq 1 ]]; then
            success "KDE Plasma 6 Video Wallpaper plugin detected!"
            printf "  ${CYAN}How to activate the live wallpaper:${RESET}\n"
            printf "    1. Right-click desktop -> ${PURPLE}Desktop and Wallpaper${RESET}\n"
            printf "    2. Set Wallpaper Type -> ${PURPLE}Smart Video Wallpaper Reborn${RESET}\n"
            printf "    3. Add video file: ${PURPLE}%s/%s${RESET} -> Apply\n\n" "${BG_DIR}" "${BG_FILENAME}"
        else
            printf "  ${YELLOW}Tip — Enable Video Live Wallpaper in KDE Plasma 6:${RESET}\n"
            printf "    1. Right-click desktop -> ${PURPLE}Desktop and Wallpaper${RESET}\n"
            printf "    2. Click ${PURPLE}Get New Plugins...${RESET} next to Wallpaper Type\n"
            printf "    3. Install ${PURPLE}Smart Video Wallpaper Reborn${RESET}\n"
            printf "    4. Select it as Wallpaper Type and pick:\n"
            printf "       ${PURPLE}%s/%s${RESET}\n\n" "${BG_DIR}" "${BG_FILENAME}"
        fi
    fi

    if [[ "${installed_widget}" -eq 1 ]] && command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell >/dev/null 2>&1; then
        if ask_yes_no "Restart plasmashell now so KDE immediately discovers the widget?" "n"; then
            info "Restarting plasma-plasmashell..."
            systemctl --user restart plasma-plasmashell
            success "plasmashell restarted."
        else
            printf "  ${DIM}Tip: If the widget doesn't appear immediately, run:${RESET}\n"
            printf "    ${CYAN}systemctl --user restart plasma-plasmashell${RESET}\n\n"
        fi
    fi
}

main() {
    parse_args "$@"

    printf "\n${PURPLE}⚡ StormPulse Visualizer (WidgetStormVisualizer) Installer${RESET}\n"
    printf "${DIM}   Native KDE Plasma 6 ECG / Lightning Audio Visualizer + Live Background${RESET}\n\n"

    prompt_install_mode
    detect_local_paths

    local do_widget=0
    local do_bg=0
    case "${INSTALL_MODE}" in
        all)        do_widget=1; do_bg=1 ;;
        widget)     do_widget=1 ;;
        background) do_bg=1 ;;
    esac

    if [[ "${do_widget}" -eq 1 ]]; then
        detect_distro
        check_widget_dependencies
        resolve_package_dir
        install_plasmoid
        create_default_config
    fi

    if [[ "${do_bg}" -eq 1 ]]; then
        install_background
    fi

    print_summary "${do_widget}" "${do_bg}"
}

main "$@"
