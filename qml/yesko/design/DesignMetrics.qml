pragma Singleton

import QtQuick

QtObject {
    id: root

    // Design canvas.
    readonly property int minimumWindowWidth: 1024
    readonly property int minimumWindowHeight: 680
    readonly property int baseWidth: 1360
    readonly property int baseHeight: 840
    readonly property int maximumWindowWidth: 1680
    readonly property int maximumWindowHeight: 980
    readonly property int maximumContentWidth: 1240

    // Breakpoints.
    readonly property int compactWindowWidth: 1180
    readonly property int compactContentWidth: 880
    readonly property int wideWindowWidth: 1536

    // Shell.
    readonly property int sidebarMinimumWidth: 220
    readonly property int sidebarPreferredWidth: 248
    readonly property int sidebarMaximumWidth: 280
    readonly property int sidebarRailWidth: 80
    readonly property int headerMinimumHeight: 56
    readonly property int headerPreferredHeight: 64
    readonly property int headerMaximumHeight: 72
    readonly property int pageHorizontalMinimum: 20
    readonly property int pageHorizontalPreferred: 32
    readonly property int pageHorizontalMaximum: 40
    readonly property int pageTopMinimum: 16
    readonly property int pageTopPreferred: 24
    readonly property int pageTopMaximum: 32
    readonly property int pageBottomMinimum: 28
    readonly property int pageBottomPreferred: 40
    readonly property int gridGapMinimum: 16
    readonly property int gridGapPreferred: 20
    readonly property int gridGapMaximum: 24
    readonly property int gridColumns: 12

    // Spacing scale.
    readonly property int space2: 2
    readonly property int space4: 4
    readonly property int space6: 6
    readonly property int space8: 8
    readonly property int space12: 12
    readonly property int space16: 16
    readonly property int space20: 20
    readonly property int space24: 24
    readonly property int space32: 32
    readonly property int space40: 40
    readonly property int space48: 48

    // Corner radii.
    readonly property int radiusSmall: 10
    readonly property int radiusControl: 14
    readonly property int radiusInput: 14
    readonly property int radiusSmallCard: 18
    readonly property int radiusMainPanel: 24
    readonly property int radiusHeroStage: 28

    // Typography pixels / line heights.
    readonly property int heroTextMinimum: 40
    readonly property int heroTextPreferred: 48
    readonly property int heroTextMaximum: 56
    readonly property int heroLineHeight: 52
    readonly property int pageTitleText: 28
    readonly property int pageTitleLineHeight: 34
    readonly property int cardTitleText: 18
    readonly property int cardTitleLineHeight: 24
    readonly property int sectionTitleText: 16
    readonly property int sectionTitleLineHeight: 22
    readonly property int bodyText: 14
    readonly property int bodyLineHeight: 20
    readonly property int secondaryText: 13
    readonly property int secondaryLineHeight: 18
    readonly property int labelText: 12
    readonly property int labelLineHeight: 16
    readonly property int technicalText: 11
    readonly property int technicalLineHeight: 15

    // Icons and interaction targets.
    readonly property int iconInline: 18
    readonly property int iconControl: 22
    readonly property int iconSidebar: 24
    readonly property int iconMode: 28
    readonly property int iconHeroNode: 30
    readonly property int iconLargeMinimum: 48
    readonly property int iconLargeMaximum: 64
    readonly property int targetMinimum: 40
    readonly property int targetPreferred: 44

    // 2.5D depth levels.
    readonly property int depthCardOffsetY: 6
    readonly property int depthCardBlur: 18
    readonly property int depthHeroOffsetY: 14
    readonly property int depthHeroBlur: 32
    readonly property int depthFloatingOffsetY: 20
    readonly property int depthFloatingBlur: 48
    readonly property int hoverLiftMaximum: 2

    function clamp(value: real, minimum: real, maximum: real): real {
        return Math.max(minimum, Math.min(maximum, value));
    }

    function scaleFor(windowWidth: real, windowHeight: real): real {
        return clamp(Math.min(windowWidth / baseWidth, windowHeight / baseHeight), 0.86, 1.14);
    }

    function isCompact(windowWidth: real, contentWidth: real): bool {
        return windowWidth < compactWindowWidth || contentWidth < compactContentWidth;
    }

    function isWide(windowWidth: real): bool {
        return windowWidth >= wideWindowWidth;
    }

    function breakpointFor(windowWidth: real, contentWidth: real): string {
        if (isCompact(windowWidth, contentWidth))
            return "compact";
        return isWide(windowWidth) ? "wide" : "preferred";
    }

    function sidebarWidthFor(windowWidth: real, contentWidth: real): real {
        if (isCompact(windowWidth, contentWidth))
            return sidebarRailWidth;
        return clamp(Math.round(windowWidth * 0.182), sidebarMinimumWidth, sidebarMaximumWidth);
    }

    function responsiveValue(minimum: real, preferred: real, maximum: real,
                             windowWidth: real, windowHeight: real): real {
        const designScale = scaleFor(windowWidth, windowHeight);
        return clamp(preferred * designScale, minimum, maximum);
    }

    function pageHorizontalPaddingFor(windowWidth: real): int {
        if (windowWidth < compactWindowWidth)
            return pageHorizontalMinimum;
        return isWide(windowWidth) ? pageHorizontalMaximum : pageHorizontalPreferred;
    }

    function pageTopPaddingFor(windowWidth: real): int {
        if (windowWidth < compactWindowWidth)
            return pageTopMinimum;
        return isWide(windowWidth) ? pageTopMaximum : pageTopPreferred;
    }

    function pageBottomPaddingFor(windowWidth: real): int {
        return windowWidth < compactWindowWidth ? pageBottomMinimum : pageBottomPreferred;
    }

    function gridGapFor(windowWidth: real): int {
        if (windowWidth < compactWindowWidth)
            return gridGapMinimum;
        return isWide(windowWidth) ? gridGapMaximum : gridGapPreferred;
    }

    function pillRadius(height: real): real {
        return height / 2;
    }
}
