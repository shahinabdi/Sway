pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Pending upgrades, counted once for every output's bar: checkupdates
// (pacman-contrib: a root-free sync into a private database) plus the AUR
// helper's -Qua when there is one, hourly and on `qs ipc call updates
// check` (the upgrade terminal calls it when pacman finishes).
Singleton {
    id: root

    property int count: 0
    function check() { proc.running = true }

    Process {
        id: proc
        command: ["sh", "-c",
            "{ checkupdates; if command -v paru >/dev/null; then paru -Qua; elif command -v yay >/dev/null; then yay -Qua; fi; } 2>/dev/null | grep -c ."]
        stdout: StdioCollector {
            onStreamFinished: root.count = parseInt(text.trim()) || 0
        }
    }
    Timer {
        interval: 3600 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }
    Connections {
        target: BarIpc
        function onCall(target, fn, arg) {
            if (target === "updates" && fn === "check") root.check()
        }
    }
}
