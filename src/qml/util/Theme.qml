pragma Singleton

import QtQuick

/* Fork: the one place for the Library, list, series, manga and end-of-episode
 * look (UI refresh brief, Dec 2026). Screens use these instead of their own
 * hex codes. Calm dark layers, one red accent for the main action, current
 * progress and the active state; green = done, amber = warning. */
QtObject {
    /* Background layers */
    readonly property color bg: "#0e0e10"
    readonly property color surface: "#17171a"
    readonly property color raised: "#1f1f23"
    readonly property color raisedHover: "#26262b"
    /* 1 px card border, white at 6% */
    readonly property color border: "#0fffffff"
    readonly property color borderStrong: "#1fffffff"

    /* One accent */
    readonly property color accent: "#e50914"
    readonly property color accentHover: "#f6121d"
    readonly property color accentPressed: "#b8070f"

    /* Status only */
    readonly property color success: "#46d369"
    readonly property color warning: "#ef9f27"
    readonly property color danger: "#e5383b"

    /* Text */
    readonly property color text: "#f2f2f3"
    readonly property color text2: "#a1a1aa"
    readonly property color text3: "#71717a"
    /* Dark text on the white primary button */
    readonly property color textOnLight: "#111113"

    /* Type: Inter, kana and kanji fall back to Noto Sans JP (main.cpp) */
    readonly property string font: "Inter"
    readonly property int pageTitle: 26
    readonly property int sectionTitle: 20
    readonly property int rowTitle: 15
    readonly property int meta: 13
    readonly property int caption: 12

    /* Spacing: 4/8/12/16/24/32 (+40 page margin, the user's choice) */
    readonly property int s1: 4
    readonly property int s2: 8
    readonly property int s3: 12
    readonly property int s4: 16
    readonly property int s5: 24
    readonly property int s6: 32
    readonly property int pageMargin: 40

    /* Corners; pills use height / 2 */
    readonly property int radiusCard: 12
    readonly property int radiusButton: 8
    readonly property int radiusDialog: 16

    /* Motion: 120-180 ms ease-out, nothing bouncy */
    readonly property int fast: 120
    readonly property int normal: 160
    readonly property int easing: Easing.OutCubic

    /* Known % colour, same thresholds as the pause screen pill */
    function knownColor(pct) {
        return pct >= 85 ? success : pct >= 75 ? warning : danger;
    }
}
