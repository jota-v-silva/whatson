import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What's playing in cliamp, the way the world clock shows the time elsewhere:
// a bar icon whose tooltip names the song, opening a card with the current
// song, the last few, and the history on request.
//
// The songs come from whatson-watch.service (`whatson watch`), which keeps
// $XDG_RUNTIME_DIR/whatson/state.json up to date; this only reads that file.
//
// Bar icon: left click opens the card, right click identifies now, middle
// click turns notifications on or off.
// Card keys: H shows or hides the history, I identifies now, C copies the
// current song, Esc closes. Copy buttons put "Artist - Title" on the
// clipboard, ready to paste into Spotify's search.
Panel {
  id: root
  moduleName: "jota-silva.whatson"
  ipcTarget: "jota-silva.whatson"

  readonly property string whatson: Quickshell.env("HOME") + "/.local/bin/whatson"
  readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/whatson/state.json"

  readonly property int recentCount: 3
  readonly property int historyCount: 20

  property var status: ({})
  property bool showHistory: false
  // The switch flips at once; this holds the new value until the state file
  // has caught up with it.
  property var notifyOverride: null
  property var detectOverride: null

  readonly property bool playerRunning: status.player === true
  readonly property bool listening: status.listening === true || identifyProc.running
  readonly property bool watching: status.watching === true
  readonly property bool notificationsOn: notifyOverride !== null ? notifyOverride : status.notify !== false
  // Automatic detection, paused for a call or a film; identify still works.
  readonly property bool detectionOn: detectOverride !== null ? detectOverride : status.detecting !== false
  readonly property var current: status.current || null
  readonly property bool currentFresh: current !== null && current.fresh === true
  // cliamp's MPRIS player, so a pause stops the equalizer the moment it
  // happens rather than when the state file next changes.
  readonly property var cliampPlayer: {
    var players = Mpris.players ? Mpris.players.values : []
    for (var i = 0; i < players.length; i++) {
      if (String(players[i].dbusName || "").toLowerCase().indexOf("cliamp") !== -1) return players[i]
    }
    return null
  }
  readonly property bool cliampPlaying: cliampPlayer ? cliampPlayer.isPlaying === true : status.playing === true
  // cliamp is playing (not paused or stopped) and the last samples were a
  // song, not talk or ads: the equalizer moves.
  readonly property bool songPlaying: cliampPlaying && detectionOn && status.music === true

  // A few bars bouncing out of step while a song plays, settling into short
  // still bars when it doesn't. It only moves while the card is open, and not
  // at all with animations turned off.
  component Equalizer: Row {
    id: eq
    property bool playing: false
    property color color: Commons.Color.foreground
    property real barWidth: Style.space(3)
    property real maxHeight: Style.space(14)
    readonly property bool animating: playing && Style.duration(100) > 0
    spacing: Style.space(2)
    height: maxHeight

    Repeater {
      // Different rhythms per bar so they never line up.
      model: [ { up: 380, down: 300, peak: 1.0 }, { up: 260, down: 420, peak: 0.7 },
               { up: 450, down: 330, peak: 0.9 }, { up: 310, down: 270, peak: 0.6 } ]

      Item {
        required property var modelData
        width: eq.barWidth
        height: eq.maxHeight

        Rectangle {
          id: bar
          readonly property real rest: 0.25
          property real level: rest
          anchors.bottom: parent.bottom
          width: parent.width
          height: Math.max(2, Math.round(eq.maxHeight * level))
          radius: Style.cornerRadius > 0 ? width / 2 : 0
          color: eq.color
          opacity: eq.playing ? 1 : 0.5

          SequentialAnimation {
            running: eq.animating
            loops: Animation.Infinite
            NumberAnimation { target: bar; property: "level"; to: modelData.peak; duration: modelData.up; easing.type: Easing.Linear }
            NumberAnimation { target: bar; property: "level"; to: 0.2; duration: modelData.down; easing.type: Easing.Linear }
            onRunningChanged: if (!running) settle.restart()
          }
          NumberAnimation {
            id: settle
            target: bar; property: "level"; to: bar.rest
            duration: Style.duration(180); easing.type: Easing.OutCubic
          }
        }
      }
    }
  }
  // History, newest first, without the song that is playing now.
  readonly property var played: {
    var list = Array.isArray(status.recent) ? status.recent : []
    if (current && currentFresh && list.length > 0 && sameSong(list[0], current)) list = list.slice(1)
    return list.slice(0, historyCount)
  }
  readonly property var shownSongs: played.slice(0, showHistory ? historyCount : recentCount)

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // Song names come from the network: plain text everywhere, and nothing
  // markup-shaped or overlong reaches the bar's tooltip.
  function plain(value) {
    return String(value || "").replace(/[<>&]/g, "").slice(0, 200)
  }
  function songText(song) {
    if (!song) return ""
    var artist = plain(song.artist), title = plain(song.title)
    return artist !== "" ? artist + " — " + title : title
  }
  function sameSong(a, b) {
    return String(a.artist).toLowerCase() === String(b.artist).toLowerCase()
        && String(a.title).toLowerCase() === String(b.title).toLowerCase()
  }

  readonly property string hoverText: {
    if (listening && !current) return strings.t("tooltip.listening")
    if (!current) return strings.t("tooltip.none")
    return strings.t(currentFresh ? "tooltip.now" : "tooltip.last").arg(songText(current))
  }

  // "14:05" today, "Mon 14:05" this week, "12 Dec 14:05" before that:
  // 24-hour, like the bar's clock.
  function playedAt(stamp) {
    var m = String(stamp || "").match(/^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/)
    if (!m) return ""
    var when = new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5])
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var now = new Date()
    var days = Math.floor((new Date(now.getFullYear(), now.getMonth(), now.getDate()) -
                           new Date(when.getFullYear(), when.getMonth(), when.getDate())) / 86400000)
    var time = when.toLocaleTimeString(locale, "HH:mm")
    if (days <= 0) return time
    if (days < 7) return when.toLocaleDateString(locale, "ddd") + " " + time
    return when.toLocaleDateString(locale, "d MMM") + " " + time
  }


  // "Artist - Title", for pasting into a music app's search. Handed to wl-copy
  // as its own argument, never through a shell.
  property string copiedKey: ""
  function copySong(song, key) {
    if (!song || !song.title) return
    var artist = String(song.artist || "").trim(), title = String(song.title).trim()
    Quickshell.execDetached(["wl-copy", "--", artist !== "" ? artist + " - " + title : title])
    root.copiedKey = key
    copiedTimer.restart()
  }

  function identify() {
    if (!identifyProc.running) identifyProc.running = true
  }

  function toggleDetection() {
    if (detectToggleProc.running) return
    root.detectOverride = !root.detectionOn
    detectToggleProc.running = true
  }

  function toggleNotifications() {
    if (toggleProc.running) return
    root.notifyOverride = !root.notificationsOn
    toggleProc.running = true
  }

  onOpenedChanged: if (!opened) showHistory = false

  visible: playerRunning || opened
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.status = JSON.parse(text() || "{}") || {} } catch (e) {}
      if (!toggleProc.running) root.notifyOverride = null
      if (!detectToggleProc.running) root.detectOverride = null
    }
    onLoadFailed: root.status = ({})
  }

  // The file is replaced rather than rewritten, which a watch can miss, and
  // "now" turns into "last heard" with time alone. Reading it is cheap.
  Timer {
    interval: 5000
    running: true
    repeat: true
    onTriggered: stateFile.reload()
  }

  Timer {
    id: copiedTimer
    interval: 1500
    onTriggered: root.copiedKey = ""
  }

  Process {
    id: identifyProc
    command: [root.whatson, "identify"]
    onRunningChanged: if (!running) stateFile.reload()
  }

  Process {
    id: detectToggleProc
    command: [root.whatson, "detection", "toggle"]
    onRunningChanged: if (!running) stateFile.reload()
  }

  Process {
    id: toggleProc
    command: [root.whatson, "notifications", "toggle"]
    onRunningChanged: if (!running) stateFile.reload()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.statusSlot
    text: "󰝚"
    dimmed: root.listening
    // The card is the detail view; the tooltip names the song while it's shut.
    tooltipText: root.opened ? "" : root.hoverText
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.identify()
      else if (buttonCode === Qt.MiddleButton) root.toggleNotifications()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(620))

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        var key = String(text).toLowerCase()
        if (key === "h") root.showHistory = !root.showHistory
        else if (key === "i") root.identify()
        else if (key === "c") root.copySong(root.current, "current")
      }

      // Only the song list scrolls: the current song, the history button
      // and the notifications switch stay in view however long the list is.
      Column {
        id: column
        width: parent.width
        spacing: Style.space(8)

        // Room left for the list inside the card, after the fixed parts.
        readonly property real cardMax: Math.min(Style.space(620),
            panel.availableCardHeight > 0 ? panel.availableCardHeight : Style.space(620))
            - panel.verticalContentInset
        readonly property real listMax: Math.max(Style.space(96),
            cardMax - top.implicitHeight - bottom.implicitHeight - spacing * 2)

        Column {
          id: top
          width: parent.width
          spacing: Style.space(12)

            PanelHero {
              id: hero
              width: parent.width
              foreground: root.foreground
              fontFamily: root.fontFamily
              title: root.current ? root.plain(root.current.title) : strings.t("hero.nothing")
              meta: root.current ? root.plain(root.current.artist) : strings.t("hero.nothingMeta")
              detail: root.listening ? "…" : ""
              iconOpacity: root.currentFresh ? 1.0 : 0.5
              iconComponent: Component {
                Text {
                  textFormat: Text.PlainText
                  text: "󰝚"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                }
              }
              trailingControl: Component {
                Row {
                  spacing: Style.space(4)

                  Equalizer {
                    visible: root.current !== null && !root.listening
                    anchors.verticalCenter: parent.verticalCenter
                    playing: root.songPlaying && root.opened
                    color: root.foreground
                    rightPadding: Style.space(6)
                  }

                  PanelActionButton {
                    visible: root.current !== null
                    iconText: root.copiedKey === "current" ? "󰄬" : "󰆏"
                    tooltipText: strings.t(root.copiedKey === "current" ? "copied" : "copy")
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                    onClicked: root.copySong(root.current, "current")
                  }
                  PanelActionButton {
                    iconText: "󰐊"
                    tooltipText: strings.t("identify")
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                    enabled: !root.listening
                    onClicked: root.identify()
                  }
                }
              }
            }

          PanelSeparator { foreground: root.foreground }

            PanelSectionHeader {
              text: strings.t(root.showHistory ? "history.header" : "recent.header")
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Text {
              visible: root.played.length === 0
              width: parent.width
              text: strings.t("recent.empty")
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
            }
        }

        Flickable {
          id: listFlick
          width: parent.width
          height: Math.min(songList.implicitHeight, column.listMax)
          visible: root.shownSongs.length > 0
          contentWidth: width
          contentHeight: songList.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          Column {
            id: songList
            width: listFlick.width - (listFlick.interactive ? Style.space(10) : 0)
            spacing: Style.space(8)

              Repeater {
                model: root.shownSongs

                Item {
                  id: songRow
                  required property var modelData
                  required property int index
                  readonly property string copyKey: "row:" + modelData.time + ":" + modelData.title
                  readonly property bool copied: root.copiedKey === copyKey
                  // The copy button takes the time's place while the row is hovered.
                  readonly property bool showCopy: rowHover.hovered || copied
                  width: parent.width
                  implicitHeight: Math.max(songColumn.implicitHeight, trailing.height)

                  HoverHandler { id: rowHover }

                  Column {
                    id: songColumn
                    anchors.left: parent.left
                    anchors.right: trailing.left
                    anchors.rightMargin: Style.space(10)
                    spacing: Style.space(1)

                    Text {
                      width: parent.width
                      text: root.plain(modelData.title)
                      textFormat: Text.PlainText
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      elide: Text.ElideRight
                    }
                    Text {
                      width: parent.width
                      visible: text !== ""
                      text: root.plain(modelData.artist)
                      textFormat: Text.PlainText
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      elide: Text.ElideRight
                    }
                  }

                  Item {
                    id: trailing
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: Math.max(timeText.implicitWidth, copyButton.width)
                    height: Math.max(timeText.implicitHeight, copyButton.height)

                    PanelActionButton {
                      id: copyButton
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      visible: songRow.showCopy
                      iconText: songRow.copied ? "󰄬" : "󰆏"
                      tooltipText: strings.t(songRow.copied ? "copied" : "copy")
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      onClicked: root.copySong(songRow.modelData, songRow.copyKey)
                    }

                    Column {
                      id: timeText
                      anchors.right: parent.right
                      anchors.top: parent.top
                      visible: !songRow.showCopy
                      spacing: Style.space(1)

                      Text {
                        anchors.right: parent.right
                        text: root.playedAt(modelData.time)
                        textFormat: Text.PlainText
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                      }
                      Text {
                        anchors.right: parent.right
                        visible: (modelData.plays || 1) > 1
                        text: strings.tn("plays", modelData.plays || 1).arg(Commons.I18n.formatNumber(modelData.plays || 1))
                        textFormat: Text.PlainText
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                      }
                    }
                  }
                }
              }
          }
        }

        Column {
          id: bottom
          width: parent.width
          topPadding: Style.space(4)
          spacing: Style.space(12)

            Button {
              visible: root.played.length > root.recentCount
              width: parent.width
              text: strings.t(root.showHistory ? "history.hide" : "history.show")
              fontSize: Style.font.bodySmall
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: root.showHistory = !root.showHistory
            }

          PanelSeparator { foreground: root.foreground }

            Toggle {
              width: parent.width
              label: strings.t("detection.label")
              description: strings.t(root.detectionOn ? "detection.description" : "detection.paused")
              checked: root.detectionOn
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.toggleDetection()
            }

            Toggle {
              width: parent.width
              label: strings.t("notifications.label")
              description: strings.t("notifications.description")
              checked: root.notificationsOn
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.toggleNotifications()
            }

            // Only when something is wrong: the service that finds the songs is down.
            Text {
              visible: !root.watching
              width: parent.width
              text: strings.t("footer.notWatching")
              textFormat: Text.PlainText
              color: root.bar ? root.bar.urgent : Commons.Color.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
        }
      }
    }
  }
}
