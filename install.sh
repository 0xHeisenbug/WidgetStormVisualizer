#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# StormPulse Visualizer (WidgetStormVisualizer) — One-Command Installer
# Compatible with Bash, Zsh, and Fish (via `curl -fsSL ... | bash`)
# Target: KDE Plasma 6 (Garuda Linux Dr460nized, Arch, Fedora, Debian/Ubuntu)
# ==============================================================================

PLASMOID_ID="org.0xheisenbug.widgetstormvisualizer"
REPO_URL="https://github.com/0xHeisenbug/WidgetStormVisualizer"
ARCHIVE_URL="${REPO_URL}/archive/refs/heads/main.tar.gz"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/widgetstormvisualizer"
TEMP_DIR=""
AUTO_YES=0

for arg in "$@"; do
    case "${arg}" in
        -y|--yes) AUTO_YES=1 ;;
    esac
done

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

ask_yes_no() {
    local prompt="$1"
    local default="${2:-y}"
    local reply=""

    if [[ "${AUTO_YES}" -eq 1 ]]; then
        info "${prompt} -> auto-confirmed (--yes)"
        return 0
    fi

    # Safe check for an actual controlling terminal (works with `curl ... | bash` and non-interactive CI/pipes)
    if [[ -t 1 ]] && (: </dev/tty) 2>/dev/null; then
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

check_dependencies() {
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

resolve_package_dir() {
    local script_dir=""
    if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
        script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    fi

    if [[ -n "${script_dir}" && -f "${script_dir}/package/metadata.json" ]]; then
        PACKAGE_DIR="${script_dir}/package"
        info "Using local package directory: ${PACKAGE_DIR}"
        return 0
    fi

    if [[ -f "${PWD}/package/metadata.json" ]]; then
        PACKAGE_DIR="${PWD}/package"
        info "Using local package directory: ${PACKAGE_DIR}"
        return 0
    fi

    # Remote one-liner execution (`curl -fsSL ... | bash`)
    TEMP_DIR="$(mktemp -d -t widgetstormvisualizer-XXXXXX)"
    info "Downloading WidgetStormVisualizer into temporary directory..."

    if command -v git >/dev/null 2>&1; then
        git clone --depth 1 "${REPO_URL}.git" "${TEMP_DIR}/repo" >/dev/null 2>&1
        PACKAGE_DIR="${TEMP_DIR}/repo/package"
    elif command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
        curl -fsSL "${ARCHIVE_URL}" | tar -xz -C "${TEMP_DIR}"
        PACKAGE_DIR="$(find "${TEMP_DIR}" -maxdepth 2 -type d -name "package" | head -n 1)"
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
lower_cutoff_freq = 45
higher_cutoff_freq = 12000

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
noise_reduction = 55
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

main() {
    printf "\n${PURPLE}⚡ StormPulse Visualizer (WidgetStormVisualizer) Installer${RESET}\n"
    printf "${DIM}   Native KDE Plasma 6 ECG / Lightning Audio Visualizer${RESET}\n\n"

    detect_distro
    check_dependencies
    resolve_package_dir
    install_plasmoid
    create_default_config

    printf "\n${GREEN}==============================================================${RESET}\n"
    printf "${GREEN}  Installation Complete!${RESET}\n"
    printf "${GREEN}==============================================================${RESET}\n\n"
    printf "  ${CYAN}How to add StormPulse Visualizer to your desktop:${RESET}\n"
    printf "    1. Right-click on your desktop -> ${PURPLE}Add Widgets...${RESET}\n"
    printf "    2. Search for ${PURPLE}StormPulse Visualizer${RESET}\n"
    printf "    3. Drag & drop it onto your desktop (e.g. bottom-right corner)\n"
    printf "    4. Right-click the widget -> ${PURPLE}Configure StormPulse Visualizer${RESET}\n"
    printf "       to customize colors, ECG/Lightning mode, sensitivity & FPS.\n\n"
    printf "  ${DIM}Quick standalone test (Bash / Zsh / Fish):${RESET}\n"
    printf "    ${CYAN}plasmawindowed %s${RESET}\n\n" "${PLASMOID_ID}"

    if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active plasma-plasmashell >/dev/null 2>&1; then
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

main "$@"
