# ⚡ StormPulse Visualizer (`WidgetStormVisualizer`)

**StormPulse — ECG Heartbeat & Lightning Pulse Audio Visualizer + Storm Live Background for KDE Plasma 6**

[![License: MIT](https://img.shields.io/badge/License-MIT-a855f7.svg)](LICENSE)
[![KDE Plasma](https://img.shields.io/badge/KDE%20Plasma-6.x-e879f9.svg)](https://kde.org/plasma-desktop/)
[![Display Server](https://img.shields.io/badge/Session-Wayland%20%26%20X11-9333ea.svg)](#)
[![Audio](https://img.shields.io/badge/Audio-PipeWire%20%2F%20PulseAudio-c084fc.svg)](#)

<p align="center">
  <img src="assets/preview-desktop.png" alt="StormPulse Visualizer on Garuda Linux KDE Plasma 6 with BackgroundStorm.mp4" width="100%" />
</p>

A native, permanently docked **KDE Plasma 6 desktop widget (Plasmoid)** that renders a razor-sharp **ECG heartbeat (P-Q-R-S-T)** and **lightning discharge** audio visualizer directly on your desktop — paired with an optional matching **Storm Live Background** (`background/BackgroundStorm.mp4`). Crafted to blend seamlessly with **Garuda Linux Dr460nized** dark violet/magenta glassmorphism aesthetics while staying lightweight across any KDE Plasma 6 distro.

---

## 🖼️ Previews & Gallery

| Storm Live Background (`BackgroundStorm.mp4`) | StormPulse Visual Modes & Color Presets |
| :---: | :---: |
| ![Storm Live Background Preview](assets/preview-background.png) | ![StormPulse Widget Modes & Presets](assets/preview-widget.png) |
| *Extracted lightning frame from `background/BackgroundStorm.mp4`* | *ECG Heartbeat, Lightning Spike & Smooth Wave + 3 Neon Palettes* |

---

## ✨ Key Features

- **StormPulse ECG Design System**
  - **100% Transparent Canvas** by default (zero boxy widget frame), with an optional subtle *violet glassmorphism* backing toggle.
  - **3-Layer Neon Glow Pipeline** (wide deep-violet bloom aura + vibrant primary glow + electric white core line) with **smooth horizontal edge fade-out** on both ends.
  - **Standby Heartbeat Monitor**: Shows a calm glowing baseline with a gentle periodic cardiac pulse when audio is silent (toggleable).
  - **Beat-Reactive P-Q-R-S-T Spikes & Electric Jitter**: Jumps sharply on bass/vocal peaks with optional lightning jitter on heavy beats.
- **3 Visual Modes**
  - `ECG Heartbeat` *(default)* — authentic scrolling cardiac P-Q-R-S-T pulse monitor.
  - `Lightning Spike` — high-voltage jagged plasma arc with beat-reactive forked arcs.
  - `Smooth Wave` — fluid luminous oscilloscope ribbon.
- **Matching Storm Live Background (`background/BackgroundStorm.mp4`)**
  - Optional animated storm wallpaper installed cleanly into `${XDG_DATA_HOME:-$HOME/.local/share}/wallpapers/WidgetStormVisualizer/BackgroundStorm.mp4` (or any custom `--bg-dir`).
- **Native KDE Plasma 6 Architecture**
  - Works natively on **Wayland & X11**, persists across reboots, never appears in the taskbar or Alt+Tab, and can be freely resized and positioned anywhere on the desktop.
  - **Auto-detecting Audio Engine**: Uses `cava` (raw ASCII pipe) as primary backend with automatic fallback to `parec` / `pw-cat` for **PipeWire** and **PulseAudio**.
  - **Zero Zombie Processes**: Multi-layer lifecycle protection (`POST /shutdown` on widget removal, 6-second idle watchdog, and Linux `PR_SET_PDEATHSIG` for child audio processes).
- **Lightweight Performance**
  - Configurable **30 FPS / 60 FPS** cap — runs smoothly on both physical GPUs and virtual machines (e.g., VMware Workstation Pro).

---

## 🚀 Installation Options

Safe for **Bash**, **Zsh**, and **Fish** users.

### Interactive Menu (Choose Widget / Background / All)

```bash
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash
```

### Direct CLI Flags (Non-Interactive One-Liners)

```bash
# Install everything (Widget + Live Background)
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash -s -- --all

# Install Widget only (KDE Plasma 6 Plasmoid)
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash -s -- --widget-only

# Install Live Background only (BackgroundStorm.mp4)
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash -s -- --background-only

# Custom background folder + skip prompts
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash -s -- --all --bg-dir "$HOME/Videos/Wallpapers" --yes
```

### Manual Install (Git Clone)

```bash
git clone https://github.com/0xHeisenbug/WidgetStormVisualizer.git
cd WidgetStormVisualizer
chmod +x install.sh
./install.sh            # Interactive menu (or pass --all / --widget-only / --background-only)
```

---

## 🖥️ Post-Install Setup

### 1. Add StormPulse Visualizer to Your Desktop

1. Right-click anywhere on your KDE Plasma 6 desktop → **Add Widgets…**
2. Search for **StormPulse Visualizer**.
3. Drag and drop it onto your desktop (for example, the bottom-right corner).
4. Right-click the widget → **Configure StormPulse Visualizer…** to customize colors, mode, sensitivity, and FPS.

### 2. Activate `BackgroundStorm.mp4` as a Live Wallpaper (KDE Plasma 6)

The installer saves the video to:
`~/.local/share/wallpapers/WidgetStormVisualizer/BackgroundStorm.mp4`

1. Right-click your desktop → **Desktop and Wallpaper…**
2. Next to **Wallpaper Type**, click **Get New Plugins…** and install **Smart Video Wallpaper Reborn** (if not already installed).
3. Switch **Wallpaper Type** to **Smart Video Wallpaper Reborn**.
4. Add `~/.local/share/wallpapers/WidgetStormVisualizer/BackgroundStorm.mp4` and click **Apply**.

---

## 🎨 Configuration & Color Presets

Right-click the widget → **Configure StormPulse Visualizer…** to adjust:

| Setting | Options / Range | Default |
| :--- | :--- | :--- |
| **Color Preset** | `Storm Violet`, `Cyber Cyan`, `Crimson Pulse`, `Custom Hex` | `Storm Violet` |
| **Visual Mode** | `ECG Heartbeat`, `Lightning Spike`, `Smooth Wave` | `ECG Heartbeat` |
| **Sensitivity / Gain** | `0.30x` – `3.00x` | `1.35x` |
| **Line Thickness** | `1.0 px` – `5.0 px` | `2.2 px` |
| **Glow Intensity** | `0%` – `200%` | `100%` |
| **Standby Idle Pulse** | On / Off | `On` |
| **Electric Beat Jitter** | On / Off | `On` |
| **Framerate Cap** | `30 FPS` / `60 FPS` | `60 FPS` |
| **Glass Backing** | Subtle violet glassmorphism card (On / Off) | `Off` |

### Built-in Palettes

| Preset | Core Line | Primary Glow | Outer Aura |
| :--- | :--- | :--- | :--- |
| **Storm Violet** *(Dr460nized)* | `#F8F0FF` | `#E879F9` | `#9333EA` |
| **Cyber Cyan** | `#F0FDFF` | `#22D3EE` | `#0284C7` |
| **Crimson Pulse** | `#FFF1F2` | `#FB7185` | `#E11D48` |
| **Custom Hex** | User-defined | User-defined | User-defined |

---

## 🗑️ Uninstall

### Interactive Menu (Choose Widget / Background / All)

```bash
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash
```

### Direct CLI Flags

```bash
# Uninstall everything (Widget + Live Background)
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash -s -- --all

# Uninstall Widget only (keeps BackgroundStorm.mp4)
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash -s -- --widget-only

# Remove BackgroundStorm.mp4 only (keeps Widget)
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash -s -- --background-only
```

Removing the background deletes only `BackgroundStorm.mp4` and removes its folder only if empty (`rmdir`), leaving any other user wallpaper files untouched.

---

## 🛠️ Troubleshooting

- **Widget does not appear in "Add Widgets" right after installing**
  ```bash
  systemctl --user restart plasma-plasmashell
  ```
- **No waveform movement / "Audio Backend Unavailable" banner**
  ```bash
  # Garuda / Arch Linux
  sudo pacman -S cava

  # Check PipeWire / PulseAudio status
  systemctl --user status pipewire pipewire-pulse
  ```
- **Lag in a Virtual Machine (VMware / VirtualBox)**
  Open widget settings and set **Framerate Cap** to `30 FPS` and lower **Glow Intensity** if needed.
- **Test the widget standalone without restarting Plasma**
  ```bash
  plasmawindowed org.0xheisenbug.widgetstormvisualizer
  ```

---

## 🤝 Contributing

Contributions, bug reports, and feature ideas are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before submitting a pull request.

## 📄 License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.
