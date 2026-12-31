# ⚡ StormPulse Visualizer (`WidgetStormVisualizer`)

**StormPulse — ECG Heartbeat & Lightning Pulse Audio Visualizer for KDE Plasma 6**

[![License: MIT](https://img.shields.io/badge/License-MIT-a855f7.svg)](LICENSE)
[![KDE Plasma](https://img.shields.io/badge/KDE%20Plasma-6.x-e879f9.svg)](https://kde.org/plasma-desktop/)
[![Display Server](https://img.shields.io/badge/Session-Wayland%20%26%20X11-9333ea.svg)](#)
[![Audio](https://img.shields.io/badge/Audio-PipeWire%20%2F%20PulseAudio-c084fc.svg)](#)

A native, permanently docked **KDE Plasma 6 desktop widget (Plasmoid)** that renders a razor-sharp **ECG heartbeat (P-Q-R-S-T)** and **lightning discharge** audio visualizer directly on your desktop. Crafted to blend seamlessly with **Garuda Linux Dr460nized** dark violet/magenta glassmorphism aesthetics — while remaining lightweight and distro-agnostic across any KDE Plasma 6 desktop.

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
- **Native KDE Plasma 6 Architecture**
  - Works natively on **Wayland & X11**, persists across reboots, never appears in the taskbar or Alt+Tab, and can be freely resized and positioned anywhere on the desktop.
  - **Auto-detecting Audio Engine**: Uses `cava` (raw ASCII pipe) as the primary backend with automatic fallback to `parec` / `pw-cat` for **PipeWire** and **PulseAudio**.
  - **Zero Zombie Processes**: Multi-layer lifecycle protection (explicit `/shutdown` on widget removal, 6-second heartbeat watchdog, and Linux `PR_SET_PDEATHSIG` for child audio processes).
- **Lightweight Performance**
  - Configurable **30 FPS / 60 FPS** cap — runs smoothly on both physical GPUs and virtual machines (e.g., VMware Workstation Pro).

---

## 🚀 Quick Install (1 Command)

Safe for **Bash**, **Zsh**, and **Fish** users:

```bash
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/install.sh | bash
```

### Manual Install

```bash
git clone https://github.com/0xHeisenbug/WidgetStormVisualizer.git
cd WidgetStormVisualizer
chmod +x install.sh
./install.sh
```

### Adding the Widget to Your Desktop

1. Right-click anywhere on your KDE Plasma 6 desktop → **Add Widgets…**
2. Search for **StormPulse Visualizer**.
3. Drag and drop it onto your desktop (for example, the bottom-right corner).
4. Right-click the widget → **Configure StormPulse Visualizer…** to personalize it.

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

```bash
curl -fsSL https://raw.githubusercontent.com/0xHeisenbug/WidgetStormVisualizer/main/uninstall.sh | bash
```

Or if you cloned the repository locally:

```bash
chmod +x uninstall.sh
./uninstall.sh
```

This removes `org.0xheisenbug.widgetstormvisualizer` via `kpackagetool6`, terminates any active audio helper processes, and cleans up `~/.config/widgetstormvisualizer`.

---

## 🛠️ Troubleshooting

- **Widget does not appear in "Add Widgets" right after installing**
  Reload the Plasma shell so KDE refreshes its plugin index:
  ```bash
  systemctl --user restart plasma-plasmashell
  ```
- **No waveform movement / "Audio backend not found" banner**
  Ensure `cava` is installed and PipeWire/PulseAudio is active:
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
