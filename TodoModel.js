// Pure helpers for the hat.todo plugin: validation, status, reminders,
// sorting, date parsing, and the calendar grid. Shared by Service.qml,
// CardView.qml, and the Node tests.

var MAX_TODOS = 200
var MAX_TITLE = 200
var MAX_ID = 64
var MIN_YEAR = 1970
var MAX_YEAR = 2200
var DAY_MS = 86400000

var STATUS_RANK = {
  overdue: 0,
  due: 1,
  upcoming: 2,
  goal: 3,
  completed: 4
}

function clampInt(value, min, max, fallback) {
  var n = Number(value)
  if (!Number.isFinite(n)) return fallback
  n = Math.round(n)
  return Math.max(min, Math.min(max, n))
}

function toMs(value) {
  if (typeof value === "number") {
    return Number.isFinite(value) && value >= 0 && value <= DAY_MS * 365 * (MAX_YEAR - 1969)
      ? Math.round(value) : null
  }
  if (typeof value === "string" && value.trim() !== "") {
    var text = value.trim()
    var n = Number(text)
    if (Number.isFinite(n) && n >= 0 && n <= DAY_MS * 365 * (MAX_YEAR - 1969)) return Math.round(n)
    var parsed = Date.parse(text)
    if (Number.isFinite(parsed) && parsed >= 0) return Math.round(parsed)
  }
  return null
}

function sanitizeId(value) {
  return String(value == null ? "" : value).replace(/[^A-Za-z0-9_-]/g, "").slice(0, MAX_ID)
}

function sanitizeTitle(value) {
  return String(value == null ? "" : value).replace(/\s+/g, " ").replace(/^ +| +$/g, "").slice(0, MAX_TITLE)
}

function normalizeTodo(raw, nowMs) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null
  var title = sanitizeTitle(raw.title)
  if (!title) return null
  var id = sanitizeId(raw.id)
  if (!id) return null
  var kind = raw.kind === "goal" ? "goal" : "task"
  var preferredAt = kind === "goal" ? null : toMs(raw.preferredAt)
  var deadlineAt = kind === "goal" ? null : toMs(raw.deadlineAt)
  var completed = raw.completed === true
  var now = typeof nowMs === "number" && Number.isFinite(nowMs) ? Math.round(nowMs) : Date.now()
  var createdAt = toMs(raw.createdAt)
  if (createdAt === null) createdAt = now
  var completedAt = completed ? toMs(raw.completedAt) : null
  var remindedFor = kind === "goal" ? null : toMs(raw.remindedFor)
  return {
    id: id,
    title: title,
    kind: kind,
    preferredAt: preferredAt,
    deadlineAt: deadlineAt,
    completed: completed,
    completedAt: completedAt,
    createdAt: createdAt,
    remindedFor: remindedFor
  }
}

function parseStore(raw, nowMs) {
  var text = String(raw == null ? "" : raw).trim()
  if (!text) return { todos: [], ok: true }
  try {
    var data = JSON.parse(text)
    var list = Array.isArray(data) ? data : (data && Array.isArray(data.todos) ? data.todos : null)
    if (!list) return { todos: [], ok: false }
    var out = []
    var seen = {}
    for (var i = 0; i < list.length && out.length < MAX_TODOS; i++) {
      var todo = normalizeTodo(list[i], nowMs)
      if (!todo || seen[todo.id]) continue
      seen[todo.id] = true
      out.push(todo)
    }
    return { todos: out, ok: true }
  } catch (e) {
    return { todos: [], ok: false }
  }
}

function serializeStore(todos) {
  return JSON.stringify({ version: 1, todos: Array.isArray(todos) ? todos : [] })
}

// completed -> green, overdue deadline -> red, reached preferred time -> yellow,
// upcoming -> normal, lifelong goals -> goal.
function status(todo, nowMs) {
  if (!todo) return "upcoming"
  if (todo.completed) return "completed"
  if (todo.kind === "goal") return "goal"
  var now = Number(nowMs)
  if (!Number.isFinite(now)) return "upcoming"
  if (todo.deadlineAt !== null && now >= todo.deadlineAt) return "overdue"
  if (todo.preferredAt !== null && now >= todo.preferredAt) return "due"
  return "upcoming"
}

function nextDueAt(todo) {
  if (!todo || todo.kind === "goal") return null
  var p = todo.preferredAt === undefined ? null : todo.preferredAt
  var d = todo.deadlineAt === undefined ? null : todo.deadlineAt
  if (p === null) return d
  if (d === null) return p
  return Math.min(p, d)
}

// QML can hand a JS array over as a list-like value, where Array.isArray is
// false; copy any value with a numeric length.
function toList(value) {
  var out = []
  if (!value) return out
  var n = Number(value.length)
  if (!Number.isFinite(n) || n <= 0) return out
  for (var i = 0; i < n; i++) out.push(value[i])
  return out
}

function sortTodos(list, nowMs) {
  var copy = toList(list)
  copy.sort(function(a, b) {
    var sa = status(a, nowMs)
    var sb = status(b, nowMs)
    var ra = STATUS_RANK[sa] === undefined ? 9 : STATUS_RANK[sa]
    var rb = STATUS_RANK[sb] === undefined ? 9 : STATUS_RANK[sb]
    if (ra !== rb) return ra - rb
    if (sa === "completed") return (b.completedAt || 0) - (a.completedAt || 0)
    var ta = nextDueAt(a)
    var tb = nextDueAt(b)
    if (ta !== null && tb !== null && ta !== tb) return ta - tb
    if (ta === null && tb !== null) return 1
    if (ta !== null && tb === null) return -1
    return (a.createdAt || 0) - (b.createdAt || 0)
  })
  return copy
}

// A reminder fires once each time the preferred time is reached while the
// task is not completed. remindedFor stores the preferredAt it fired for.
function needsReminder(todo, nowMs) {
  if (!todo || todo.completed || todo.kind !== "task") return false
  if (todo.preferredAt === null || todo.preferredAt === undefined) return false
  var now = Number(nowMs)
  if (!Number.isFinite(now)) return false
  return now >= todo.preferredAt && todo.remindedFor !== todo.preferredAt
}

function parseDateInput(value) {
  var match = String(value == null ? "" : value).trim().match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/)
  if (!match) return null
  var year = Number(match[1])
  var month = Number(match[2]) - 1
  var day = Number(match[3])
  if (year < MIN_YEAR || year > MAX_YEAR || month < 0 || month > 11 || day < 1 || day > 31) return null
  var probe = new Date(year, month, day)
  if (probe.getFullYear() !== year || probe.getMonth() !== month || probe.getDate() !== day) return null
  return { year: year, month: month, day: day }
}

function parseTimeInput(value) {
  var match = String(value == null ? "" : value).trim().match(/^(\d{1,2}):(\d{2})$/)
  if (!match) return null
  var hour = Number(match[1])
  var minute = Number(match[2])
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null
  return { hour: hour, minute: minute }
}

// Turn form date/time text into local epoch milliseconds.
// Both empty -> { ms: null, error: "" }.
// Date only uses the given default time; time without a date is an error.
function combineDateTime(dateText, timeText, defaultHour, defaultMinute) {
  var date = String(dateText == null ? "" : dateText).trim()
  var time = String(timeText == null ? "" : timeText).trim()
  if (date === "" && time === "") return { ms: null, error: "" }
  if (date === "") return { ms: null, error: "dateRequired" }
  var parsedDate = parseDateInput(date)
  if (!parsedDate) return { ms: null, error: "invalidDate" }
  var hour = Number.isFinite(Number(defaultHour)) ? Math.max(0, Math.min(23, Math.round(Number(defaultHour)))) : 0
  var minute = Number.isFinite(Number(defaultMinute)) ? Math.max(0, Math.min(59, Math.round(Number(defaultMinute)))) : 0
  if (time !== "") {
    var parsedTime = parseTimeInput(time)
    if (!parsedTime) return { ms: null, error: "invalidTime" }
    hour = parsedTime.hour
    minute = parsedTime.minute
  }
  var result = new Date(parsedDate.year, parsedDate.month, parsedDate.day, hour, minute, 0, 0)
  if (result.getFullYear() !== parsedDate.year || result.getMonth() !== parsedDate.month
      || result.getDate() !== parsedDate.day) {
    return { ms: null, error: "invalidDate" }
  }
  var ms = result.getTime()
  if (!Number.isFinite(ms)) return { ms: null, error: "invalidDate" }
  return { ms: ms, error: "" }
}

function pad2(value) {
  return value < 10 ? "0" + value : String(value)
}

function pad4(value) {
  var s = String(value)
  while (s.length < 4) s = "0" + s
  return s
}

function dayKeyFromDate(date) {
  return pad4(date.getFullYear()) + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
}

function dayKey(ms) {
  var n = Number(ms)
  if (!Number.isFinite(n)) return ""
  return dayKeyFromDate(new Date(n))
}

// Six Monday-first weeks covering the month; always 42 cells.
function monthGrid(year, month, todayMs) {
  var y = clampInt(year, MIN_YEAR, MAX_YEAR, 1970)
  var m = clampInt(month, 0, 11, 0)
  var first = new Date(y, m, 1)
  var offset = (first.getDay() + 6) % 7
  var start = new Date(y, m, 1 - offset)
  var todayKey = todayMs === undefined || todayMs === null ? "" : dayKey(todayMs)
  var cells = []
  for (var i = 0; i < 42; i++) {
    var d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i)
    var key = dayKeyFromDate(d)
    cells.push({
      year: d.getFullYear(),
      month: d.getMonth(),
      day: d.getDate(),
      key: key,
      inMonth: d.getFullYear() === y && d.getMonth() === m,
      isToday: key === todayKey
    })
  }
  return cells
}

function todoOnDay(todo, key) {
  if (!todo || !key || todo.kind === "goal") return false
  if (todo.preferredAt !== null && todo.preferredAt !== undefined && dayKey(todo.preferredAt) === key) return true
  if (todo.deadlineAt !== null && todo.deadlineAt !== undefined && dayKey(todo.deadlineAt) === key) return true
  return false
}

function filterByDay(list, key) {
  var out = []
  if (!key) return toList(list)
  var source = toList(list)
  for (var i = 0; i < source.length; i++) {
    if (todoOnDay(source[i], key)) out.push(source[i])
  }
  return out
}

function dayMarkers(todos, key, nowMs) {
  var out = []
  var list = sortTodos(todos, nowMs)
  for (var i = 0; i < list.length; i++) {
    if (!todoOnDay(list[i], key)) continue
    out.push({ id: list[i].id, status: status(list[i], nowMs), completed: !!list[i].completed })
  }
  return out
}

// One pass over todos -> { dayKey: [status, ...] } for the calendar dots.
// Statuses are ranked (overdue first) and deduped so each cell paints ≤3 dots.
function dayMarkerMap(todos, nowMs) {
  var map = {}
  var list = toList(todos)
  for (var i = 0; i < list.length; i++) {
    var t = list[i]
    if (!t || t.kind === "goal") continue
    var st = status(t, nowMs)
    var keys = []
    if (t.preferredAt !== null && t.preferredAt !== undefined) keys.push(dayKey(t.preferredAt))
    if (t.deadlineAt !== null && t.deadlineAt !== undefined) {
      var dk = dayKey(t.deadlineAt)
      if (keys.indexOf(dk) < 0) keys.push(dk)
    }
    for (var k = 0; k < keys.length; k++) {
      var key = keys[k]
      if (!key) continue
      if (!map[key]) map[key] = []
      if (map[key].indexOf(st) < 0) map[key].push(st)
    }
  }
  var rank = { overdue: 0, due: 1, upcoming: 2, goal: 3, completed: 4 }
  for (var day in map) {
    if (!Object.prototype.hasOwnProperty.call(map, day)) continue
    map[day].sort(function(a, b) {
      var ra = rank[a] === undefined ? 9 : rank[a]
      var rb = rank[b] === undefined ? 9 : rank[b]
      return ra - rb
    })
    if (map[day].length > 3) map[day] = map[day].slice(0, 3)
  }
  return map
}

// Sort once, then split into tasks (optionally filtered by day) and goals.
function partitionTodos(list, nowMs, dayKeyFilter) {
  var sorted = sortTodos(list, nowMs)
  var tasks = []
  var goals = []
  for (var i = 0; i < sorted.length; i++) {
    var t = sorted[i]
    if (!t) continue
    if (t.kind === "goal") {
      goals.push(t)
      continue
    }
    if (!dayKeyFilter || todoOnDay(t, dayKeyFilter)) tasks.push(t)
  }
  return { tasks: tasks, goals: goals }
}

function countByStatus(list, nowMs) {
  var out = { pending: 0, completed: 0, overdue: 0, due: 0, total: 0 }
  var source = toList(list)
  for (var i = 0; i < source.length; i++) {
    var t = source[i]
    if (!t) continue
    out.total += 1
    if (t.completed) {
      out.completed += 1
      continue
    }
    out.pending += 1
    var st = status(t, nowMs)
    if (st === "overdue") out.overdue += 1
    else if (st === "due") out.due += 1
  }
  return out
}

// Single-pass %1..%n substitution. Inserted text is never parsed again.
function formatTemplate(template, args) {
  return String(template == null ? "" : template).replace(/%(\d+)/g, function(match, index) {
    var i = Number(index) - 1
    return args && i >= 0 && i < args.length ? String(args[i]) : match
  })
}

if (typeof module === "object" && module.exports) {
  module.exports = {
    MAX_TODOS: MAX_TODOS,
    MAX_TITLE: MAX_TITLE,
    MAX_ID: MAX_ID,
    toMs: toMs,
    sanitizeId: sanitizeId,
    sanitizeTitle: sanitizeTitle,
    normalizeTodo: normalizeTodo,
    parseStore: parseStore,
    serializeStore: serializeStore,
    status: status,
    nextDueAt: nextDueAt,
    sortTodos: sortTodos,
    filterByDay: filterByDay,
    needsReminder: needsReminder,
    parseDateInput: parseDateInput,
    parseTimeInput: parseTimeInput,
    combineDateTime: combineDateTime,
    dayKey: dayKey,
    monthGrid: monthGrid,
    todoOnDay: todoOnDay,
    dayMarkers: dayMarkers,
    dayMarkerMap: dayMarkerMap,
    partitionTodos: partitionTodos,
    countByStatus: countByStatus,
    formatTemplate: formatTemplate
  }
}
