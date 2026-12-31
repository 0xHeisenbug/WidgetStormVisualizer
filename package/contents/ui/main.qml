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
    readonly property string visualMode: Plasmoid.configuration.visualMode || "lightning"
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

    // Latest live audio metrics from audio_bridge.py (fast attack / medium release)
    property var liveBars: []
    property real liveBass: 0.0
    property real liveMid: 0.0
    property real liveTreble: 0.0
    property real liveRms: 0.0
    property real livePeak: 0.0
    property real liveBeat: 0.0
    property real liveBeatEnv: 0.0
    property real liveFlux: 0.0
    property int lastBeatSeq: -1

    signal beatStrike(real strength)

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
        lastBeatSeq = -1
        backendStatus = "starting"
        backendError = ""
        backendHint = ""
        showConnectingBadge = false
        bridgeLauncher.connectSource(cmd)
    }

    function retryAudioBridge() {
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

    function applyBarsEnvelope(incoming) {
        if (!Array.isArray(incoming) || incoming.length === 0) {
            return
        }
        var n = incoming.length
        var cur = liveBars
        if (!Array.isArray(cur) || cur.length !== n) {
            var init = []
            for (var k = 0; k < n; k++) {
                init.push(Number.isFinite(incoming[k]) ? incoming[k] : 0.0)
            }
            liveBars = init
            return
        }
        // Fast attack (0.78) so kicks hit immediately, medium release (0.32) for organic falloff
        var next = new Array(n)
        for (var i = 0; i < n; i++) {
            var target = Number.isFinite(incoming[i]) ? incoming[i] : 0.0
            var prev = Number.isFinite(cur[i]) ? cur[i] : 0.0
            var coeff = target >= prev ? 0.78 : 0.32
            next[i] = prev + (target - prev) * coeff
        }
        liveBars = next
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
                    liveBeatEnv = Number.isFinite(data.beat_env) ? data.beat_env : (Number.isFinite(data.beat) ? data.beat : 0.0)
                    liveBeat = liveBeatEnv
                    liveFlux = Number.isFinite(data.flux) ? data.flux : 0.0

                    applyBarsEnvelope(data.bars)

                    // Anti-drop beat_seq trigger: fires immediately on every detected onset
                    if (typeof data.beat_seq === "number" && Number.isFinite(data.beat_seq)) {
                        var seq = Math.floor(data.beat_seq)
                        if (lastBeatSeq < 0) {
                            lastBeatSeq = seq
                        } else if (seq > lastBeatSeq) {
                            lastBeatSeq = seq
                            var strength = Math.min(1.0, Math.max(0.55, liveBeatEnv))
                            root.beatStrike(strength)
                        }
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

        // Main StormPulse Organic Lightning / ECG / Smooth Wave Canvas
        Canvas {
            id: stormCanvas
            anchors.fill: parent
            anchors.margins: root.showGlassBackground ? 8 : 2
            renderStrategy: Canvas.Cooperative
            antialiasing: true

            // Shared animation state
            property real elapsedSec: 0.0
            property real lastFrameMs: 0.0
            property real localBeatFlash: 0.0

            // Storm Lightning state
            property int boltSeed: 1337
            property int polarityFlip: 1
            property var spinePolarity: []
            property var activeBranches: []
            property real idleSparkTimer: 0.0

            // ECG ring buffer state
            property int sampleCount: 144
            property var ecgBuffer: []
            property real scrollAccum: 0.0
            property real pulsePhase: -1.0
            property real pulseAmplitude: 0.0
            property real pulseSpeed: 0.046
            property real idleTimerSec: 0.0
            property real smoothedEnergy: 0.0

            function seededRand(seed) {
                var x = Math.sin(seed * 12.9898 + 78.233) * 43758.5453
                return x - Math.floor(x)
            }

            function ensureBuffer() {
                if (!ecgBuffer || ecgBuffer.length !== sampleCount) {
                    var arr = []
                    for (var i = 0; i < sampleCount; i++) {
                        arr.push(0.0)
                    }
                    ecgBuffer = arr
                }
            }

            function ensurePolarity(count) {
                if (!spinePolarity || spinePolarity.length !== count) {
                    var pol = []
                    for (var i = 0; i < count; i++) {
                        var r = seededRand(boltSeed + i * 7.3)
                        pol.push(r > 0.5 ? 1 : -1)
                    }
                    spinePolarity = pol
                }
            }

            Component.onCompleted: {
                ensureBuffer()
                ensurePolarity(33)
                lastFrameMs = Date.now()
            }

            Connections {
                target: root
                function onBeatStrike(strength) {
                    stormCanvas.onBeatStrike(strength)
                }
            }

            function onBeatStrike(strength) {
                var s = Math.min(1.0, Math.max(0.45, strength))
                localBeatFlash = Math.min(1.0, Math.max(localBeatFlash, s))
                boltSeed = (boltSeed * 1664525 + 1013904223) % 2147483647
                polarityFlip = -polarityFlip

                // Update organic polarity along the lightning spine on every beat
                var count = 33
                var pol = new Array(count)
                for (var i = 0; i < count; i++) {
                    var r = seededRand(boltSeed + i * 13.7)
                    var groupSign = (Math.floor(i / 2) % 2 === 0) ? 1 : -1
                    pol[i] = (r > 0.30 ? groupSign : -groupSign) * polarityFlip
                }
                spinePolarity = pol

                // Spawn 2-4 forked lightning branches from the highest active peaks
                if (root.visualMode === "lightning" && width > 8 && height > 8) {
                    spawnForkedBranches(s)
                }

                // Beat-locked ECG trigger (allows pre-empting active pulse after phase > 0.45)
                if (root.visualMode === "ecg") {
                    if (pulsePhase < 0.0 || pulsePhase > 0.45) {
                        pulsePhase = 0.0
                        pulseAmplitude = Math.min(0.96, Math.max(0.36, s * 0.85 + root.liveBass * 0.45))
                        pulseSpeed = 0.046 + Math.min(0.032, s * 0.025)
                        idleTimerSec = 0.0
                    }
                }
            }

            // Recursive midpoint displacement for natural sharp lightning fractures
            // When spineMode=true, keeps horizontal progression clean so the bolt never folds back over itself
            function subdivideLightning(p1, p2, roughness, depth, seed, spineMode) {
                if (depth <= 0) {
                    return [p1, p2]
                }
                var mx = (p1.x + p2.x) * 0.5
                var my = (p1.y + p2.y) * 0.5
                var dx = p2.x - p1.x
                var dy = p2.y - p1.y
                var len = Math.sqrt(dx * dx + dy * dy)
                if (len < 1.5) {
                    return [p1, p2]
                }
                var rand = (seededRand(seed * 1.37 + depth * 31.1) - 0.5) * 2.0
                var mid
                if (spineMode) {
                    var segW = Math.abs(dx)
                    var jitterY = rand * roughness * Math.max(segW, len * 0.45) * 0.42
                    var jitterX = (seededRand(seed * 2.71 + depth * 17.3) - 0.5) * segW * 0.22
                    mid = { x: mx + jitterX, y: my + jitterY }
                } else {
                    var nx = -dy / len
                    var ny = dx / len
                    var disp = rand * roughness * len * 0.45
                    mid = { x: mx + nx * disp, y: my + ny * disp }
                }

                var left = subdivideLightning(p1, mid, roughness * 0.62, depth - 1, seed * 2.13 + 1.7, spineMode)
                var right = subdivideLightning(mid, p2, roughness * 0.62, depth - 1, seed * 3.17 + 5.3, spineMode)
                return left.slice(0, left.length - 1).concat(right)
            }

            function buildMirroredLightningSpine(w, h) {
                var midY = h * 0.54
                var maxAmp = Math.max(8.0, h * 0.43)
                var isSilent = (root.backendStatus !== "ok" || root.liveRms < 0.015)

                var halfSteps = 16
                var totalNodes = halfSteps * 2 + 1 // 33 anchor nodes (mirrored center-out)
                ensurePolarity(totalNodes)

                var bars = root.liveBars
                var barCount = (bars && bars.length > 0) ? bars.length : 48
                var anchors = []

                for (var i = 0; i < totalNodes; i++) {
                    var u = i / (totalNodes - 1) // 0.0 (left) -> 0.5 (center) -> 1.0 (right)
                    var distFromCenter = Math.abs(u - 0.5) * 2.0 // 0.0 at center, 1.0 at edges
                    var edgeEnv = Math.pow(Math.max(0.0, Math.sin(u * Math.PI)), 0.72)

                    var x = u * w
                    var y = midY

                    if (isSilent) {
                        if (root.idlePulse) {
                            var calmWave = Math.sin(elapsedSec * 2.2 + u * 8.0) * 0.055
                            var microSpark = Math.sin(elapsedSec * 6.8 + seededRand(boltSeed + i) * 6.28) * 0.025
                            y = midY - (calmWave + microSpark) * edgeEnv * maxAmp
                        }
                    } else {
                        // Map center -> low bass/kick bars, edges -> mid & treble bars
                        var bIdx = Math.min(barCount - 1, Math.floor(distFromCenter * (barCount * 0.85)))
                        var bandVal = (bars && bars.length > 0) ? bars[bIdx] : 0.0
                        var scaled = Math.min(1.0, bandVal * root.sensitivity * (0.78 + localBeatFlash * 0.42))

                        // Subtle living drift between beats driven by mid/treble/flux
                        var drift = (seededRand(boltSeed + i * 5.9) - 0.5) * 0.34
                        var flow = Math.sin(elapsedSec * 14.0 + i * 0.9) * (0.04 + root.liveTreble * 0.14 + root.liveFlux * 0.16)
                        var pol = spinePolarity[i] !== undefined ? spinePolarity[i] : 1
                        var rawAmp = (scaled * (0.72 + Math.abs(drift)) * pol + flow) * edgeEnv
                        if (root.electricJitter && localBeatFlash > 0.2) {
                            rawAmp += (seededRand(boltSeed + i * 21.3 + Math.floor(elapsedSec * 18)) - 0.5) * 0.24 * localBeatFlash * edgeEnv
                        }
                        y = midY - Math.max(-0.96, Math.min(0.96, rawAmp)) * maxAmp
                    }
                    anchors.push({ x: x, y: y })
                }

                // Subdivide segments with deterministic midpoint displacement (depth 2)
                var roughness = isSilent ? 0.14 : Math.min(0.88, 0.34 + localBeatFlash * 0.42 + root.liveFlux * 0.22)
                var finalPts = [anchors[0]]
                for (var s = 0; s < anchors.length - 1; s++) {
                    var segPts = subdivideLightning(
                        anchors[s],
                        anchors[s + 1],
                        roughness,
                        2,
                        boltSeed + s * 17.31,
                        true
                    )
                    for (var p = 1; p < segPts.length; p++) {
                        finalPts.push(segPts[p])
                    }
                }
                return finalPts
            }

            function spawnForkedBranches(strength) {
                var w = width
                var h = height
                var spine = buildMirroredLightningSpine(w, h)
                if (spine.length < 16) {
                    return
                }

                var midY = h * 0.54
                var branchCount = Math.min(4, Math.max(2, Math.floor(2 + strength * 2.2)))
                var branches = activeBranches ? activeBranches.slice() : []

                for (var b = 0; b < branchCount; b++) {
                    var rIdx = seededRand(boltSeed + b * 43.17)
                    // Favor central 60% of the bolt where bass/kick energy peaks
                    var idx = Math.floor(spine.length * (0.20 + rIdx * 0.60))
                    var start = spine[idx]
                    var dirY = (start.y <= midY) ? -1 : 1
                    if (seededRand(boltSeed + b * 19.3) > 0.72) {
                        dirY = -dirY
                    }
                    var dirX = (seededRand(boltSeed + b * 29.9) > 0.5 ? 1 : -1)
                    var reachX = (w * (0.06 + seededRand(boltSeed + b * 11.7) * 0.11)) * dirX
                    var reachY = (h * (0.16 + strength * 0.26)) * dirY

                    var end = {
                        x: Math.max(6, Math.min(w - 6, start.x + reachX)),
                        y: Math.max(4, Math.min(h - 4, start.y + reachY))
                    }
                    var pts = subdivideLightning(start, end, 0.78, 3, boltSeed + b * 97.3, false)
                    branches.push({
                        points: pts,
                        alpha: 0.85 + seededRand(boltSeed + b * 5.1) * 0.15,
                        width: Math.max(0.85, root.lineThickness * (0.48 + strength * 0.22))
                    })
                }

                // Cap branch pool to prevent overload on rapid double-kick passages
                if (branches.length > 10) {
                    branches = branches.slice(branches.length - 10)
                }
                activeBranches = branches
            }

            // Realistic cardiac P-Q-R-S-T waveform template for secondary ECG mode
            function samplePQRST(p) {
                if (p < 0.0 || p > 1.0) return 0.0
                if (p < 0.15) return 0.14 * Math.sin((p / 0.15) * Math.PI)
                if (p < 0.23) return 0.0
                if (p < 0.29) return -0.22 * Math.sin(((p - 0.23) / 0.06) * Math.PI)
                if (p < 0.39) {
                    var r = (p - 0.29) / 0.10
                    return r < 0.5 ? (r * 2.0) : (2.0 - r * 2.0)
                }
                if (p < 0.48) {
                    var s = (p - 0.39) / 0.09
                    return -0.42 * (s < 0.45 ? (s / 0.45) : (1.0 - (s - 0.45) / 0.55))
                }
                if (p < 0.58) return 0.02
                if (p < 0.82) return 0.21 * Math.sin(((p - 0.58) / 0.24) * Math.PI)
                return 0.0
            }

            function stepSimulation(dt) {
                ensureBuffer()
                elapsedSec += dt

                // Smooth decay for beat flash (~180-220ms)
                localBeatFlash = Math.max(0.0, Math.max(localBeatFlash - dt * 4.8, root.liveBeatEnv * 0.9))

                // Decay forked lightning branches smoothly (~140-220ms)
                if (activeBranches && activeBranches.length > 0) {
                    var kept = []
                    for (var b = 0; b < activeBranches.length; b++) {
                        var br = activeBranches[b]
                        var nextAlpha = br.alpha - dt * 5.2
                        if (nextAlpha > 0.03) {
                            kept.push({
                                points: br.points,
                                alpha: nextAlpha,
                                width: br.width
                            })
                        }
                    }
                    activeBranches = kept
                }

                // Occasional gentle standby spark when idlePulse is enabled in Lightning mode
                var isSilent = (root.backendStatus !== "ok" || root.liveRms < 0.015)
                if (root.visualMode === "lightning" && isSilent && root.idlePulse) {
                    idleSparkTimer += dt
                    if (idleSparkTimer > 2.4) {
                        idleSparkTimer = 0.0
                        boltSeed = (boltSeed + 7919) % 2147483647
                        localBeatFlash = 0.22
                    }
                } else {
                    idleSparkTimer = 0.0
                }

                // Secondary ECG mode ring-buffer update (strictly beat_seq driven, no fake metronome)
                if (root.visualMode === "ecg") {
                    var energy = Math.min(1.6, (root.liveBass * 0.65 + root.liveMid * 0.25 + root.livePeak * 0.15) * root.sensitivity)
                    smoothedEnergy = smoothedEnergy * 0.55 + energy * 0.45
                    var isAudioActive = (root.backendStatus === "ok" && root.liveRms >= 0.015)

                    if (!isAudioActive && root.idlePulse) {
                        idleTimerSec += dt
                        if (pulsePhase < 0.0 && idleTimerSec >= 1.75) {
                            idleTimerSec = 0.0
                            pulsePhase = 0.0
                            pulseAmplitude = 0.24
                            pulseSpeed = 0.034
                        }
                    } else if (isAudioActive) {
                        idleTimerSec = 0.0
                    }

                    scrollAccum += dt * 62.0
                    var steps = Math.min(6, Math.floor(scrollAccum))
                    scrollAccum -= steps

                    var buf = ecgBuffer
                    for (var s = 0; s < steps; s++) {
                        var sampleVal = 0.0
                        if (pulsePhase >= 0.0) {
                            sampleVal = samplePQRST(pulsePhase) * pulseAmplitude
                            if (root.electricJitter && isAudioActive && pulsePhase > 0.27 && pulsePhase < 0.49 && pulseAmplitude > 0.4) {
                                sampleVal += (seededRand(boltSeed + s * 9.3 + elapsedSec * 12) - 0.5) * 0.18 * pulseAmplitude
                            }
                            pulsePhase += pulseSpeed
                            if (pulsePhase > 1.0) {
                                pulsePhase = -1.0
                            }
                        } else if (isAudioActive) {
                            sampleVal = Math.sin(elapsedSec * 28.0 + s * 0.7) * root.liveMid * 0.09 * root.sensitivity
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
                grad.addColorStop(0.12, root.hexToRgba(hexColor, alpha))
                grad.addColorStop(0.88, root.hexToRgba(hexColor, alpha))
                grad.addColorStop(1.0, root.hexToRgba(hexColor, 0.0))
                return grad
            }

            function buildPoints(w, h) {
                var midY = h * 0.54
                var maxAmp = Math.max(8.0, h * 0.42)
                var pts = []
                var i = 0

                if (root.visualMode === "lightning") {
                    return buildMirroredLightningSpine(w, h)
                }

                if (root.visualMode === "ecg") {
                    ensureBuffer()
                    var n = ecgBuffer.length
                    if (n < 2) {
                        return pts
                    }
                    for (i = 0; i < n; i++) {
                        pts.push({ x: (i / (n - 1)) * w, y: midY - ecgBuffer[i] * maxAmp })
                    }
                    return pts
                }

                // Smooth Wave mode
                var bars = root.liveBars
                var barCount = (bars && bars.length > 0) ? bars.length : 48
                var isSilent = root.backendStatus !== "ok" || root.liveRms < 0.015
                var count = Math.max(32, barCount)
                for (i = 0; i < count; i++) {
                    var u = i / (count - 1)
                    var sx = u * w
                    var distFromCenter = Math.abs(u - 0.5) * 2.0
                    var bIdx = Math.min(barCount - 1, Math.floor(distFromCenter * (barCount * 0.85)))
                    var sv = (bars && bars.length > 0 ? bars[bIdx] : 0.0) * root.sensitivity
                    var env = Math.sin(u * Math.PI)
                    var wavePhase = Math.sin(elapsedSec * 7.5 + i * 0.42)
                    var sy = midY
                    if (isSilent && root.idlePulse) {
                        sy = midY - Math.sin(elapsedSec * 2.4 + i * 0.25) * (maxAmp * 0.07) * env
                    } else if (!isSilent) {
                        sy = midY - Math.max(-0.95, Math.min(0.95, sv * wavePhase * (0.85 + localBeatFlash * 0.25) * env)) * maxAmp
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
                var flash = localBeatFlash
                var sizeScale = Math.max(0.7, Math.min(1.15, h / 120.0))
                var thickness = root.lineThickness * sizeScale

                // Layer 0: Ambient luminous baseline (25% alpha, horizontal fade-out)
                ctx.beginPath()
                ctx.moveTo(0, midY)
                ctx.lineTo(w, midY)
                ctx.lineWidth = 1.0
                ctx.strokeStyle = createFadeGradient(ctx, w, pal.baseline, 0.25)
                ctx.stroke()

                var pts = buildPoints(w, h)
                if (pts.length < 2) {
                    return
                }
                var isLightning = (root.visualMode === "lightning")
                var useSmooth = (root.visualMode === "smooth")

                ctx.lineCap = "round"
                ctx.lineJoin = isLightning ? "bevel" : "round"
                ctx.miterLimit = 4

                // Layer 1: Wide Outer Bloom (#9333EA) — expands on beat strike like illuminating storm clouds
                if (glow > 0.05) {
                    tracePath(ctx, pts, useSmooth)
                    ctx.lineWidth = thickness * (6.2 + flash * 3.8)
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.aura, Math.min(0.58, (0.20 + flash * 0.24) * glow))
                    ctx.stroke()

                    // Layer 2: Plasma Glow (#E879F9)
                    tracePath(ctx, pts, useSmooth)
                    ctx.lineWidth = thickness * (2.6 + flash * 1.4)
                    ctx.strokeStyle = createFadeGradient(ctx, w, pal.primary, Math.min(0.92, (0.54 + flash * 0.28) * glow))
                    ctx.stroke()
                }

                // Layer 3: Forked Lightning Branches (smooth decay after each beat)
                if (isLightning && activeBranches && activeBranches.length > 0) {
                    for (var b = 0; b < activeBranches.length; b++) {
                        var br = activeBranches[b]
                        if (!br.points || br.points.length < 2) {
                            continue
                        }
                        if (glow > 0.05) {
                            tracePath(ctx, br.points, false)
                            ctx.lineWidth = br.width * 2.8
                            ctx.strokeStyle = root.hexToRgba(pal.primary, Math.min(0.75, br.alpha * 0.52 * glow))
                            ctx.stroke()
                        }
                        tracePath(ctx, br.points, false)
                        ctx.lineWidth = br.width
                        ctx.strokeStyle = root.hexToRgba(pal.core, Math.min(0.95, br.alpha * 0.88))
                        ctx.stroke()
                    }
                }

                // Layer 4: Crisp Electric White Core (#F8F0FF)
                tracePath(ctx, pts, useSmooth)
                ctx.lineWidth = thickness * (1.0 + flash * 0.22)
                ctx.strokeStyle = createFadeGradient(ctx, w, pal.core, 0.99)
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
