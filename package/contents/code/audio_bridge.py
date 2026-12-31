#!/usr/bin/env python3
"""
StormPulse Visualizer (WidgetStormVisualizer) — Audio Bridge Backend
Captures real-time system audio via `cava` (primary) with automatic fallback
to `parec` / `pw-cat` for PipeWire & PulseAudio, and exposes low-latency JSON
frames over localhost HTTP for the KDE Plasma 6 QML Plasmoid.

Zero external Python dependencies (Python 3 standard library only).
Includes multi-layer anti-zombie protection (idle watchdog, explicit /shutdown,
signal handlers, and Linux PR_SET_PDEATHSIG for child processes).
"""

from __future__ import annotations

import argparse
import atexit
import ctypes
import http.server
import json
import math
import os
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path
from typing import Callable, List, Optional, Tuple


DEFAULT_PORT = 47210
DEFAULT_BARS = 48
DEFAULT_FPS = 60
DEFAULT_IDLE_TIMEOUT = 6.0
PR_SET_PDEATHSIG = 1


def _set_pdeathsig() -> None:
    """Ensure child audio processes die automatically if this Python bridge exits (Linux)."""
    if sys.platform != "linux":
        return
    try:
        libc = ctypes.CDLL("libc.so.6")
        libc.prctl(PR_SET_PDEATHSIG, signal.SIGTERM)
    except Exception:
        pass


def _is_pipewire_running() -> bool:
    """Detect whether PipeWire socket is active in XDG_RUNTIME_DIR."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}" if hasattr(os, "getuid") else "")
    if runtime_dir and Path(runtime_dir, "pipewire-0").exists():
        return True
    return shutil.which("pw-cli") is not None


class AudioState:
    """Thread-safe container for the latest normalized audio frame."""

    def __init__(self, bars: int) -> None:
        self._lock = threading.Lock()
        self.bars_count = bars
        self.status = "starting"  # starting | ok | error
        self.backend = "none"
        self.error = ""
        self.hint = ""
        self.seq = 0
        self.bars: List[float] = [0.0] * bars
        self.bass = 0.0
        self.mid = 0.0
        self.treble = 0.0
        self.rms = 0.0
        self.peak = 0.0
        self.beat = 0.0
        self.beat_seq = 0
        self.beat_env = 0.0
        self.flux = 0.0
        self._prev_bars: List[float] = [0.0] * bars
        self._flux_avg = 0.0
        self._flux_dev = 0.0
        self._last_beat_time = 0.0

    def update_bars(self, values: List[float], backend: str) -> None:
        if not values:
            return

        # Sanitize NaN/Inf/out-of-range inputs so serialized JSON is always strictly valid
        clean: List[float] = []
        for raw in values[: self.bars_count]:
            try:
                v = float(raw)
                if not math.isfinite(v):
                    v = 0.0
            except (TypeError, ValueError):
                v = 0.0
            clean.append(max(0.0, min(1.0, v)))
        if len(clean) < self.bars_count:
            clean.extend([0.0] * (self.bars_count - len(clean)))

        n = len(clean)
        bass_end = max(1, int(n * 0.20))
        mid_end = max(bass_end + 1, int(n * 0.65))

        bass = sum(clean[:bass_end]) / bass_end
        mid = sum(clean[bass_end:mid_end]) / max(1, mid_end - bass_end)
        treble = sum(clean[mid_end:]) / max(1, n - mid_end)
        peak = max(clean)
        rms = math.sqrt(sum(v * v for v in clean) / n)

        # Positive half-wave rectified spectral flux onset detection
        if len(self._prev_bars) != n:
            self._prev_bars = [0.0] * n
        diffs = [max(0.0, clean[i] - self._prev_bars[i]) for i in range(n)]
        self._prev_bars = clean

        bass_flux = sum(diffs[:bass_end]) / bass_end
        mid_flux = sum(diffs[bass_end:mid_end]) / max(1, mid_end - bass_end)
        combined_flux = bass_flux * 0.72 + mid_flux * 0.28

        # Adaptive EMA baseline + mean absolute deviation (works for quiet intros & loud drops)
        threshold = max(0.022, self._flux_avg + 1.35 * self._flux_dev)
        now = time.monotonic()

        with self._lock:
            is_beat = (
                combined_flux > threshold
                and (bass > 0.08 or peak > 0.12)
                and (now - self._last_beat_time) > 0.11
            )
            if is_beat:
                self.beat_seq += 1
                self.beat_env = min(1.0, max(self.beat_env, 0.55 + combined_flux * 3.2))
                self._last_beat_time = now
            else:
                self.beat_env = max(0.0, self.beat_env * 0.84)

            self.flux = min(1.0, max(0.0, combined_flux * 3.5))
            self.status = "ok"
            self.backend = backend
            self.error = ""
            self.hint = ""
            self.seq += 1
            self.bars = clean
            self.bass = round(bass, 4)
            self.mid = round(mid, 4)
            self.treble = round(treble, 4)
            self.rms = round(rms, 4)
            self.peak = round(peak, 4)
            self.beat = round(self.beat_env, 4)

        # Update adaptive stats AFTER checking current frame so sharp onsets stand out
        self._flux_avg = self._flux_avg * 0.85 + combined_flux * 0.15
        self._flux_dev = self._flux_dev * 0.85 + abs(combined_flux - self._flux_avg) * 0.15

    def set_error(self, message: str, hint: str = "", backend: str = "none") -> None:
        with self._lock:
            self.status = "error"
            self.backend = backend
            self.error = message
            self.hint = hint
            self.seq += 1
            self.bars = [0.0] * self.bars_count
            self.bass = 0.0
            self.mid = 0.0
            self.treble = 0.0
            self.rms = 0.0
            self.peak = 0.0
            self.beat = 0.0
            self.beat_env = 0.0
            self.flux = 0.0
            self._prev_bars = [0.0] * self.bars_count

    def to_json_bytes(self) -> bytes:
        with self._lock:
            payload = {
                "status": self.status,
                "backend": self.backend,
                "error": self.error,
                "hint": self.hint,
                "seq": self.seq,
                "bass": self.bass,
                "mid": self.mid,
                "treble": self.treble,
                "rms": self.rms,
                "peak": self.peak,
                "beat": self.beat,
                "beat_seq": self.beat_seq,
                "beat_env": round(self.beat_env, 4),
                "flux": round(self.flux, 4),
                "bars": [round(v, 3) for v in self.bars],
            }
        return json.dumps(payload, separators=(",", ":"), allow_nan=False).encode("utf-8")


class AudioCaptureWorker(threading.Thread):
    """Manages `cava` (primary) or `parec`/`pw-cat` (fallback) subprocess."""

    def __init__(
        self,
        state: AudioState,
        bars: int,
        fps: int,
        custom_config: Optional[str],
        stop_event: threading.Event,
    ) -> None:
        super().__init__(daemon=True)
        self.state = state
        self.bars = bars
        self.fps = max(15, min(60, fps))
        self.custom_config = custom_config
        self.stop_event = stop_event
        self._proc_lock = threading.Lock()
        self._proc: Optional[subprocess.Popen] = None
        self._temp_files: List[Path] = []

    def stop_child(self) -> None:
        with self._proc_lock:
            proc = self._proc
            self._proc = None
        if proc is not None and proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(timeout=1.0)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
        for tmp in list(self._temp_files):
            try:
                tmp.unlink(missing_ok=True)
            except Exception:
                pass
        self._temp_files.clear()

    def _write_cava_config(self, method: str) -> Path:
        uid = os.getuid() if hasattr(os, "getuid") else 0
        tmp_dir = Path(tempfile.gettempdir()) / f"widgetstormvisualizer-{uid}"
        tmp_dir.mkdir(parents=True, exist_ok=True)
        cfg_path = tmp_dir / f"cava_{os.getpid()}_{method}.conf"
        config_text = (
            "[general]\n"
            f"framerate = {self.fps}\n"
            f"bars = {self.bars}\n"
            "autosens = 1\n"
            "sensitivity = 100\n"
            "lower_cutoff_freq = 40\n"
            "higher_cutoff_freq = 14000\n"
            "sleep_timer = 0\n"
            "\n"
            "[input]\n"
            f"method = {method}\n"
            "source = auto\n"
            "\n"
            "[output]\n"
            "method = raw\n"
            "raw_target = /dev/stdout\n"
            "data_format = ascii\n"
            "ascii_max_range = 1000\n"
            "bar_delimiter = 59\n"
            "frame_delimiter = 10\n"
            "\n"
            "[smoothing]\n"
            "monstercat = 0\n"
            "waves = 0\n"
            "noise_reduction = 28\n"
        )
        cfg_path.write_text(config_text, encoding="utf-8")
        self._temp_files.append(cfg_path)
        return cfg_path

    def _run_cava(self, cava_bin: str, method: str, config_override: Optional[Path] = None) -> bool:
        """Run cava with the given audio method. Returns True if it produced valid frames."""
        cfg_path = config_override if config_override else self._write_cava_config(method)
        produced_frames = False
        try:
            proc = subprocess.Popen(
                [cava_bin, "-p", str(cfg_path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                stdin=subprocess.DEVNULL,
                bufsize=0,
                preexec_fn=_set_pdeathsig if sys.platform == "linux" else None,
            )
        except OSError:
            return False

        with self._proc_lock:
            self._proc = proc

        assert proc.stdout is not None
        try:
            while not self.stop_event.is_set():
                line = proc.stdout.readline()
                if not line:
                    break
                text = line.decode("ascii", errors="ignore").strip()
                if not text:
                    continue
                parts = [p for p in text.split(";") if p]
                if not parts:
                    continue
                values: List[float] = []
                for p in parts[: self.bars]:
                    try:
                        values.append(max(0.0, min(1.0, int(p) / 1000.0)))
                    except ValueError:
                        values.append(0.0)
                if len(values) < self.bars:
                    values.extend([0.0] * (self.bars - len(values)))
                produced_frames = True
                self.state.update_bars(values, f"cava:{method}")
        finally:
            self.stop_child()

        return produced_frames

    def _run_pcm_fallback(self, cmd: List[str], backend_name: str) -> bool:
        """Fallback PCM reader for `parec` or `pw-cat` when `cava` is unavailable."""
        sample_rate = 16000
        samples_per_frame = max(256, int(sample_rate / self.fps))
        bytes_per_frame = samples_per_frame * 2  # s16le mono
        produced_frames = False

        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                stdin=subprocess.DEVNULL,
                bufsize=bytes_per_frame,
                preexec_fn=_set_pdeathsig if sys.platform == "linux" else None,
            )
        except OSError:
            return False

        with self._proc_lock:
            self._proc = proc

        assert proc.stdout is not None
        prev_bars = [0.0] * self.bars
        try:
            while not self.stop_event.is_set():
                chunk = proc.stdout.read(bytes_per_frame)
                if not chunk or len(chunk) < 64:
                    break
                count = len(chunk) // 2
                samples = struct.unpack(f"<{count}h", chunk[: count * 2])

                # Map PCM windows into pseudo-spectrum / waveform energy bars
                step = max(1, count // self.bars)
                bars: List[float] = []
                for i in range(self.bars):
                    seg = samples[i * step : (i + 1) * step]
                    if not seg:
                        val = 0.0
                    else:
                        rms = math.sqrt(sum(s * s for s in seg) / len(seg)) / 32768.0
                        val = min(1.0, rms * 3.8)
                    # Gentle temporal smoothing
                    smoothed = prev_bars[i] * 0.45 + val * 0.55
                    bars.append(smoothed)
                prev_bars = bars
                produced_frames = True
                self.state.update_bars(bars, backend_name)
        finally:
            self.stop_child()

        return produced_frames

    def run(self) -> None:
        while not self.stop_event.is_set():
            cava_bin = shutil.which("cava")
            if cava_bin:
                # 1. If user explicitly provided a custom config, try it first
                if self.custom_config and Path(self.custom_config).is_file():
                    if self._run_cava(cava_bin, "custom", Path(self.custom_config)):
                        if self.stop_event.is_set():
                            return

                # 2. Auto-order PipeWire vs PulseAudio
                methods: Tuple[str, ...] = ("pipewire", "pulse") if _is_pipewire_running() else ("pulse", "pipewire")
                for method in methods:
                    if self.stop_event.is_set():
                        return
                    if self._run_cava(cava_bin, method):
                        if self.stop_event.is_set():
                            return

            # 3. Fallback to parec (works on PipeWire via pipewire-pulse and on PulseAudio)
            parec_bin = shutil.which("parec")
            if parec_bin and not self.stop_event.is_set():
                cmd = [
                    parec_bin,
                    "--format=s16le",
                    "--rate=16000",
                    "--channels=1",
                    "--device=@DEFAULT_MONITOR@",
                ]
                if self._run_pcm_fallback(cmd, "parec"):
                    if self.stop_event.is_set():
                        return

            # 4. Fallback to pw-cat (native PipeWire without pulse bridge)
            pw_cat_bin = shutil.which("pw-cat")
            if pw_cat_bin and not self.stop_event.is_set():
                cmd = [
                    pw_cat_bin,
                    "--record",
                    "--format",
                    "s16",
                    "--rate",
                    "16000",
                    "--channels",
                    "1",
                    "--target",
                    "@DEFAULT_AUDIO_SINK@",
                    "-",
                ]
                if self._run_pcm_fallback(cmd, "pw-cat"):
                    if self.stop_event.is_set():
                        return

            # 5. Report helpful error to the widget UI and retry gently every 3s
            if not cava_bin and not parec_bin and not pw_cat_bin:
                self.state.set_error(
                    "No audio capture backend found (cava / parec / pw-cat).",
                    hint="sudo pacman -S cava",
                )
            else:
                self.state.set_error(
                    "Unable to attach to PipeWire/PulseAudio output.",
                    hint="systemctl --user status pipewire pipewire-pulse",
                )
            self.stop_event.wait(3.0)


class ReusableThreadingHTTPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True


def create_handler(
    state: AudioState,
    touch_client: Callable[[], None],
    request_shutdown: Callable[[], None],
):
    class BridgeHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format: str, *args) -> None:
            # Silence access logs to avoid flooding plasmashell / journalctl
            return

        def _send_json(self, body: bytes, status: int = 200) -> None:
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            try:
                self.wfile.write(body)
            except BrokenPipeError:
                pass

        def do_GET(self) -> None:
            path = self.path.split("?", 1)[0]
            if path in ("/frame", "/data"):
                touch_client()
                self._send_json(state.to_json_bytes())
            elif path == "/health":
                touch_client()
                body = json.dumps(
                    {
                        "status": state.status,
                        "backend": state.backend,
                        "pid": os.getpid(),
                    },
                    allow_nan=False,
                ).encode("utf-8")
                self._send_json(body)
            elif path == "/shutdown":
                self._send_json(b'{"status":"shutting_down"}')
                threading.Thread(target=request_shutdown, daemon=True).start()
            else:
                self._send_json(b'{"error":"not_found"}', status=404)

        def do_POST(self) -> None:
            path = self.path.split("?", 1)[0]
            if path == "/shutdown":
                self._send_json(b'{"status":"shutting_down"}')
                threading.Thread(target=request_shutdown, daemon=True).start()
            else:
                self._send_json(b'{"error":"not_found"}', status=404)

    return BridgeHandler


def _is_port_in_use(port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.settimeout(0.2)
        return s.connect_ex(("127.0.0.1", port)) == 0


def main() -> int:
    parser = argparse.ArgumentParser(description="StormPulse Visualizer Audio Bridge")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="Localhost HTTP port")
    parser.add_argument("--bars", type=int, default=DEFAULT_BARS, help="Number of spectrum bars")
    parser.add_argument("--fps", type=int, default=DEFAULT_FPS, help="Capture framerate (15-60)")
    parser.add_argument(
        "--idle-timeout",
        type=float,
        default=DEFAULT_IDLE_TIMEOUT,
        help="Auto-exit seconds when no widget polls /frame",
    )
    parser.add_argument("--config", type=str, default="", help="Optional custom cava config path")
    args = parser.parse_args()

    # Clamp CLI arguments to safe bounds
    args.port = max(1024, min(65535, args.port))
    args.bars = max(8, min(256, args.bars))
    args.fps = max(15, min(60, args.fps))
    args.idle_timeout = max(1.0, args.idle_timeout)

    # Avoid spawning duplicate bridges on the same port
    if _is_port_in_use(args.port):
        return 0

    stop_event = threading.Event()
    last_client_seen = [time.monotonic()]
    client_lock = threading.Lock()

    def touch_client() -> None:
        with client_lock:
            last_client_seen[0] = time.monotonic()

    state = AudioState(bars=args.bars)
    worker = AudioCaptureWorker(
        state=state,
        bars=args.bars,
        fps=args.fps,
        custom_config=args.config or None,
        stop_event=stop_event,
    )

    server_holder: List[Optional[ReusableThreadingHTTPServer]] = [None]

    def request_shutdown(*_args) -> None:
        if stop_event.is_set():
            return
        stop_event.set()
        worker.stop_child()
        srv = server_holder[0]
        if srv is not None:
            threading.Thread(target=srv.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, request_shutdown)
    signal.signal(signal.SIGINT, request_shutdown)
    if hasattr(signal, "SIGHUP"):
        signal.signal(signal.SIGHUP, request_shutdown)
    atexit.register(worker.stop_child)

    handler_cls = create_handler(state, touch_client, request_shutdown)
    try:
        server = ReusableThreadingHTTPServer(("127.0.0.1", args.port), handler_cls)
    except OSError:
        # Port raced with another instance
        return 0
    server_holder[0] = server

    # Watchdog thread prevents zombie background processes if Plasma exits or widget is deleted
    def watchdog() -> None:
        while not stop_event.is_set():
            time.sleep(1.0)
            with client_lock:
                elapsed = time.monotonic() - last_client_seen[0]
            if elapsed > args.idle_timeout:
                request_shutdown()
                return

    worker.start()
    threading.Thread(target=watchdog, daemon=True).start()

    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        stop_event.set()
        worker.stop_child()
        server.server_close()

    return 0


if __name__ == "__main__":
    sys.exit(main())
