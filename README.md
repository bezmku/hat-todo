# Todo Reminder

A floating, draggable todo card for the Omarchy shell, with the same look and
feel as `hat.media`. It appears on the current workspace while no window is
active and hides as soon as a window takes focus.

## What it does

- **Tasks** have a preferred time and a deadline, both optional:
  - completed tasks turn green,
  - tasks past their preferred time turn yellow,
  - tasks past their deadline turn red,
  - upcoming tasks use the theme accent.
- **Reminders:** when a preferred time is reached and the task is still open,
  the plugin sends a desktop notification. It reminds once per preferred time.
- **Goals:** a task can be a lifelong goal with no dates. Goals are marked
  achieved or not, and never turn yellow or red.
- **Add form:** hidden by default. Tap the big `+` button to open the task title
  field, kind switch, and date/time buttons. Tap it again or Cancel to close.
- **Date and time pickers:** click a date or time button to open a picker. Pick
  the date from a month grid and set the hour and minute with `−` and `+`
  buttons (minutes step by 5). No date or time typing is needed.
- **Separate lists:** Tasks and Goals have their own tabs, so they never mix.
- **Calendar:** a month grid marks every day that has a task with colored dots
  (red, yellow, accent, or green for completed). Click a day to see only its
  tasks and to fill the preferred date. Use the month arrows or Today.
- **Drag:** grab the header to move the card. The position persists. Double-click
  the header to reset it.
- **Persistence:** tasks live in `~/.local/state/omarchy/hat.todo/todos.json`;
  position and visibility live in `ui-state.json`.

## Form defaults

- The form starts with today's date, preferred time 09:00, deadline 23:59.
- Pick any date or time with the picker.
- Preferred time must not be after the deadline.

## Install

The plugin folder is this directory. Copy it to the plugins directory and
enable the service in `~/.config/omarchy/shell.json`:

```sh
cp -r . ~/.config/omarchy/plugins/hat.todo
omarchy plugin validate ~/.config/omarchy/plugins/hat.todo
```

Add `{ "id": "hat.todo" }` to the `plugins` array in
`~/.config/omarchy/shell.json`, then run `omarchy-restart-shell`.

The optional bar widget shows the pending count. Put it on the bar with:

```sh
omarchy bar put hat.todo --section right
```

## IPC

```sh
omarchy-shell todo status
omarchy-shell todo list
omarchy-shell todo add '{"title":"Call Sam","preferredAt":"2026-12-21T09:00"}'
omarchy-shell todo complete <id>
omarchy-shell todo remove <id>
omarchy-shell todo show
omarchy-shell todo hide
omarchy-shell todo toggle
omarchy-shell todo resetPosition
omarchy-shell todo clearCompleted
```

`add` accepts `title`, `kind` (`task` or `goal`), and either epoch
milliseconds or ISO date strings for `preferredAt` and `deadlineAt`.

## Development

```sh
node tests/test_todo_model.js
omarchy agent look plugin ~/.config/omarchy/plugins/hat.todo
```

## License

MIT
