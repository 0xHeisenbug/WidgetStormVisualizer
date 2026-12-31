import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.ScrollView {
    id: configRoot

    // Plasma 6 KConfigXT automatic bindings (1:1 match with main.xml)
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
        { label: "Storm Violet (Dr460nized Default)", value: "stormViolet", core: "#F8F0FF", primary: "#E879F9", aura: "#9333EA" },
        { label: "Cyber Cyan", value: "cyberCyan", core: "#F0FDFF", primary: "#22D3EE", aura: "#0284C7" },
        { label: "Crimson Pulse", value: "crimsonPulse", core: "#FFF1F2", primary: "#FB7185", aura: "#E11D48" },
        { label: "Custom Hex", value: "custom", core: "#F8F0FF", primary: "#E879F9", aura: "#9333EA" }
    ]

    readonly property var modeModel: [
        { label: "Storm Lightning (Beat-Reactive)", value: "lightning" },
        { label: "ECG Heartbeat (P-Q-R-S-T)", value: "ecg" },
        { label: "Smooth Wave", value: "smooth" }
    ]

    readonly property var fpsModel: [
        { label: "60 FPS (Ultra Smooth)", value: 60 },
        { label: "30 FPS (VM & Battery Friendly)", value: 30 }
    ]

    function isValidHex(hex) {
        return typeof hex === "string" && /^#[0-9A-Fa-f]{6}$/.test(hex)
    }

    function findIndex(model, value) {
        for (var i = 0; i < model.length; i++) {
            if (model[i].value === value) {
                return i
            }
        }
        return 0
    }

    readonly property var previewColors: {
        if (cfg_colorPreset === "custom") {
            return {
                core: isValidHex(cfg_customCoreColor) ? cfg_customCoreColor : "#F8F0FF",
                primary: isValidHex(cfg_customPrimaryColor) ? cfg_customPrimaryColor : "#E879F9",
                aura: isValidHex(cfg_customAuraColor) ? cfg_customAuraColor : "#9333EA"
            }
        }
        var idx = findIndex(presetModel, cfg_colorPreset)
        return presetModel[idx]
    }

    function resetToDefaults() {
        cfg_colorPreset = "stormViolet"
        cfg_customCoreColor = "#F8F0FF"
        cfg_customPrimaryColor = "#E879F9"
        cfg_customAuraColor = "#9333EA"
        cfg_visualMode = "lightning"
        cfg_sensitivity = 1.35
        cfg_lineThickness = 2.2
        cfg_glowIntensity = 1.0
        cfg_idlePulse = true
        cfg_electricJitter = true
        cfg_fpsCap = 60
        cfg_showGlassBackground = false
    }

    Kirigami.FormLayout {
        width: configRoot.availableWidth

        // --- Visual Style ---
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "StormPulse Visual Style"
        }

        RowLayout {
            Kirigami.FormData.label: "Color Preset:"
            spacing: 10

            QQC2.ComboBox {
                id: presetCombo
                model: configRoot.presetModel
                textRole: "label"
                currentIndex: configRoot.findIndex(configRoot.presetModel, configRoot.cfg_colorPreset)
                onActivated: function(index) {
                    configRoot.cfg_colorPreset = configRoot.presetModel[index].value
                }
            }

            // Live 3-layer palette swatch preview for every preset
            Item {
                implicitWidth: swatchRow.implicitWidth
                implicitHeight: swatchRow.implicitHeight
                QQC2.ToolTip.visible: swatchHover.containsMouse
                QQC2.ToolTip.text: "Core / Primary Glow / Outer Aura"

                Row {
                    id: swatchRow
                    spacing: 4

                    Rectangle {
                        width: 16; height: 16; radius: 8
                        color: configRoot.previewColors.core
                        border.width: 1; border.color: "#80FFFFFF"
                    }
                    Rectangle {
                        width: 16; height: 16; radius: 8
                        color: configRoot.previewColors.primary
                        border.width: 1; border.color: "#80FFFFFF"
                    }
                    Rectangle {
                        width: 16; height: 16; radius: 8
                        color: configRoot.previewColors.aura
                        border.width: 1; border.color: "#80FFFFFF"
                    }
                }

                MouseArea {
                    id: swatchHover
                    anchors.fill: parent
                    hoverEnabled: true
                }
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Core Line Hex:"
            visible: configRoot.cfg_colorPreset === "custom"
            spacing: 8

            Rectangle {
                width: 22; height: 22; radius: 5
                color: configRoot.isValidHex(coreField.text) ? coreField.text : "#F8F0FF"
                border.width: 1
                border.color: configRoot.isValidHex(coreField.text) ? "#80FFFFFF" : "#EF4444"
            }

            QQC2.TextField {
                id: coreField
                text: configRoot.cfg_customCoreColor
                placeholderText: "#F8F0FF"
                maximumLength: 7
                onTextEdited: configRoot.cfg_customCoreColor = text
            }

            QQC2.Label {
                visible: !configRoot.isValidHex(coreField.text)
                text: "Use #RRGGBB (fallback active)"
                color: "#F87171"
                font.pixelSize: 11
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Primary Glow Hex:"
            visible: configRoot.cfg_colorPreset === "custom"
            spacing: 8

            Rectangle {
                width: 22; height: 22; radius: 5
                color: configRoot.isValidHex(primaryField.text) ? primaryField.text : "#E879F9"
                border.width: 1
                border.color: configRoot.isValidHex(primaryField.text) ? "#80FFFFFF" : "#EF4444"
            }

            QQC2.TextField {
                id: primaryField
                text: configRoot.cfg_customPrimaryColor
                placeholderText: "#E879F9"
                maximumLength: 7
                onTextEdited: configRoot.cfg_customPrimaryColor = text
            }

            QQC2.Label {
                visible: !configRoot.isValidHex(primaryField.text)
                text: "Use #RRGGBB (fallback active)"
                color: "#F87171"
                font.pixelSize: 11
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Outer Aura Hex:"
            visible: configRoot.cfg_colorPreset === "custom"
            spacing: 8

            Rectangle {
                width: 22; height: 22; radius: 5
                color: configRoot.isValidHex(auraField.text) ? auraField.text : "#9333EA"
                border.width: 1
                border.color: configRoot.isValidHex(auraField.text) ? "#80FFFFFF" : "#EF4444"
            }

            QQC2.TextField {
                id: auraField
                text: configRoot.cfg_customAuraColor
                placeholderText: "#9333EA"
                maximumLength: 7
                onTextEdited: configRoot.cfg_customAuraColor = text
            }

            QQC2.Label {
                visible: !configRoot.isValidHex(auraField.text)
                text: "Use #RRGGBB (fallback active)"
                color: "#F87171"
                font.pixelSize: 11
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
                Layout.minimumWidth: 48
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
                Layout.minimumWidth: 48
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
                Layout.minimumWidth: 48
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

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Maintenance"
        }

        QQC2.Button {
            text: "Reset to Defaults"
            icon.name: "edit-undo"
            onClicked: configRoot.resetToDefaults()
        }
    }
}
