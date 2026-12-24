import QtQuick
import Quickshell
import Quickshell.Io
import qs.components.misc
import qs.modules.yesko.components

Scope {
    CustomShortcut {
        name: "animeEnglish"
        description: "Show or hide Anime English overlay"
        onPressed: AnimeEnglish.hotkeyPressed()
    }

    AnimeEnglishOverlayHost {
        backend: WindowFactory.backend
    }



    CustomShortcut {
        name: "yesko"
        description: "Toggle YESKO Control Center"
        onPressed: WindowFactory.toggle()
    }

    IpcHandler {
        target: "yesko"
        function toggle(): void { WindowFactory.toggle(); }
        function open(): void { WindowFactory.open(); }
        function close(): void { WindowFactory.close(); }
        function isOpen(): string { return WindowFactory.isOpen ? "1" : "0"; }
        function runtimePages(): string {
            return JSON.stringify(PageRegistry.pages.map(page => page.id));
        }
        function page(index: string): void { WindowFactory.openPage(Number(index)); }
    }
}
