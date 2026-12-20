const assert = require("node:assert/strict")
const Model = require("../TodoModel.js")

const now = new Date(2026, 11, 19, 12, 0, 0).getTime()
const hour = 3600000
const day = 24 * hour

// --- validation and normalization -----------------------------------------
assert.equal(Model.sanitizeTitle("  a\n  b  "), "a b")
assert.equal(Model.sanitizeTitle("x".repeat(500)).length, Model.MAX_TITLE)
assert.equal(Model.sanitizeId("t1;<script>"), "t1script")
assert.equal(Model.normalizeTodo({ id: "a", title: "   " }, now), null)
assert.equal(Model.normalizeTodo({ id: "a", title: "x" }, now).kind, "task")

const goal = Model.normalizeTodo({
  id: "g1", title: "Learn piano", kind: "goal",
  preferredAt: 123, deadlineAt: 456, remindedFor: 789
}, now)
assert.equal(goal.kind, "goal")
assert.equal(goal.preferredAt, null)
assert.equal(goal.deadlineAt, null)
assert.equal(goal.remindedFor, null)

const parsed = Model.parseStore(JSON.stringify({
  version: 1,
  todos: [
    { id: "a", title: "Valid", preferredAt: now, deadlineAt: now + day },
    { id: "a", title: "Duplicate id" },
    { id: "../bad", title: "Sanitized id" },
    { id: "c", title: "" }
  ]
}), now)
assert.equal(parsed.ok, true)
assert.equal(parsed.todos.length, 2)
assert.equal(parsed.todos[1].id, "bad")

assert.equal(Model.parseStore("{not json", now).ok, false)
assert.equal(Model.parseStore("[]", now).ok, true)
assert.equal(Model.parseStore("", now).todos.length, 0)

const many = []
for (let i = 0; i < Model.MAX_TODOS + 20; i++) many.push({ id: "id" + i, title: "Task " + i })
assert.equal(Model.parseStore(JSON.stringify(many), now).todos.length, Model.MAX_TODOS)

// --- status colors ---------------------------------------------------------
const task = { id: "t", title: "T", kind: "task", preferredAt: now + hour, deadlineAt: now + 2 * hour, completed: false }
assert.equal(Model.status(task, now), "upcoming")
assert.equal(Model.status(task, now + hour), "due")
assert.equal(Model.status(task, now + 2 * hour), "overdue")
assert.equal(Model.status({ ...task, completed: true }, now + 3 * hour), "completed")
assert.equal(Model.status(goal, now + 100 * day), "goal")

// Deadline beats preferred when both passed.
const tight = { id: "t2", title: "T2", kind: "task", preferredAt: now - day, deadlineAt: now - hour, completed: false }
assert.equal(Model.status(tight, now), "overdue")

// Preferred time passed but deadline still ahead -> yellow ("due").
const yellow = { id: "t3", title: "T3", kind: "task", preferredAt: now - hour, deadlineAt: now + hour, completed: false }
assert.equal(Model.status(yellow, now), "due")

// --- reminders -------------------------------------------------------------
const remind = { id: "r", title: "Remind", kind: "task", preferredAt: now + hour, deadlineAt: null, completed: false, remindedFor: null }
assert.equal(Model.needsReminder(remind, now), false)
assert.equal(Model.needsReminder(remind, now + hour), true)
assert.equal(Model.needsReminder({ ...remind, remindedFor: remind.preferredAt }, now + hour), false)
// A new preferred time reminds again.
assert.equal(Model.needsReminder({ ...remind, remindedFor: remind.preferredAt, preferredAt: now + 2 * hour }, now + 2 * hour), true)
assert.equal(Model.needsReminder({ ...remind, completed: true }, now + hour), false)
assert.equal(Model.needsReminder({ ...remind, kind: "goal" }, now + hour), false)
assert.equal(Model.needsReminder({ ...remind, preferredAt: null }, now + hour), false)

// --- sorting ---------------------------------------------------------------
const list = [
  { id: "done", title: "Done", kind: "task", preferredAt: now - 9 * hour, deadlineAt: null, completed: true, completedAt: now - hour, createdAt: now - 5 * day },
  { id: "goal", title: "Goal", kind: "goal", preferredAt: null, deadlineAt: null, completed: false, createdAt: now - 4 * day },
  { id: "later", title: "Later", kind: "task", preferredAt: now + 5 * hour, deadlineAt: null, completed: false, createdAt: now - 3 * day },
  { id: "soon", title: "Soon", kind: "task", preferredAt: now + hour, deadlineAt: null, completed: false, createdAt: now - 2 * day },
  { id: "due", title: "Due", kind: "task", preferredAt: now - hour, deadlineAt: now + hour, completed: false, createdAt: now - day },
  { id: "late", title: "Late", kind: "task", preferredAt: now - 3 * hour, deadlineAt: now - hour, completed: false, createdAt: now }
]
assert.deepEqual(Model.sortTodos(list, now).map(t => t.id), ["late", "due", "soon", "later", "goal", "done"])

// --- date/time inputs ------------------------------------------------------
assert.deepEqual(Model.parseDateInput("2026-12-21"), { year: 2026, month: 11, day: 21 })
assert.equal(Model.parseDateInput("2026-02-30"), null)
assert.equal(Model.parseDateInput("21-12-2026"), null)
assert.deepEqual(Model.parseTimeInput("9:05"), { hour: 9, minute: 5 })
assert.equal(Model.parseTimeInput("24:00"), null)
assert.equal(Model.parseTimeInput("09:60"), null)

assert.equal(Model.combineDateTime("", "").ms, null)
assert.equal(Model.combineDateTime("", "").error, "")
assert.equal(Model.combineDateTime("", "09:00").error, "dateRequired")
assert.equal(Model.combineDateTime("bad", "").error, "invalidDate")
assert.equal(Model.combineDateTime("2026-12-21", "nope").error, "invalidTime")
assert.equal(Model.combineDateTime("2026-12-21", "").ms, new Date(2026, 11, 21, 0, 0).getTime())
assert.equal(Model.combineDateTime("2026-12-21", "", 9, 0).ms, new Date(2026, 11, 21, 9, 0).getTime())
assert.equal(Model.combineDateTime("2026-12-21", "", 23, 59).ms, new Date(2026, 11, 21, 23, 59).getTime())
assert.equal(Model.combineDateTime("2026-12-21", "14:30").ms, new Date(2026, 11, 21, 14, 30).getTime())

// --- calendar --------------------------------------------------------------
assert.equal(Model.dayKey(new Date(2026, 11, 19, 23, 59).getTime()), "2026-12-19")
const grid = Model.monthGrid(2026, 11, now)
assert.equal(grid.length, 42)
assert.equal(grid[0].day, 30) // Monday 30 November 2026
assert.equal(grid[0].inMonth, false)
assert.equal(grid.filter(c => c.isToday).length, 1)
assert.equal(grid.find(c => c.isToday).key, "2026-12-19")
assert.equal(Model.monthGrid(2026, 1, now).length, 42) // February

const dayA = new Date(2026, 11, 21, 9, 0).getTime()
const dayB = new Date(2026, 11, 22, 23, 59).getTime()
const calendarTodos = [
  { id: "a", title: "A", kind: "task", preferredAt: dayA, deadlineAt: dayB, completed: false },
  { id: "b", title: "B", kind: "task", preferredAt: dayA, deadlineAt: null, completed: true, completedAt: now },
  { id: "g", title: "Goal", kind: "goal", preferredAt: null, deadlineAt: null, completed: false }
]
assert.equal(Model.todoOnDay(calendarTodos[0], "2026-12-21"), true)
assert.equal(Model.todoOnDay(calendarTodos[0], "2026-12-22"), true)
assert.equal(Model.todoOnDay(calendarTodos[0], "2026-12-23"), false)
assert.equal(Model.todoOnDay(calendarTodos[2], "2026-12-21"), false)
const markers = Model.dayMarkers(calendarTodos, "2026-12-21", now)
assert.deepEqual(markers.map(m => m.status), ["upcoming", "completed"])
assert.deepEqual(Model.dayMarkers(calendarTodos, "2026-12-22", now).map(m => m.status), ["upcoming"])
// Once the deadline passes, that day's marker turns red.
assert.deepEqual(Model.dayMarkers(calendarTodos, "2026-12-22", dayB + 1000).map(m => m.status), ["overdue"])

const map = Model.dayMarkerMap(calendarTodos, now)
assert.deepEqual(map["2026-12-21"], ["upcoming", "completed"])
assert.deepEqual(map["2026-12-22"], ["upcoming"])
assert.equal(map["2026-12-23"], undefined)

const parts = Model.partitionTodos(calendarTodos, now, "2026-12-21")
assert.deepEqual(parts.tasks.map(t => t.id), ["a", "b"])
assert.deepEqual(parts.goals.map(t => t.id), ["g"])

const counts = Model.countByStatus(calendarTodos, now)
assert.equal(counts.total, 3)
assert.equal(counts.completed, 1)
assert.equal(counts.pending, 2)

// --- templates -------------------------------------------------------------
assert.equal(Model.formatTemplate("%1 — preferred time %2", ["50% done %2", "Mon"]), "50% done %2 — preferred time Mon")
assert.equal(Model.formatTemplate("no holes", ["x"]), "no holes")

console.log("test_todo_model: all assertions passed")
