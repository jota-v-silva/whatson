import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Shows a music icon while cliamp is running. Left click records ~12 s of the
// speakers and identifies the song (whatson identify); right click shows the
// last ten; middle click turns identify's notifications on or off. The icon
// dims while it is listening.
BarWidget {
  id: root
  moduleName: "jota-silva.whatson"

  readonly property string whatson: Quickshell.env("HOME") + "/.local/bin/whatson"

  property bool playerRunning: false
  property bool listening: false
  property string lastSong: ""
  property bool notificationsOn: true

  // Song titles come from the network: keep them short and markup-free before
  // they reach the bar's tooltip.
  function plain(value) {
    return String(value || "").replace(/[<>&]/g, "").slice(0, 200)
  }

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  visible: playerRunning
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰝚"
    dimmed: root.listening
    tooltipText: (root.listening ? strings.t("tooltip.listening")
                  : root.lastSong !== "" ? strings.t("tooltip.last").arg(root.lastSong)
                  : strings.t("tooltip.idle"))
                 + "\n" + (root.notificationsOn ? strings.t("tooltip.notifyOn") : strings.t("tooltip.notifyOff"))
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        historyProc.running = true
      } else if (mouseButton === Qt.MiddleButton) {
        if (!toggleProc.running) {
          root.notificationsOn = !root.notificationsOn
          toggleProc.running = true
        }
      } else if (!identifyProc.running) {
        root.listening = true
        identifyProc.running = true
      }
    }
  }

  Process {
    id: statusProc
    command: [root.whatson, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        let s
        try { s = JSON.parse(text || "{}") } catch (e) { return }
        root.playerRunning = s.player === true
        root.listening = identifyProc.running || s["class"] === "listening"
        root.lastSong = root.plain(s.last)
        if (!toggleProc.running) root.notificationsOn = s.notify !== false
      }
    }
  }

  Process {
    id: identifyProc
    command: [root.whatson, "identify"]
    onRunningChanged: if (!running) root.refresh()
  }

  Process {
    id: toggleProc
    command: [root.whatson, "notifications", "toggle"]
    onRunningChanged: if (!running) root.refresh()
  }

  Process {
    id: historyProc
    command: [root.whatson, "history"]
  }

  // Same cadence as a Waybar interval of 5; a click refreshes at once.
  Timer {
    interval: 5000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }
}
