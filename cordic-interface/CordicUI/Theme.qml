pragma Singleton
import QtQuick

// Shared design tokens for CordicUI (precision slate benchtop instrument palette).
QtObject {
    // === SURFACES ===
    readonly property color bg: "#0F141B"
    readonly property color surface: "#161D27"
    readonly property color surfaceRaised: "#1E2735"
    readonly property color surfaceHover: "#263244"
    readonly property color surfacePressed: "#141B25"
    readonly property color insetBg: "#111721"
    readonly property color terminalBg: "#0B0F15"
    readonly property color popupBg: "#1A2230"

    // === BORDERS ===
    readonly property color border: "#273345"
    readonly property color borderStrong: "#3A4B65"
    readonly property color borderSubtle: "#1E2837"

    // === TEXT ===
    readonly property color textPrimary: "#E8EEF7"
    readonly property color textSecondary: "#9FB0C7"
    readonly property color textMuted: "#7E91AA"
    readonly property color textDisabled: "#546378"
    readonly property color textOnAccent: "#07131E"

    // === ACCENT & SEMANTIC ===
    readonly property color accent: "#38BDF8"
    readonly property color accentHover: "#5ECAF9"
    readonly property color accentPressed: "#1AA8E5"
    readonly property color accentBg: "#132939"
    readonly property color accentBorder: "#245778"

    readonly property color success: "#34D399"
    readonly property color successBg: "#0F2B24"
    readonly property color successBorder: "#1D5B4B"

    readonly property color warning: "#FBBF24"
    readonly property color warningBg: "#2B2212"
    readonly property color warningBorder: "#5E481A"

    readonly property color danger: "#F87171"
    readonly property color dangerBg: "#2D161B"
    readonly property color dangerBorder: "#652A34"

    readonly property color seriesFloat: "#38BDF8"
    readonly property color seriesFixed: "#34D399"
    readonly property color seriesWorst: "#C084FC"

    // === TYPOGRAPHY ===
    readonly property string fontSans: "Segoe UI"
    readonly property string fontMono: "Consolas"

    readonly property int sizeXs: 11
    readonly property int sizeSm: 12
    readonly property int sizeMd: 13
    readonly property int sizeLg: 15
    readonly property int sizeValue: 20

    // === METRICS ===
    readonly property int radiusSm: 5
    readonly property int radiusMd: 8
    readonly property int radiusPill: 999
    readonly property int controlHeight: 32
    readonly property int controlHeightCompact: 26
}
