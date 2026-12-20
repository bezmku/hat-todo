import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TodoModel.js" as TodoModel

// Keeps the todo store, reminder timer, floating card, and IPC. It appears on
// the current workspace while no window is active and hides when a window is.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME")
    || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/hat.todo"

  property bool storeReady: false
  property bool todosLoaded: false
  property bool uiLoaded: false

  property var todos: []
  property bool hiddenByUser: false
  property bool cardPositioned: false
  property real cardX: 0
  property real cardY: 0
  property double nowMs: Date.now()

  // Focused-workspace toplevels, not activeToplevel alone: the card's own
  // layer surface can hold keyboard focus on an empty workspace, which keeps
  // activeToplevel null even after the user switches back to a window.
  readonly property bool workspaceHasWindow: {
    var focused = Hyprland.focusedWorkspace
    var toplevels = focused && focused.toplevels ? focused.toplevels.values : null
    if (toplevels && toplevels.length > 0) return true
    return ToplevelManager.activeToplevel !== null
  }
  readonly property bool cardVisible: uiLoaded && !workspaceHasWindow && !hiddenByUser

  readonly property var counts: TodoModel.countByStatus(todos, nowMs)
  readonly property int pendingCount: counts.pending
  readonly property int overdueCount: counts.overdue
  readonly property int completedCount: counts.completed

  // The clock only runs while an unfinished timed task can change state.
  readonly property bool needsClock: {
    for (var i = 0; i < todos.length; i++) {
      var t = todos[i]
      if (t && !t.completed && t.kind === "task" && (t.preferredAt !== null || t.deadlineAt !== null)) return true
    }
    return false
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function newId() {
    var id = ""
    do {
      id = "t" + Date.now().toString(36) + Math.floor(Math.random() * 1679616).toString(36)
      id = TodoModel.sanitizeId(id)
    } while (findTodo(id) !== null)
    return id
  }

  function findTodo(id) {
    var key = TodoModel.sanitizeId(id)
    for (var i = 0; i < todos.length; i++) {
      if (todos[i] && todos[i].id === key) return todos[i]
    }
    return null
  }

  function copyTodo(todo) {
    return {
      id: todo.id,
      title: todo.title,
      kind: todo.kind,
      preferredAt: todo.preferredAt,
      deadlineAt: todo.deadlineAt,
      completed: todo.completed,
      completedAt: todo.completedAt,
      createdAt: todo.createdAt,
      remindedFor: todo.remindedFor
    }
  }

  function addTodo(task) {
    if (!task || typeof task !== "object") return "error.titleRequired"
    var title = TodoModel.sanitizeTitle(task.title)
    if (!title) return "error.titleRequired"
    var kind = task.kind === "goal" ? "goal" : "task"
    var preferredAt = kind === "goal" ? null : TodoModel.toMs(task.preferredAt)
    var deadlineAt = kind === "goal" ? null : TodoModel.toMs(task.deadlineAt)
    if (preferredAt !== null && deadlineAt !== null && preferredAt > deadlineAt) return "error.preferredAfterDeadline"
    if (todos.length >= TodoModel.MAX_TODOS) return "error.tooMany"
    var todo = {
      id: newId(),
      title: title,
      kind: kind,
      preferredAt: preferredAt,
      deadlineAt: deadlineAt,
      completed: false,
      completedAt: null,
      createdAt: Date.now(),
      remindedFor: null
    }
    todos = todos.concat([todo])
    scheduleSaveTodos()
    tick()
    return ""
  }

  function toggleTodo(id) {
    var key = TodoModel.sanitizeId(id)
    if (!key) return false
    var changed = false
    var next = []
    for (var i = 0; i < todos.length; i++) {
      var t = todos[i]
      if (t && t.id === key) {
        var copy = copyTodo(t)
        copy.completed = !copy.completed
        copy.completedAt = copy.completed ? Date.now() : null
        next.push(copy)
        changed = true
      } else {
        next.push(t)
      }
    }
    if (!changed) return false
    todos = next
    scheduleSaveTodos()
    nowMs = Date.now()
    return true
  }

  function deleteTodo(id) {
    var key = TodoModel.sanitizeId(id)
    if (!key) return false
    var next = []
    for (var i = 0; i < todos.length; i++) {
      if (!todos[i] || todos[i].id !== key) next.push(todos[i])
    }
    if (next.length === todos.length) return false
    todos = next
    scheduleSaveTodos()
    return true
  }

  function clearCompleted() {
    var next = []
    for (var i = 0; i < todos.length; i++) {
      if (todos[i] && !todos[i].completed) next.push(todos[i])
    }
    var removed = todos.length - next.length
    if (removed <= 0) return 0
    todos = next
    scheduleSaveTodos()
    return removed
  }

  function formatDateTime(ms) {
    if (ms === null || ms === undefined) return ""
    var date = new Date(Number(ms))
    if (isNaN(date.getTime())) return ""
    return date.toLocaleString(Qt.locale(Commons.I18n.formatLocale), "ddd d MMM, HH:mm")
  }

  function notifyReminder(todo) {
    if (!todo) return
    var title = TodoModel.sanitizeTitle(todo.title)
    var body = TodoModel.formatTemplate(strings.t("notify.body"), [title, formatDateTime(todo.preferredAt)])
    Util.execArgv([
      "omarchy-notification-send",
      "--app-name", "Todo Reminder",
      "-u", "normal",
      "-g", "󰃰",
      strings.t("notify.headline"),
      body
    ])
  }

  function fireDueReminders(now) {
    var changed = false
    var next = []
    for (var i = 0; i < todos.length; i++) {
      var t = todos[i]
      if (t && TodoModel.needsReminder(t, now)) {
        var copy = copyTodo(t)
        copy.remindedFor = t.preferredAt
        next.push(copy)
        notifyReminder(t)
        changed = true
      } else {
        next.push(t)
      }
    }
    if (changed) {
      todos = next
      scheduleSaveTodos()
    }
  }

  function tick() {
    var now = Date.now()
    nowMs = now
    fireDueReminders(now)
  }

  function handleTodosText(raw) {
    if (todosLoaded) return
    todosLoaded = true
    var parsed = TodoModel.parseStore(raw, Date.now())
    if (!parsed.ok) {
      // Keep a copy of an unreadable store before the next save replaces it.
      backupProcess.command = [
        "bash", "-c",
        "cp -f -- \"$1\" \"$2\" >/dev/null 2>&1 || true",
        "hat-todo-backup", root.stateDir + "/todos.json", root.stateDir + "/todos.json.bak"
      ]
      backupProcess.running = true
    }
    todos = parsed.todos
    fireDueReminders(Date.now())
  }

  function loadUiState(raw) {
    if (uiLoaded) return
    uiLoaded = true
    var text = String(raw || "").trim()
    if (!text) return
    try {
      var data = JSON.parse(text)
      if (!data || typeof data !== "object" || Array.isArray(data)) return
      if (typeof data.hiddenByUser === "boolean") hiddenByUser = data.hiddenByUser
      if (typeof data.cardPositioned === "boolean") cardPositioned = data.cardPositioned
      if (Number.isFinite(Number(data.cardX)) && Number(data.cardX) >= 0) cardX = Number(data.cardX)
      if (Number.isFinite(Number(data.cardY)) && Number(data.cardY) >= 0) cardY = Number(data.cardY)
    } catch (e) {
      // Ignore corrupt UI state and use the defaults.
    }
  }

  function flushTodos() {
    if (!storeReady || !todosLoaded) return
    todosFile.setText(TodoModel.serializeStore(todos) + "\n")
  }

  function flushUiState() {
    if (!storeReady || !uiLoaded) return
    uiStateFile.setText(JSON.stringify({
      version: 1,
      hiddenByUser: hiddenByUser,
      cardPositioned: cardPositioned,
      cardX: cardX,
      cardY: cardY
    }) + "\n")
  }

  function scheduleSaveTodos() {
    if (storeReady && todosLoaded) saveTodosTimer.restart()
  }

  function scheduleSaveUiState() {
    if (storeReady && uiLoaded) saveUiStateTimer.restart()
  }

  function setCardPosition(x, y) {
    if (!Number.isFinite(x) || !Number.isFinite(y)) return
    cardPositioned = true
    cardX = Math.max(0, Math.round(x))
    cardY = Math.max(0, Math.round(y))
    scheduleSaveUiState()
  }

  function resetCardPosition() {
    cardPositioned = false
    cardX = 0
    cardY = 0
    scheduleSaveUiState()
  }

  function showWidget() {
    hiddenByUser = false
    scheduleSaveUiState()
  }

  function hideWidget() {
    hiddenByUser = true
    scheduleSaveUiState()
  }

  function toggleWidget() {
    if (hiddenByUser) showWidget()
    else hideWidget()
  }

  function statusJson() {
    return JSON.stringify({
      pending: pendingCount,
      total: todos.length,
      cardVisible: cardVisible,
      workspaceHasWindow: workspaceHasWindow,
      hiddenByUser: hiddenByUser
    })
  }

  Component.onCompleted: {
    nowMs = Date.now()
    storePrepare.running = true
  }

  Component.onDestruction: {
    saveTodosTimer.stop()
    saveUiStateTimer.stop()
    flushTodos()
    flushUiState()
  }

  Process {
    id: storePrepare
    command: ["bash", "-c",
      "umask 077\n" +
      "dir=$1\n" +
      "mkdir -p -- \"$dir\" && chmod 700 -- \"$dir\" || exit 1\n" +
      "for name in todos.json ui-state.json; do\n" +
      "  file=$dir/$name\n" +
      "  if [[ -L $file ]]; then rm -f -- \"$file\"; fi\n" +
      "  if [[ -f $file ]]; then chmod 600 -- \"$file\"; elif [[ ! -e $file ]]; then : >\"$file\"; fi\n" +
      "done\n",
      "hat-todo-state", root.stateDir]
    onExited: function(code) {
      if (code === 0) {
        root.storeReady = true
      } else {
        console.warn("hat.todo: could not prepare state directory: " + root.stateDir)
        root.todosLoaded = true
        root.uiLoaded = true
      }
    }
  }

  Process {
    id: backupProcess
  }

  FileView {
    id: todosFile
    path: root.storeReady ? root.stateDir + "/todos.json" : ""
    atomicWrites: true
    printErrors: false
    onLoaded: root.handleTodosText(text())
    onLoadFailed: root.handleTodosText("")
  }

  FileView {
    id: uiStateFile
    path: root.storeReady ? root.stateDir + "/ui-state.json" : ""
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadUiState(text())
    onLoadFailed: root.loadUiState("")
  }

  Timer {
    id: saveTodosTimer
    interval: 250
    repeat: false
    onTriggered: root.flushTodos()
  }

  Timer {
    id: saveUiStateTimer
    interval: 250
    repeat: false
    onTriggered: root.flushUiState()
  }

  Timer {
    id: clockTimer
    interval: 10000
    repeat: true
    running: root.needsClock
    onTriggered: root.tick()
  }

  onCardVisibleChanged: floating.syncVisibility()

  OverlayWindow {
    id: floating
    shown: windowOpen
    // OnDemand takes keys for the text fields on the empty workspace without
    // holding them when the user switches back to a window.
    shownKeyboardFocus: windowOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.namespace: "hat-todo-floating"
    mask: Region { item: root.cardVisible ? cardView.cardItem : null }

    property bool windowOpen: false
    property bool entered: false

    function syncVisibility() {
      if (root.cardVisible) {
        exitTimer.stop()
        if (!windowOpen) {
          windowOpen = true
          entered = false
        }
        if (contentRevealed && !entered) entranceTimer.restart()
        return
      }
      entranceTimer.stop()
      entered = false
      if (windowOpen && !exitTimer.running) exitTimer.start()
    }

    onContentRevealedChanged: syncVisibility()
    Component.onCompleted: syncVisibility()

    Timer {
      id: entranceTimer
      interval: Style.duration(16)
      onTriggered: if (root.cardVisible && floating.contentRevealed) floating.entered = true
    }

    Timer {
      id: exitTimer
      interval: Style.duration(150)
      onTriggered: if (!root.cardVisible) floating.windowOpen = false
    }

    CardView {
      id: cardView
      anchors.fill: parent
      service: root
      entered: floating.entered
    }
  }

  ShellIpc {
    target: "todo"

    function status(): string {
      return root.statusJson()
    }

    function list(): string {
      return JSON.stringify(root.todos)
    }

    function add(payload: string): string {
      var task = null
      try { task = JSON.parse(String(payload || "")) } catch (e) { task = null }
      if (!task || typeof task !== "object") return "error.badPayload"
      var error = root.addTodo(task)
      return error === "" ? "ok" : error
    }

    function complete(id: string): string {
      return root.toggleTodo(String(id || "")) ? "ok" : "notFound"
    }

    function remove(id: string): string {
      return root.deleteTodo(String(id || "")) ? "ok" : "notFound"
    }

    function clearCompleted(): string {
      return String(root.clearCompleted())
    }

    function show(): string {
      root.showWidget()
      return "shown"
    }

    function hide(): string {
      root.hideWidget()
      return "hidden"
    }

    function toggle(): string {
      root.toggleWidget()
      return root.hiddenByUser ? "hidden" : "shown"
    }

    function resetPosition(): string {
      root.resetCardPosition()
      return "ok"
    }

    function ping(): string {
      return "ok"
    }
  }
}
