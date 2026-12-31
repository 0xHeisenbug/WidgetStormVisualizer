import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: configRoot

    // Plasma 6 KConfigXT automatic bindings
    property string cfg_colorPreset
    property string cfg_customCoreColor
    property string cfg_customPrimaryColor
    property string cfg_customAuraColor
    property string cfg_visualMode
    property double cfg_sensitivity
    property double cfg_lineThickness
    property double cfg_glowIntensity
    property bool cfg_idlePulse
    property bool cfg_electricJitter
    property int cfg_fpsCap
    property bool cfg_showGlassBackground

    readonly property var presetModel: [
        { label: "Storm Violet (Dr460nized Default)", value: "stormViolet" },
        { label: "Cyber Cyan", value: "cyberCyan" },
        { label: "Crimson Pulse", value: "crimsonPulse" },
        { label: "Custom Hex", value: "custom" }
    ]

    readonly property var modeModel: [
        { label: "ECG Heartbeat (P-Q-R-S-T)", value: "ecg" },
        { label: "Lightning Spike", value: "lightning" },
        { label: "Smooth Wave", value: "smooth" }
    ]

    readonly property var fpsModel: [
        { label: "60 FPS (Ultra Smooth)", value: 60 },
        { label: "30 FPS (VM & Battery Friendly)", value: 30 }
    ]

    function findIndex(model, value) {
        for (var i = 0; i < model.length; i++) {
            if (model[i].value === value) {
                return i
            }
        }
        return 0
    }

    Kirigami.FormLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        // --- Visual Style ---
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "StormPulse Visual Style"
        }

        QQC2.ComboBox {
            id: presetCombo
            Kirigami.FormData.label: "Color Preset:"
            model: configRoot.presetModel
            textRole: "label"
            currentIndex: configRoot.findIndex(configRoot.presetModel, configRoot.cfg_colorPreset)
            onActivated: function(index) {
                configRoot.cfg_colorPreset = configRoot.presetModel[index].value
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Core Line Hex:"
            visible: configRoot.cfg_colorPreset === "custom"
            spacing: 8

            Rectangle {
                width: 22
                height: 22
                radius: 5
                color: /^#[0-9A-Fa-f]{6}$/.test(coreField.text) ? coreField.text : "#F8F0FF"
                border.width: 1
                border.color: "#80FFFFFF"
            }

            QQC2.TextField {
                id: coreField
                text: configRoot.cfg_customCoreColor
                placeholderText: "#F8F0FF"
                maximumLength: 7
                onTextEdited: configRoot.cfg_customCoreColor = text
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Primary Glow Hex:"
            visible: configRoot.cfg_colorPreset === "custom"
            spacing: 8

            Rectangle {
                width: 22
                height: 22
                radius: 5
                color: /^#[0-9A-Fa-f]{6}$/.test(primaryField.text) ? primaryField.text : "#E879F9"
                border.width: 1
                border.color: "#80FFFFFF"
            }

            QQC2.TextField {
                id: primaryField
                text: configRoot.cfg_customPrimaryColor
                placeholderText: "#E879F9"
                maximumLength: 7
                onTextEdited: configRoot.cfg_customPrimaryColor = text
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Outer Aura Hex:"
            visible: configRoot.cfg_colorPreset === "custom"
            spacing: 8

            Rectangle {
                width: 22
                height: 22
                radius: 5
                color: /^#[0-9A-Fa-f]{6}$/.test(auraField.text) ? auraField.text : "#9333EA"
                border.width: 1
                border.color: "#80FFFFFF"
            }

            QQC2.TextField {
                id: auraField
                text: configRoot.cfg_customAuraColor
                placeholderText: "#9333EA"
                maximumLength: 7
                onTextEdited: configRoot.cfg_customAuraColor = text
            }
        }

        QQC2.ComboBox {
            id: modeCombo
            Kirigami.FormData.label: "Visual Mode:"
            model: configRoot.modeModel
            textRole: "label"
            currentIndex: configRoot.findIndex(configRoot.modeModel, configRoot.cfg_visualMode)
            onActivated: function(index) {
                configRoot.cfg_visualMode = configRoot.modeModel[index].value
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Line Thickness:"
            spacing: 8

            QQC2.Slider {
                id: thicknessSlider
                from: 1.0
                to: 5.0
                stepSize: 0.2
                value: configRoot.cfg_lineThickness
                onMoved: configRoot.cfg_lineThickness = value
            }

            QQC2.Label {
                text: thicknessSlider.value.toFixed(1) + " px"
                Layout.minimumWidth: 44
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Glow Intensity:"
            spacing: 8

            QQC2.Slider {
                id: glowSlider
                from: 0.0
                to: 2.0
                stepSize: 0.1
                value: configRoot.cfg_glowIntensity
                onMoved: configRoot.cfg_glowIntensity = value
            }

            QQC2.Label {
                text: Math.round(glowSlider.value * 100) + "%"
                Layout.minimumWidth: 44
            }
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: "Backing:"
            text: "Enable subtle violet glassmorphism backing"
            checked: configRoot.cfg_showGlassBackground
            onToggled: configRoot.cfg_showGlassBackground = checked
        }

        // --- Audio & Behavior ---
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Audio Reactivity & Performance"
        }

        RowLayout {
            Kirigami.FormData.label: "Sensitivity / Gain:"
            spacing: 8

            QQC2.Slider {
                id: sensitivitySlider
                from: 0.3
                to: 3.0
                stepSize: 0.05
                value: configRoot.cfg_sensitivity
                onMoved: configRoot.cfg_sensitivity = value
            }

            QQC2.Label {
                text: sensitivitySlider.value.toFixed(2) + "x"
                Layout.minimumWidth: 44
            }
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: "Standby Behavior:"
            text: "Show gentle standby ECG pulse when audio is silent"
            checked: configRoot.cfg_idlePulse
            onToggled: configRoot.cfg_idlePulse = checked
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: "Beat Effects:"
            text: "Add electric lightning jitter on heavy beats"
            checked: configRoot.cfg_electricJitter
            onToggled: configRoot.cfg_electricJitter = checked
        }

        QQC2.ComboBox {
            id: fpsCombo
            Kirigami.FormData.label: "Framerate Cap:"
            model: configRoot.fpsModel
            textRole: "label"
            currentIndex: configRoot.findIndex(configRoot.fpsModel, configRoot.cfg_fpsCap)
            onActivated: function(index) {
                configRoot.cfg_fpsCap = configRoot.fpsModel[index].value
            }
        }
    }
}
