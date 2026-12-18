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
//    Once a second the plugin has Quickshell refresh its monitor list and
//    reads that, in process, with no command spawned.
Item {
  id: root

  // Injected by omarchy-shell. Unused: everything here is read from Hyprland.
  property var shell: null

  readonly property string screensaverNamespace: "org.omarchy.screensaver"
  readonly property string scriptPath: decodeURIComponent(String(Qt.resolvedUrl("replay-intro.sh")).replace(/^file:\/\//, ""))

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

  // Asks Hyprland for a fresh monitor list. The answer arrives as a
  // lastIpcObject change on each monitor, below. A raw Socket on Hyprland's
  // request socket would do the same, but Hyprland hangs up after every answer
  // and Quickshell logs each hang-up as a PeerClosedError warning: one line a
  // second in the shell log.
  function queryLock() {
    Hyprland.refreshMonitors()
  }

  // true or false from the latest monitor list, or null when no monitor has
  // reported a blocker list yet, which is no usable answer.
  function lockFromMonitors() {
    var monitors = Hyprland.monitors.values
    var answered = false
    for (var i = 0; i < monitors.length; i++) {
      var info = monitors[i].lastIpcObject
      var blockers = info ? info.solitaryBlockedBy : null
      if (!blockers || blockers.length === undefined) continue
      answered = true
      for (var j = 0; j < blockers.length; j++) {
        if (String(blockers[j]) === "LOCK") return true
      }
    }
    return answered ? false : null
  }

  function readLock() {
    var isLocked = lockFromMonitors()
    if (isLocked !== null) lockAnswered(isLocked)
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

  // Every refresh, whoever asked for it, rewrites each monitor's
  // lastIpcObject. Read the lock once per refresh, after all monitors are in.
  // Only a refresh counts: a monitor that already exists when this attaches
  // does not signal until the next one, so the first answer is a fresh one.
  Instantiator {
    model: Hyprland.monitors
    delegate: Connections {
      required property var modelData
      target: modelData
      function onLastIpcObjectChanged() { Qt.callLater(root.readLock) }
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
