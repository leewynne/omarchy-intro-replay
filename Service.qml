import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Replays the current theme background's intro when you come back to the
// desktop: after unlocking, or after dismissing the screensaver. Omarchy plays
// intros only at login and on a background switch.
//
// Neither moment reaches a third-party plugin directly: the plugin API keeps
// the lock screen to itself, and Omarchy's lock never tells logind. So both
// are read from Hyprland:
//  - The screensaver is a layer surface, and Hyprland's event socket says when
//    it closes.
//  - A held session lock shows up as "LOCK" in each monitor's
//    solitaryBlockedBy list, which is how OWE itself tells a locked session.
//    The plugin asks Hyprland's request socket for the monitor list once a
//    second, in process, with no command spawned.
Item {
  id: root

  // Injected by omarchy-shell. Unused: everything here is read from Hyprland.
  property var shell: null

  readonly property string screensaverNamespace: "org.omarchy.screensaver"
  readonly property string scriptPath: decodeURIComponent(String(Qt.resolvedUrl("replay-intro.sh")).replace(/^file:\/\//, ""))
  readonly property string hyprSocket: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/"
    + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock"

  readonly property int lockPollMs: 1000
  // Let the lock screen fade before the intro starts.
  readonly property int unlockDelayMs: 300
  // A guard against one return firing twice, kept short so locking or
  // starting the screensaver again right after an intro still replays it.
  readonly property int cooldownMs: 2000

  // null until the first answer, so a shell that starts locked or unlocked
  // never reads its first state as a change.
  property var locked: null
  // The screensaver closed and is waiting on a fresh lock answer: dismissing it
  // at the lock screen is not a return to the desktop.
  property bool screensaverClosed: false
  property double lastPlayedMs: 0

  function lockAnswered(isLocked) {
    var wasLocked = root.locked
    root.locked = isLocked
    if (wasLocked === null) console.info("intro-replay: watching, session " + (isLocked ? "locked" : "unlocked"))
    else if (wasLocked !== isLocked) console.info("intro-replay: session " + (isLocked ? "locked" : "unlocked"))

    if (wasLocked === true && !isLocked) {
      root.screensaverClosed = false
      playDelay.restart()
      return
    }
    if (root.screensaverClosed) {
      root.screensaverClosed = false
      if (!isLocked) play("screensaver")
    }
  }

  function play(reason) {
    var now = Date.now()
    if (replay.running) {
      console.info("intro-replay: skipped after " + reason + ", an intro is still playing")
      return
    }
    if (now - lastPlayedMs < cooldownMs) {
      console.info("intro-replay: skipped after " + reason + ", one just played")
      return
    }
    lastPlayedMs = now
    console.info("intro-replay: replaying intro after " + reason)
    replay.running = true
  }

  function queryLock() {
    if (monitorQuery.connected) return
    monitorQuery.buffer = ""
    monitorQuery.connected = true
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && String(event.name) === "closelayer" && String(event.data) === root.screensaverNamespace) {
        root.screensaverClosed = true
        root.queryLock()
      }
    }
  }

  Socket {
    id: monitorQuery
    property string buffer: ""
    path: root.hyprSocket
    parser: SplitParser {
      onRead: function(line) { monitorQuery.buffer += line + "\n" }
    }
    onConnectedChanged: {
      if (connected) {
        write("j/monitors")
        flush()
        return
      }
      // Hyprland closes the connection once it has answered. Its last line
      // has no newline, so the parser never hands over the closing bracket
      // and the answer cannot be parsed whole; read each monitor's blocker
      // list out of it instead. No list at all means no usable answer.
      var answer = buffer
      buffer = ""
      var lists = answer.match(/"solitaryBlockedBy"\s*:\s*\[[^\]]*\]/g)
      if (!lists) return
      root.lockAnswered(lists.some(function(list) { return /"LOCK"/.test(list) }))
    }
  }

  Timer {
    interval: root.lockPollMs
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.queryLock()
  }

  Timer {
    id: playDelay
    interval: root.unlockDelayMs
    onTriggered: root.play("unlock")
  }

  Process {
    id: replay
    command: ["bash", root.scriptPath]
  }
}
