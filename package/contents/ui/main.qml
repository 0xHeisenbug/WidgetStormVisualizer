import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // Full transparency: remove default Plasma widget frame & solid background
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.status: PlasmaCore.Types.ActiveStatus

    preferredRepresentation: fullRepresentation
    switchWidth: 0
    switchHeight: 0

    // Configuration bindings
    readonly property string colorPreset: Plasmoid.configuration.colorPreset || "stormViolet"
    readonly property string customCoreColor: Plasmoid.configuration.customCoreColor || "#F8F0FF"
    readonly property string customPrimaryColor: Plasmoid.configuration.customPrimaryColor || "#E879F9"
    readonly property string customAuraColor: Plasmoid.configuration.customAuraColor || "#9333EA"
    readonly property string visualMode: Plasmoid.configuration.visualMode || "ecg"
    readonly property real sensitivity: Plasmoid.configuration.sensitivity !== undefined ? Plasmoid.configuration.sensitivity : 1.35
    readonly property real lineThickness: Plasmoid.configuration.lineThickness !== undefined ? Plasmoid.configuration.lineThickness : 2.2
    readonly property real glowIntensity: Plasmoid.configuration.glowIntensity !== undefined ? Plasmoid.configuration.glowIntensity : 1.0
    readonly property bool idlePulse: Plasmoid.configuration.idlePulse !== undefined ? Plasmoid.configuration.idlePulse : true
    readonly property bool electricJitter: Plasmoid.configuration.electricJitter !== undefined ? Plasmoid.configuration.electricJitter : true
    readonly property int fpsCap: Plasmoid.configuration.fpsCap === 30 ? 30 : 60
    readonly property bool showGlassBackground: Plasmoid.configuration.showGlassBackground === true

    // Active color palette resolved from preset
    readonly property var activePalette: {
        if (colorPreset === "cyberCyan") {
            return {
                core: "#F0FDFF",
                primary: "#22D3EE",
                aura: "#0284C7",
                baseline: "#38BDF8"
            }
        }
        if (colorPreset === "crimsonPulse") {
            return {
                core: "#FFF1F2",
                primary: "#FB7185",
                aura: "#E11D48",
                baseline: "#F43F5E"
            }
        }
        if (colorPreset === "custom") {
            return {
                core: isValidHex(customCoreColor) ? customCoreColor : "#F8F0FF",
                primary: isValidHex(customPrimaryColor) ? customPrimaryColor : "#E879F9",
                aura: isValidHex(customAuraColor) ? customAuraColor : "#9333EA",
                baseline: isValidHex(customPrimaryColor) ? customPrimaryColor : "#A855F7"
            }
        }
        // Default: Storm Violet (Dr460nized)
        return {
            core: "#F8F0FF",
            primary: "#E879F9",
            aura: "#9333EA",
            baseline: "#A855F7"
        }
    }

    // Bridge process & connection state
    readonly property int bridgePort: 47210 + (Math.abs(Plasmoid.id || 0) % 400)
    readonly property string bridgeUrl: "http://127.0.0.1:" + bridgePort
    readonly property string bridgeScriptPath: {
        var raw = Qt.resolvedUrl("../code/audio_bridge.py").toString()
        if (raw.indexOf("file://") === 0) {
            return decodeURIComponent(raw.slice(7))
        }
        return raw
    }

    property string activeBridgeCmd: ""
    property string backendStatus: "starting" // starting | ok | error
    property string backendName: ""
    property string backendError: ""
    property int failedPolls: 0
    property bool pollInFlight: false

    // Latest live audio metrics from audio_bridge.py
    property var liveBars: []
    property real liveBass: 0.0
    property real liveMid: 0.0
    property real liveTreble: 0.0
    property real liveRms: 0.0
    property real livePeak: 0.0
    property real liveBeat: 0.0

    function isValidHex(hex) {
        return typeof hex === "string" && /^#[0-9A-Fa-f]{6}$/.test(hex)
    }

    function hexToRgba(hex, alpha) {
        var clean = isValidHex(hex) ? hex : "#E879F9"
        var r = parseInt(clean.slice(1, 3), 16)
        var g = parseInt(clean.slice(3, 5), 16)
        var b = parseInt(clean.slice(5, 7), 16)
        var a = Math.max(0.0, Math.min(1.0, alpha))
        return "rgba(" + r + "," + g + "," + b + "," + a.toFixed(3) + ")"
    }

    function shellQuote(path) {
        return "'" + path.replace(/'/g, "'\\''") + "'"
    }

    function startAudioBridge() {
        var cmd = "python3 " + shellQuote(bridgeScriptPath)
            + " --port " + bridgePort
            + " --bars 48 --fps 60 --idle-timeout 6"
        if (activeBridgeCmd.length > 0) {
            bridgeLauncher.disconnectSource(activeBridgeCmd)
        }
        activeBridgeCmd = cmd
        failedPolls = 0
        backendStatus = "starting"
        backendError = ""
        bridgeLauncher.connectSource(cmd)
    }

    function stopAudioBridge() {
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("POST", bridgeUrl + "/shutdown", true)
            xhr.send()
        } catch (e) {
            // Ignore shutdown network errors on teardown
        }
        if (activeBridgeCmd.length > 0) {
            bridgeLauncher.disconnectSource(activeBridgeCmd)
            activeBridgeCmd = ""
        }
    }

    function pollAudioFrame() {
        if (pollInFlight) {
            return
        }
        pollInFlight = true
        var xhr = new XMLHttpRequest()
        xhr.open("GET", bridgeUrl + "/frame", true)
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return
            }
            pollInFlight = false
            if (xhr.status === 200) {
                failedPolls = 0
                try {
                    var data = JSON.parse(xhr.responseText)
                    backendStatus = data.status || "ok"
                    backendName = data.backend || ""
                    backendError = data.error || ""
                    liveBass = data.bass || 0.0
                    liveMid = data.mid || 0.0
                    liveTreble = data.treble || 0.0
                    liveRms = data.rms || 0.0
                    livePeak = data.peak || 0.0
                    liveBeat = data.beat || 0.0
                    if (Array.isArray(data.bars)) {
                        liveBars = data.bars
                    }
                } catch (parseErr) {
                    // Ignore malformed transient frame
                }
            } else {
                failedPolls += 1
                // After ~4 seconds of failed polls, surface status and try relaunching once
                if (failedPolls === 60) {
                    startAudioBridge()
                } else if (failedPolls > 140) {
                    backendStatus = "error"
                    backendError = "Audio bridge unavailable. Ensure python3 and cava are installed."
                }
            }
        }
        try {
            xhr.send()
        } catch (sendErr) {
            pollInFlight = false
        }
    }

    // Launches and supervises audio_bridge.py via Plasma 6 executable engine
    Plasma5Support.DataSource {
        id: bridgeLauncher
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            // If process exited unexpectedly, surface stderr when present
            var stderr = data["stderr"] ? String(data["stderr"]).trim() : ""
            if (stderr.length > 0 && backendStatus !== "ok") {
                backendStatus = "error"
                backendError = stderr.split("\n")[0]
            }
            disconnectSource(sourceName)
        }
    }

    Component.onCompleted: {
        startAudioBridge()
    }

    Component.onDestruction: {
        stopAudioBridge()
    }

    fullRepresentation: Item {
        id: container

        Layout.minimumWidth: 180
        Layout.minimumHeight: 72
        Layout.preferredWidth: 440
        Layout.preferredHeight: 136

        // Optional subtle violet glassmorphism backing (off by default for 0% solid bg)
        Rectangle {
            id: glassBacking
            anchors.fill: parent
            visible: root.showGlassBackground
            radius: 16
            border.width: 1
            border.color: root.hexToRgba(root.activePalette.primary, 0.22)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Qt.rgba(0.08, 0.03, 0.16, 0.36) }
                GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.01, 0.10, 0.22) }
            }
        }

        // Main StormPulse ECG / Lightning Canvas
        Canvas {
            id: stormCanvas
            anchors.fill: parent
            anchors.margins: root.showGlassBackground ? 8 : 2
            renderStrategy: Canvas.Cooperative
            antialiasing: true

            // Wave state for smooth 30/60 FPS animation
            property int sampleCount: 144
            property var ecgBuffer: []
            property real scrollAccum: 0.0
            property real pulsePhase: -1.0
            property real pulseAmplitude: 0.0
            property real pulseSpeed: 0.042
            property real idleTimerSec: 0.0
            property real lastBeatSec: 0.0
            property real elapsedSec: 0.0
            property real lastFrameMs: 0.0
            property real smoothedEnergy: 0.0

            Component.onCompleted: {
                var arr = []
                for (var i = 0; i < sampleCount; i++) {
                    arr.push(0.0)
                }
                ecgBuffer = arr
                lastFrameMs = Date.now()
            }

            // Realistic cardiac P-Q-R-S-T waveform template for phase in [0, 1]
            function samplePQRST(p) {
                if (p < 0.0 || p > 1.0) {
                    return 0.0
                }
                if (p < 0.15) {
                    // P wave: soft atrial bump
                    return 0.14 * Math.sin((p / 0.15) * Math.PI)
                }
                if (p < 0.23) {
                    // PR flat segment
                    return 0.0
                }
                if (p < 0.29) {
                    // Q dip: crisp negative drop
                    var q = (p - 0.23) / 0.06
                    return -0.22 * Math.sin(q * Math.PI)
                }
                if (p < 0.39) {
                    // R spike: razor-sharp lightning peak
                    var r = (p - 0.29) / 0.10
                    return r < 0.5 ? (r * 2.0) : (2.0 - r * 2.0)
                }
                if (p < 0.48) {
                    // S dip: sharp negative rebound
                    var s = (p - 0.39) / 0.09
                    return -0.42 * (s < 0.45 ? (s / 0.45) : (1.0 - (s - 0.45) / 0.55))
                }
                if (p < 0.58) {
                    // ST segment
                    return 0.02
                }
                if (p < 0.82) {
                    // T wave: smooth recovery dome
                    var t = (p - 0.58) / 0.24
                    return 0.21 * Math.sin(t * Math.PI)
                }
                return 0.0
            }

            function stepSimulation(dt) {
                elapsedSec += dt
                var energy = Math.min(1.8, (root.liveBass * 0.58 + root.liveMid * 0.28 + root.livePeak * 0.24) * root.sensitivity)
                smoothedEnergy = smoothedEnergy * 0.72 + energy * 0.28

                var isAudioActive = smoothedEnergy > 0.025 || root.livePeak > 0.03

                if (root.visualMode === "ecg") {
                    if (isAudioActive) {
                        idleTimerSec = 0.0
                        // Trigger sharp ECG beat on detected transient or strong rhythmic energy
                        var cooldown = root.liveBeat > 0.15 ? 0.18 : 0.34
                        if (pulsePhase < 0.0 && (elapsedSec - lastBeatSec) > cooldown) {
                            if (root.liveBeat > 0.08 || smoothedEnergy > 0.09) {
                                pulsePhase = 0.0
                                pulseAmplitude = Math.min(0.95, Math.max(0.28, smoothedEnergy * 1.15 + root.liveBeat * 0.45))
                                pulseSpeed = 0.040 + Math.min(0.028, smoothedEnergy * 0.025)
                                lastBeatSec = elapsedSec
                            }
                        }
                    } else if (root.idlePulse) {
                        idleTimerSec += dt
                        if (pulsePhase < 0.0 && idleTimerSec >= 1.65) {
                            idleTimerSec = 0.0
                            pulsePhase = 0.0
                            pulseAmplitude = 0.22
                            pulseSpeed = 0.032
                        }
                    } else {
                        idleTimerSec = 0.0
                    }

                    // Advance ring buffer at a consistent 60 steps/sec regardless of 30/60 FPS cap
                    scrollAccum += dt * 62.0
                    var steps = Math.min(6, Math.floor(scrollAccum))
                    scrollAccum -= steps

                    var buf = ecgBuffer
                    if (!buf || buf.length !== sampleCount) {
                        buf = []
                        for (var k = 0; k < sampleCount; k++) buf.push(0.0)
                    }

                    for (var s = 0; s < steps; s++) {
                        var sampleVal = 0.0
                        if (pulsePhase >= 0.0) {
                            sampleVal = samplePQRST(pulsePhase) * pulseAmplitude
                            // Optional electric jitter on intense R-spike peaks
                            if (root.electricJitter && isAudioActive && pulsePhase > 0.27 && pulsePhase < 0.49 && pulseAmplitude > 0.42) {
                                sampleVal += (Math.random() - 0.5) * 0.18 * pulseAmplitude
                            }
                            pulsePhase += pulseSpeed
                            if (pulsePhase > 1.0) {
                                pulsePhase = -1.0
                            }
                        } else if (isAudioActive) {
                            // Subtle live vocal/treble micro-activity between beats
                            var ripple = Math.sin(elapsedSec * 28.0 + s * 0.7) * root.liveMid * 0.11 * root.sensitivity
                            var highSpark = (Math.random() - 0.5) * root.liveTreble * 0.14 * root.sensitivity
                            sampleVal = ripple + (root.electricJitter ? highSpark : 0.0)
                        } else if (root.idlePulse) {
                            // Ultra-subtle living baseline micro-breath
                            sampleVal = Math.sin(elapsedSec * 2.2) * 0.008
                        }

                        buf.shift()
                        buf.push(Math.max(-0.96, Math.min(0.96, sampleVal)))
                    }
                    ecgBuffer = buf
                }
            }

            function createFadeGradient(ctx, w, hexColor, alpha) {
                var grad = ctx.createLinearGradient(0, 0, w, 0)
                grad.addColorStop(0.0, root.hexToRgba(hexColor, 0.0))
                grad.addColorStop(0.13, root.hexToRgba(hexColor, alpha))
                grad.addColorStop(0.87, root.hexToRgba(hexColor, alpha))
                grad.addColorStop(1.0, root.hexToRgba(hexColor, 0.0))
                return grad
            }

            function buildPoints(w, h) {
                var midY = h * 0.54
                var maxAmp = h * 0.43
                var pts = []
                var i = 0

                if (root.visualMode === "ecg") {
                    var n = ecgBuffer.length
                    for (i = 0; i < n; i++) {
                        var x = (i / (n - 1)) * w
                        var y = midY - ecgBuffer[i] * maxAmp
                        pts.push({ x: x, y: y })
                    }
                    return pts
                }

                var bars = root.liveBars
                var barCount = bars && bars.length > 0 ? bars.length : 48
                var isSilent = root.livePeak < 0.02

                if (root.visualMode === "lightning") {
                    var segs = Math.max(36, barCount)
                    for (i = 0; i < segs; i++) {
                        var lx = (i / (segs - 1)) * w
                        var idx = Math.min(barCount - 1, Math.floor((i / segs) * barCount))
                        var v = (bars && bars.length > 0 ? bars[idx] : 0.0) * root.sensitivity
                        var edgeEnv = Math.sin((i / (segs - 1)) * Math.PI)
                        var sign = (i % 2 === 0) ? 1 : -1
                        var ly = midY
                        if (isSilent && root.idlePulse) {
                            ly = midY - Math.sin(elapsedSec * 3.5 + i * 0.35) * (maxAmp * 0.05) * edgeEnv
                        } else {
                            var jitter = root.electricJitter ? ((Math.random() - 0.5) * 0.24 * v) : 0.0
                            ly = midY - Math.max(-0.95, Math.min(0.95, (v * sign * 0.85 + jitter) * edgeEnv)) * maxAmp
                        }
                        pts.push({ x: lx, y: ly })
                    }
                    return pts
                }

                // Smooth Wave mode
                var count = Math.max(32, barCount)
                for (i = 0; i < count; i++) {
                    var sx = (i / (count - 1)) * w
                    var bIdx = Math.min(barCount - 1, Math.floor((i / count) * barCount))
                    var sv = (bars && bars.length > 0 ? bars[bIdx] : 0.0) * root.sensitivity
                    var env = Math.sin((i / (count - 1)) * Math.PI)
                    var wavePhase = Math.sin(elapsedSec * 6.0 + i * 0.42)
                    var sy = midY
                    if (isSilent && root.idlePulse) {
                        sy = midY - Math.sin(elapsedSec * 2.4 + i * 0.25) * (maxAmp * 0.07) * env
                    } else {
                        sy = midY - Math.max(-0.95, Math.min(0.95, sv * wavePhase * 0.92 * env)) * maxAmp
                    }
                    pts.push({ x: sx, y: sy })
                }
                return pts
            }

            function tracePath(ctx, pts, smooth) {
                if (!pts || pts.length < 2) {
                    return
                }
                ctx.beginPath()
                ctx.moveTo(pts[0].x, pts[0].y)
                if (smooth) {
                    for (var i = 1; i < pts.length - 1; i++) {
                        var xc = (pts[i].x + pts[i + 1].x) * 0.5
                        var yc = (pts[i].y + pts[i + 1].y) * 0.5
                        ctx.quadraticCurveTo(pts[i].x, pts[i].y, xc, yc)
                    }
                    ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y)
                } else {
                    for (var j = 1; j < pts.length; j++) {
                        ctx.lineTo(pts[j].x, pts[j].y)
                    }
                }
            }

            onPaint: {
                var ctx = getContext("2d")
                var w = width
                var h = height
                if (w <= 4 || h <= 4) {
                    return
                }

                ctx.clearRect(0, 0, w, h)

                var pal = root.activePalette
                var midY = h * 0.54
                var glow = root.glowIntensity
                var thickness = root.lineThickness

                // Layer 0: Ambient luminous baseline (with horizontal fade-out)
                ctx.save()
                ctx.beginPath()
                ctx.moveTo(0, midY)
                ctx.lineTo(w, midY)
                ctx.lineWidth = 1.0
                ctx.strokeStyle = createFadeGradient(ctx, w, pal.baseline, 0.25)
                ctx.stroke()
                ctx.restore()

                var pts = buildPoints(w, h)
                var useSmooth = (root.visualMode === "smooth")

                ctx.lineCap = "round"
                ctx.lineJoin = root.visualMode === "lightning" ? "miter" : "round"
                ctx.miterLimit = 4

                // Layer 1: Wide Outer Aura / Bloom (Deep Violet fade-out)
                if (glow > 0.05) {
                    tracePath(ctx, pts, useSmooth)
                    ctx.lineWidth = thickness * 6.5
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.aura, Math.min(0.45, 0.19 * glow))
                    ctx.stroke()

                    // Layer 2: Primary Neon Glow (Storm Magenta)
                    tracePath(ctx, pts, useSmooth)
                    ctx.lineWidth = thickness * 2.8
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.primary, Math.min(0.85, 0.52 * glow))
                    ctx.stroke()
                }

                // Optional secondary lightning branch arc on heavy beats in Lightning mode
                if (root.visualMode === "lightning" && root.liveBeat > 0.25 && glow > 0.1) {
                    ctx.beginPath()
                    var startIdx = Math.floor(pts.length * 0.25)
                    var endIdx = Math.floor(pts.length * 0.75)
                    ctx.moveTo(pts[startIdx].x, pts[startIdx].y)
                    for (var b = startIdx + 2; b < endIdx; b += 3) {
                        var offset = (Math.random() - 0.5) * h * 0.24 * root.liveBeat
                        ctx.lineTo(pts[b].x, pts[b].y + offset)
                    }
                    ctx.lineWidth = Math.max(1.0, thickness * 0.75)
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.primary, Math.min(0.7, 0.45 * glow))
                    ctx.stroke()
                }

                // Layer 3: Crisp Electric White Core Line
                tracePath(ctx, pts, useSmooth)
                ctx.lineWidth = thickness
                ctx.strokeStyle = createFadeGradient(ctx, w, pal.core, 0.98)
                ctx.stroke()
            }
        }

        // Animation + Audio Polling Driver (respects configurable 30/60 FPS cap)
        Timer {
            id: renderTimer
            interval: Math.round(1000 / root.fpsCap)
            running: true
            repeat: true
            onTriggered: {
                var now = Date.now()
                var dt = Math.min(0.08, Math.max(0.008, (now - stormCanvas.lastFrameMs) / 1000.0))
                stormCanvas.lastFrameMs = now
                root.pollAudioFrame()
                stormCanvas.stepSimulation(dt)
                stormCanvas.requestPaint()
            }
        }

        // Compact informative glass overlay if audio backend is missing or unreachable
        Rectangle {
            id: errorBanner
            visible: root.backendStatus === "error" && root.backendError.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            width: Math.min(parent.width - 16, errorRow.implicitWidth + 20)
            height: errorRow.implicitHeight + 12
            radius: 10
            color: Qt.rgba(0.11, 0.03, 0.20, 0.84)
            border.width: 1
            border.color: root.hexToRgba(root.activePalette.primary, 0.55)

            RowLayout {
                id: errorRow
                anchors.centerIn: parent
                spacing: 8

                QQC2.Label {
                    text: root.backendError
                    color: "#F8F0FF"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    Layout.maximumWidth: container.width - 96
                }

                QQC2.Button {
                    text: "Retry"
                    flat: true
                    font.pixelSize: 11
                    onClicked: root.startAudioBridge()
                }
            }
        }
    }
}
