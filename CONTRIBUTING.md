# Contributing to WidgetStormVisualizer (StormPulse)

Thank you for your interest in contributing to **WidgetStormVisualizer**!

## Development Setup

1. Fork and clone the repository:
   ```bash
   git clone https://github.com/0xHeisenbug/WidgetStormVisualizer.git
   cd WidgetStormVisualizer
   ```
2. Install or upgrade the local Plasmoid into your KDE Plasma 6 session:
   ```bash
   ./install.sh
   ```
3. Preview changes quickly without restarting `plasmashell`:
   ```bash
   plasmawindowed org.0xheisenbug.widgetstormvisualizer
   ```

## Validation Checklist Before Opening a PR

- Validate `package/metadata.json` is valid JSON with `"KPackageStructure": "Plasma/Applet"` and `"X-Plasma-API-Minimum-Version": "6.0"`.
- Validate shell scripts with `bash -n install.sh uninstall.sh` (and `shellcheck` if installed).
- Validate the audio bridge with `python3 -m py_compile package/contents/code/audio_bridge.py`.
- Keep `audio_bridge.py` strictly Python 3 standard-library only (no third-party `pip` dependencies).
- Ensure no background `cava` / `python3` processes remain running after closing the widget.

## Submitting Changes

1. Create a descriptive feature branch (`git checkout -b feat/my-improvement`).
2. Commit using concise conventional commit messages (`feat:`, `fix:`, `docs:`, `refactor:`).
3. Open a Pull Request describing what changed, why, and how you tested it on KDE Plasma 6.
