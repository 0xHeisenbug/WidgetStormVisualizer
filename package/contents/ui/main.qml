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

    // Configuration bindings (1:1 match with package/contents/config/main.xml)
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

    // Active color palette resolved from preset (with safe hex fallbacks)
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
        // Default: Storm Violet (Garuda Dr460nized)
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
    property string backendHint: ""
    property bool showConnectingBadge: false
    property bool pollInFlight: false
    property real pollStartedMs: 0
    property real bridgeStartMs: 0
    property bool autoRetriedOnce: false
    property bool isDestroyed: false
    property var activeXhr: null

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

    function abortPendingPoll() {
        if (activeXhr) {
            try {
                activeXhr.onreadystatechange = null
                activeXhr.abort()
            } catch (e) {
                // Ignore abort errors
            }
            activeXhr = null
        }
        pollInFlight = false
        pollStartedMs = 0
    }

    function startAudioBridge() {
        if (isDestroyed) {
            return
        }
        abortPendingPoll()

        var cmd = "python3 " + shellQuote(bridgeScriptPath)
            + " --port " + bridgePort
            + " --bars 48 --fps 60 --idle-timeout 6"

        if (activeBridgeCmd.length > 0) {
            bridgeLauncher.disconnectSource(activeBridgeCmd)
        }
        activeBridgeCmd = cmd
        bridgeStartMs = Date.now()
        autoRetriedOnce = false
        backendStatus = "starting"
        backendError = ""
        backendHint = ""
        showConnectingBadge = false
        bridgeLauncher.connectSource(cmd)
    }

    function retryAudioBridge() {
        // Ensure any stalled bridge on this port is cleanly cycled before relaunch
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("POST", bridgeUrl + "/shutdown", true)
            xhr.send()
        } catch (e) {
            // Ignore if bridge is not running
        }
        retryDelayTimer.restart()
    }

    function stopAudioBridge() {
        isDestroyed = true
        abortPendingPoll()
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
        if (isDestroyed) {
            return
        }
        var now = Date.now()

        // Guard against stuck localhost XHR across suspend/resume
        if (pollInFlight) {
            if (pollStartedMs > 0 && (now - pollStartedMs) > 1500) {
                abortPendingPoll()
            } else {
                return
            }
        }

        pollInFlight = true
        pollStartedMs = now

        var xhr = new XMLHttpRequest()
        activeXhr = xhr
        xhr.open("GET", bridgeUrl + "/frame", true)
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return
            }
            if (activeXhr === xhr) {
                activeXhr = null
            }
            pollInFlight = false
            pollStartedMs = 0

            if (root.isDestroyed) {
                return
            }

            if (xhr.status === 200) {
                showConnectingBadge = false
                autoRetriedOnce = false
                try {
                    var data = JSON.parse(xhr.responseText)
                    backendStatus = data.status || "ok"
                    backendName = data.backend || ""
                    backendError = data.error || ""
                    backendHint = data.hint || ""
                    liveBass = Number.isFinite(data.bass) ? data.bass : 0.0
                    liveMid = Number.isFinite(data.mid) ? data.mid : 0.0
                    liveTreble = Number.isFinite(data.treble) ? data.treble : 0.0
                    liveRms = Number.isFinite(data.rms) ? data.rms : 0.0
                    livePeak = Number.isFinite(data.peak) ? data.peak : 0.0
                    liveBeat = Number.isFinite(data.beat) ? data.beat : 0.0
                    if (Array.isArray(data.bars)) {
                        liveBars = data.bars
                    }
                } catch (parseErr) {
                    // Ignore malformed transient frame
                }
            } else {
                var elapsed = Date.now() - bridgeStartMs
                if (elapsed > 1200 && backendStatus === "starting") {
                    showConnectingBadge = true
                }
                if (elapsed > 2600 && !autoRetriedOnce && backendStatus === "starting") {
                    autoRetriedOnce = true
                    bridgeLauncher.connectSource(activeBridgeCmd)
                } else if (elapsed > 5200 && backendStatus !== "error") {
                    showConnectingBadge = false
                    backendStatus = "error"
                    backendError = "Could not connect to the local audio bridge."
                    backendHint = "Ensure python3 and cava are installed (sudo pacman -S cava)"
                }
            }
        }
        try {
            xhr.send()
        } catch (sendErr) {
            if (activeXhr === xhr) {
                activeXhr = null
            }
            pollInFlight = false
            pollStartedMs = 0
        }
    }

    Timer {
        id: retryDelayTimer
        interval: 220
        repeat: false
        onTriggered: root.startAudioBridge()
    }

    // Launches and supervises audio_bridge.py via Plasma 6 executable engine
    Plasma5Support.DataSource {
        id: bridgeLauncher
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            var stderr = data["stderr"] ? String(data["stderr"]).trim() : ""
            if (stderr.length > 0 && backendStatus !== "ok") {
                showConnectingBadge = false
                backendStatus = "error"
                backendError = stderr.split("\n")[0]
                backendHint = "Check python3 installation and audio service"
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

            function ensureBuffer() {
                if (!ecgBuffer || ecgBuffer.length !== sampleCount) {
                    var arr = []
                    for (var i = 0; i < sampleCount; i++) {
                        arr.push(0.0)
                    }
                    ecgBuffer = arr
                }
            }

            Component.onCompleted: {
                ensureBuffer()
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
                ensureBuffer()
                elapsedSec += dt
                var energy = Math.min(1.8, (root.liveBass * 0.58 + root.liveMid * 0.28 + root.livePeak * 0.24) * root.sensitivity)
                smoothedEnergy = smoothedEnergy * 0.72 + energy * 0.28

                var isAudioActive = root.backendStatus === "ok" && (smoothedEnergy > 0.025 || root.livePeak > 0.03)

                if (root.visualMode === "ecg") {
                    if (isAudioActive) {
                        idleTimerSec = 0.0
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
                            pulseAmplitude = 0.24
                            pulseSpeed = 0.032
                        }
                    } else {
                        idleTimerSec = 0.0
                    }

                    // Advance ring buffer at a consistent 62 steps/sec regardless of 30/60 FPS cap
                    scrollAccum += dt * 62.0
                    var steps = Math.min(6, Math.floor(scrollAccum))
                    scrollAccum -= steps

                    var buf = ecgBuffer
                    for (var s = 0; s < steps; s++) {
                        var sampleVal = 0.0
                        if (pulsePhase >= 0.0) {
                            sampleVal = samplePQRST(pulsePhase) * pulseAmplitude
                            if (root.electricJitter && isAudioActive && pulsePhase > 0.27 && pulsePhase < 0.49 && pulseAmplitude > 0.42) {
                                sampleVal += (Math.random() - 0.5) * 0.18 * pulseAmplitude
                            }
                            pulsePhase += pulseSpeed
                            if (pulsePhase > 1.0) {
                                pulsePhase = -1.0
                            }
                        } else if (isAudioActive) {
                            var ripple = Math.sin(elapsedSec * 28.0 + s * 0.7) * root.liveMid * 0.11 * root.sensitivity
                            var highSpark = (Math.random() - 0.5) * root.liveTreble * 0.14 * root.sensitivity
                            sampleVal = ripple + (root.electricJitter ? highSpark : 0.0)
                        } else if (root.idlePulse) {
                            sampleVal = Math.sin(elapsedSec * 2.2) * 0.009
                        }

                        buf.shift()
                        buf.push(Math.max(-0.95, Math.min(0.95, sampleVal)))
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
                var maxAmp = Math.max(8.0, h * 0.42)
                var pts = []
                var i = 0

                if (root.visualMode === "ecg") {
                    ensureBuffer()
                    var n = ecgBuffer.length
                    if (n < 2) {
                        return pts
                    }
                    for (i = 0; i < n; i++) {
                        var x = (i / (n - 1)) * w
                        var y = midY - ecgBuffer[i] * maxAmp
                        pts.push({ x: x, y: y })
                    }
                    return pts
                }

                var bars = root.liveBars
                var barCount = (bars && bars.length > 0) ? bars.length : 48
                var isSilent = root.backendStatus !== "ok" || root.livePeak < 0.02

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
                        } else if (!isSilent) {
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
                    } else if (!isSilent) {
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
                // Proportionally scale thickness on compact widget sizes to prevent vertical clipping
                var sizeScale = Math.max(0.7, Math.min(1.15, h / 120.0))
                var thickness = root.lineThickness * sizeScale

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
                if (pts.length < 2) {
                    return
                }
                var useSmooth = (root.visualMode === "smooth")

                ctx.lineCap = "round"
                ctx.lineJoin = root.visualMode === "lightning" ? "miter" : "round"
                ctx.miterLimit = 4

                // Layer 1: Wide Outer Aura / Bloom (#9333EA deep violet)
                if (glow > 0.05) {
                    tracePath(ctx, pts, useSmooth)
                    ctx.lineWidth = thickness * 6.4
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.aura, Math.min(0.46, 0.21 * glow))
                    ctx.stroke()

                    // Layer 2: Primary Neon Glow (#E879F9 storm magenta)
                    tracePath(ctx, pts, useSmooth)
                    ctx.lineWidth = thickness * 2.7
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.primary, Math.min(0.88, 0.56 * glow))
                    ctx.stroke()
                }

                // Optional secondary lightning branch arc on heavy beats in Lightning mode
                if (root.visualMode === "lightning" && root.liveBeat > 0.25 && glow > 0.1 && pts.length > 8) {
                    ctx.beginPath()
                    var startIdx = Math.floor(pts.length * 0.25)
                    var endIdx = Math.floor(pts.length * 0.75)
                    ctx.moveTo(pts[startIdx].x, pts[startIdx].y)
                    for (var b = startIdx + 2; b < endIdx; b += 3) {
                        var offset = (Math.random() - 0.5) * h * 0.24 * root.liveBeat
                        ctx.lineTo(pts[b].x, pts[b].y + offset)
                    }
                    ctx.lineWidth = Math.max(1.0, thickness * 0.75)
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.primary, Math.min(0.72, 0.48 * glow))
                    ctx.stroke()
                }

                // Layer 3: Crisp Electric White Core Line (#F8F0FF)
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

        // Subtle connecting indicator (only appears if startup takes > 1.2s)
        Rectangle {
            id: connectingPill
            visible: root.showConnectingBadge && root.backendStatus === "starting"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: connectingLabel.implicitWidth + 20
            height: connectingLabel.implicitHeight + 8
            radius: height / 2
            color: Qt.rgba(0.09, 0.03, 0.18, 0.72)
            border.width: 1
            border.color: root.hexToRgba(root.activePalette.primary, 0.35)

            QQC2.Label {
                id: connectingLabel
                anchors.centerIn: parent
                text: "Connecting to audio…"
                color: "#E9D5FF"
                font.pixelSize: 10
            }
        }

        // Production-grade glassmorphism error overlay when audio backend is missing/unreachable
        Rectangle {
            id: errorOverlay
            visible: root.backendStatus === "error" && root.backendError.length > 0
            anchors.centerIn: parent
            width: Math.min(parent.width - 16, Math.max(210, errorCol.implicitWidth + 24))
            height: Math.min(parent.height - 10, errorCol.implicitHeight + 16)
            radius: 12
            color: Qt.rgba(0.09, 0.03, 0.18, 0.88)
            border.width: 1
            border.color: root.hexToRgba(root.activePalette.primary, 0.55)

            ColumnLayout {
                id: errorCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Kirigami.Icon {
                        source: "dialog-warning"
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        color: root.activePalette.primary
                    }

                    QQC2.Label {
                        text: "Audio Backend Unavailable"
                        color: "#F8F0FF"
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    QQC2.Button {
                        text: "Retry"
                        flat: true
                        font.pixelSize: 10
                        Layout.preferredHeight: 22
                        onClicked: root.retryAudioBridge()
                    }
                }

                QQC2.Label {
                    text: root.backendError
                    color: "#E9D5FF"
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                QQC2.Label {
                    visible: root.backendHint.length > 0 && container.height >= 92
                    text: root.backendHint
                    color: root.activePalette.primary
                    font.pixelSize: 10
                    font.family: "monospace"
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
