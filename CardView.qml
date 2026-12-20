import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TodoModel.js" as TodoModel

// Floating todo card: calendar, add form, pickers, and lists.
// Hosted by the service OverlayWindow (and any preview harness).
Item {
  id: root

  property var service: null
  property bool entered: false
  readonly property alias cardItem: card

  readonly property var todos: service ? service.todos : []
  readonly property double nowMs: service ? service.nowMs : Date.now()
  readonly property color accent: Commons.Color.accent
  readonly property color foreground: Commons.Color.foreground
  readonly property color background: Commons.Color.background
  readonly property color successColor: "#7cc47f"
  readonly property string fontFamily: Style.font.family
  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)

  property string selectedDayKey: ""
  property int viewYear: new Date().getFullYear()
  property int viewMonth: new Date().getMonth()
  property bool formOpen: false
  property string listTab: "task"
  property string draftTitle: ""
  property string draftKind: "task"
  property string draftPreferredDate: TodoModel.dayKey(Date.now())
  property string draftPreferredTime: "09:00"
  property string draftDeadlineDate: TodoModel.dayKey(Date.now())
  property string draftDeadlineTime: "23:59"
  property string formError: ""
  property bool pickerOpen: false
  property string pickerTarget: "preferred"
  property string pickerMode: "date"
  property int pickerYear: new Date().getFullYear()
  property int pickerMonth: new Date().getMonth()

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var partitioned: TodoModel.partitionTodos(todos, nowMs, selectedDayKey)
  readonly property var taskTodos: partitioned.tasks
  readonly property var goalTodos: partitioned.goals
  readonly property var visibleTodos: listTab === "goal" ? goalTodos : taskTodos
  readonly property var calendarCells: TodoModel.monthGrid(viewYear, viewMonth, nowMs)
  readonly property var pickerCells: TodoModel.monthGrid(pickerYear, pickerMonth, nowMs)
  readonly property var markerMap: TodoModel.dayMarkerMap(todos, nowMs)
  readonly property var counts: TodoModel.countByStatus(todos, nowMs)
  readonly property int pendingCount: counts.pending
  readonly property int completedCount: counts.completed
  readonly property real progress: counts.total > 0 ? counts.completed / counts.total : 0

  readonly property var weekdayLabels: {
    var labels = []
    // 2024-01-01 was a Monday — matches TodoModel.monthGrid's Monday-first weeks.
    for (var i = 1; i <= 7; i++) {
      labels.push(new Date(2024, 0, i).toLocaleDateString(root.formatLocale, "ddd"))
    }
    return labels
  }

  function statusColor(state) {
    if (state === "completed") return root.successColor
    if (state === "overdue") return Commons.Color.urgent
    if (state === "due") return Commons.Color.warning
    return root.accent
  }

  function formatDateTime(ms) {
    if (ms === null || ms === undefined) return ""
    var date = new Date(Number(ms))
    if (isNaN(date.getTime())) return ""
    return date.toLocaleString(root.formatLocale, "ddd d MMM, HH:mm")
  }

  function formatDayKey(key) {
    var parsed = TodoModel.parseDateInput(key)
    if (!parsed) return key
    var date = new Date(parsed.year, parsed.month, parsed.day)
    return date.toLocaleDateString(root.formatLocale, "ddd d MMM yyyy")
  }

  function fmt(key, a, b) {
    return TodoModel.formatTemplate(strings.t(key), [a, b])
  }

  function two(value) {
    return value < 10 ? "0" + value : String(value)
  }

  function todayKey() {
    return TodoModel.dayKey(root.nowMs)
  }

  function metaText(todo, state) {
    if (!todo) return ""
    if (todo.kind === "goal") return strings.t("status.goal")
    if (state === "completed") {
      if (todo.completedAt !== null) return strings.t("status.completed") + " · " + formatDateTime(todo.completedAt)
      return strings.t("status.completed")
    }
    if (state === "overdue" && todo.deadlineAt !== null)
      return strings.t("status.overdue") + " · " + formatDateTime(todo.deadlineAt)
    if (state === "due" && todo.preferredAt !== null)
      return strings.t("status.due") + " · " + formatDateTime(todo.preferredAt)
    if (todo.preferredAt !== null)
      return strings.t("status.upcoming") + " · " + formatDateTime(todo.preferredAt)
    if (todo.deadlineAt !== null)
      return strings.t("status.upcoming") + " · " + formatDateTime(todo.deadlineAt)
    return strings.t("status.upcoming")
  }

  function chipDateLabel(key) {
    if (!key) return strings.t("form.datePlaceholder")
    var parsed = TodoModel.parseDateInput(key)
    if (!parsed) return key
    return new Date(parsed.year, parsed.month, parsed.day).toLocaleDateString(root.formatLocale, "ddd d MMM")
  }

  function monthTitle() {
    return new Date(viewYear, viewMonth, 1).toLocaleDateString(root.formatLocale, "MMMM yyyy")
  }

  function stepMonth(delta) {
    var month = viewMonth + delta
    var year = viewYear
    while (month < 0) { month += 12; year -= 1 }
    while (month > 11) { month -= 12; year += 1 }
    viewYear = year
    viewMonth = month
  }

  function goToday() {
    var date = new Date(nowMs)
    viewYear = date.getFullYear()
    viewMonth = date.getMonth()
  }

  function selectDay(cell) {
    if (!cell) return
    formError = ""
    if (selectedDayKey === cell.key) {
      selectedDayKey = ""
      return
    }
    selectedDayKey = cell.key
    if (draftKind === "task") draftPreferredDate = cell.key
  }

  function clearDayFilter() {
    selectedDayKey = ""
  }

  function setKind(kind) {
    draftKind = kind
    formError = ""
    pickerOpen = false
  }

  function closeForm() {
    formOpen = false
    pickerOpen = false
    formError = ""
  }

  function openForm() {
    if (formOpen) {
      closeForm()
      return
    }
    var today = todayKey()
    var day = selectedDayKey !== "" ? selectedDayKey : today
    draftTitle = ""
    draftKind = listTab === "goal" ? "goal" : "task"
    draftPreferredDate = day
    draftPreferredTime = "09:00"
    draftDeadlineDate = day
    draftDeadlineTime = "23:59"
    formError = ""
    pickerOpen = false
    formOpen = true
    if (titleField) titleField.text = ""
    Qt.callLater(function() {
      if (root.formOpen && titleField) titleField.forceActiveFocus()
    })
  }

  function clearForm() {
    draftTitle = ""
    draftPreferredDate = ""
    draftPreferredTime = ""
    draftDeadlineDate = ""
    draftDeadlineTime = ""
    formError = ""
    pickerOpen = false
    if (titleField) titleField.text = ""
  }

  function draftDate(target) {
    return target === "deadline" ? root.draftDeadlineDate : root.draftPreferredDate
  }

  function setDraftDate(target, key) {
    if (target === "deadline") root.draftDeadlineDate = key
    else root.draftPreferredDate = key
  }

  function draftTime(target) {
    return target === "deadline" ? root.draftDeadlineTime : root.draftPreferredTime
  }

  function setDraftTime(target, value) {
    if (target === "deadline") root.draftDeadlineTime = value
    else root.draftPreferredTime = value
  }

  function timeParts(target) {
    return TodoModel.parseTimeInput(root.draftTime(target)) || { hour: 9, minute: 0 }
  }

  function pickerMonthTitle() {
    return new Date(pickerYear, pickerMonth, 1).toLocaleDateString(root.formatLocale, "MMMM yyyy")
  }

  function stepPickerMonth(delta) {
    var month = pickerMonth + delta
    var year = pickerYear
    while (month < 0) { month += 12; year -= 1 }
    while (month > 11) { month -= 12; year += 1 }
    pickerYear = year
    pickerMonth = month
  }

  function pickerGoToday() {
    var date = new Date(nowMs)
    pickerYear = date.getFullYear()
    pickerMonth = date.getMonth()
  }

  function openPicker(target, mode) {
    if (pickerOpen && pickerTarget === target && pickerMode === mode) {
      pickerOpen = false
      return
    }
    pickerTarget = target
    pickerMode = mode
    pickerOpen = true
    var parsed = TodoModel.parseDateInput(root.draftDate(target))
    if (parsed) {
      pickerYear = parsed.year
      pickerMonth = parsed.month
    } else {
      var date = new Date(nowMs)
      pickerYear = date.getFullYear()
      pickerMonth = date.getMonth()
    }
  }

  function pickDate(cell) {
    if (!cell) return
    root.setDraftDate(root.pickerTarget, cell.key)
    root.pickerOpen = false
    root.formError = ""
  }

  function adjustTime(part, delta) {
    var parsed = root.timeParts(root.pickerTarget)
    var h = parsed.hour
    var m = parsed.minute
    if (part === "hour") h = (h + delta + 24) % 24
    else m = (m + delta + 60) % 60
    root.setDraftTime(root.pickerTarget, root.two(h) + ":" + root.two(m))
    root.formError = ""
  }

  function submit() {
    formError = ""
    var title = TodoModel.sanitizeTitle(draftTitle)
    if (!title) {
      formError = strings.t("error.title")
      return
    }
    var preferredAt = null
    var deadlineAt = null
    if (draftKind === "task") {
      var preferred = TodoModel.combineDateTime(draftPreferredDate, draftPreferredTime, 9, 0)
      if (preferred.error) {
        formError = strings.t("error.preferredFormat")
        return
      }
      var deadline = TodoModel.combineDateTime(draftDeadlineDate, draftDeadlineTime, 23, 59)
      if (deadline.error) {
        formError = strings.t("error.deadlineFormat")
        return
      }
      preferredAt = preferred.ms
      deadlineAt = deadline.ms
      if (preferredAt !== null && deadlineAt !== null && preferredAt > deadlineAt) {
        formError = strings.t("error.order")
        return
      }
    }
    if (!service || typeof service.addTodo !== "function") {
      formError = strings.t("error.tooMany")
      return
    }
    var kind = draftKind === "goal" ? "goal" : "task"
    var error = service.addTodo({
      title: title,
      kind: kind,
      preferredAt: preferredAt,
      deadlineAt: deadlineAt
    })
    if (error) {
      formError = strings.t(error)
      return
    }
    clearForm()
    formOpen = false
    listTab = kind
  }

  function toggleTodo(id) {
    if (service && typeof service.toggleTodo === "function") service.toggleTodo(id)
  }

  function deleteTodo(id) {
    if (service && typeof service.deleteTodo === "function") service.deleteTodo(id)
  }

  function clearCompleted() {
    if (service && typeof service.clearCompleted === "function") service.clearCompleted()
  }

  function hideCard() {
    if (service && typeof service.hideWidget === "function") service.hideWidget()
  }

  function handleShortcut(event) {
    if (event.key === Qt.Key_Escape) {
      if (pickerOpen) { pickerOpen = false; event.accepted = true; return }
      if (formOpen) { closeForm(); event.accepted = true; return }
    }
  }

  readonly property bool isPositioned: !!(service && service.cardPositioned)
  readonly property real persistedX: {
    var maxX = Math.max(0, root.width - card.width)
    if (isPositioned) return Math.max(0, Math.min(maxX, Number(service.cardX || 0)))
    return Math.max(Style.space(16), Math.min(maxX, root.width - card.width - Style.space(48)))
  }
  readonly property real persistedY: {
    var maxY = Math.max(0, root.height - card.height)
    if (isPositioned) return Math.max(0, Math.min(maxY, Number(service.cardY || 0)))
    return Math.min(maxY, Style.space(48))
  }

  Keys.onPressed: root.handleShortcut(event)

  Rectangle {
    id: card

    readonly property int pad: Style.space(14)
    readonly property int maxCardHeight: Math.max(Style.space(280), root.height - Style.space(24))
    readonly property int listMaxHeight: root.formOpen ? Style.space(160) : Style.space(300)

    width: Style.space(438)
    height: Math.min(contentColumn.implicitHeight + pad * 2, maxCardHeight)
    x: drag.dragging ? drag.liveX : root.persistedX
    y: drag.dragging ? drag.liveY : root.persistedY
    radius: Style.space(22)
    color: Util.alpha(root.background, cardHover.hovered ? 0.985 : 0.96)
    border.width: 1
    border.color: Util.alpha(root.accent, cardHover.hovered ? 0.55 : 0.30)
    clip: true
    opacity: root.entered ? 1 : 0
    scale: root.entered ? 1 : 0.965
    transformOrigin: Item.Center
    focus: true

    Behavior on opacity {
      NumberAnimation { duration: Style.duration(root.entered ? 220 : 140); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(root.entered ? 220 : 140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }
    Behavior on height {
      NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }
    Behavior on y {
      enabled: !drag.dragging
      NumberAnimation { duration: Style.duration(190); easing.type: Easing.OutCubic }
    }
    Behavior on color {
      ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
    }
    Behavior on border.color {
      ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
    }

    transform: Translate {
      y: root.entered ? 0 : Style.space(18)
      Behavior on y {
        NumberAnimation { duration: Style.duration(root.entered ? 220 : 140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
    }

    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: parent.radius - 1
      color: "transparent"
      gradient: Gradient {
        GradientStop { position: 0; color: Util.alpha(root.accent, 0.10) }
        GradientStop { position: 0.5; color: "transparent" }
      }
    }

    Rectangle {
      x: Style.space(28)
      y: 1
      width: parent.width - Style.space(56)
      height: 1
      radius: 1
      opacity: root.entered ? (cardHover.hovered ? 0.9 : 0.45) : 0
      gradient: Gradient {
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.5; color: Util.alpha(root.accent, 0.95) }
        GradientStop { position: 1; color: "transparent" }
      }
      Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    }

    HoverHandler { id: cardHover }

    Column {
      id: contentColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: card.pad
      spacing: Style.space(10)

      // ------------------------------------------------------------- header
      Item {
        id: header
        width: parent.width
        height: Style.space(34)

        MouseArea {
          id: drag
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.SizeAllCursor
          property bool dragging: false
          property real liveX: 0
          property real liveY: 0
          property real startCardX: 0
          property real startCardY: 0
          property point startPointer

          onPressed: function(mouse) {
            startCardX = card.x
            startCardY = card.y
            liveX = card.x
            liveY = card.y
            startPointer = mapToItem(root, mouse.x, mouse.y)
            dragging = true
          }
          onPositionChanged: function(mouse) {
            if (!pressed) return
            var pointer = mapToItem(root, mouse.x, mouse.y)
            liveX = Math.max(0, Math.min(Math.max(0, root.width - card.width), startCardX + pointer.x - startPointer.x))
            liveY = Math.max(0, Math.min(Math.max(0, root.height - card.height), startCardY + pointer.y - startPointer.y))
          }
          onReleased: {
            if (!dragging) return
            dragging = false
            if (root.service && typeof root.service.setCardPosition === "function")
              root.service.setCardPosition(liveX, liveY)
          }
          onCanceled: dragging = false
          onDoubleClicked: {
            if (root.service && typeof root.service.resetCardPosition === "function")
              root.service.resetCardPosition()
          }
        }

        Row {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          Rectangle {
            width: Style.space(30)
            height: Style.space(30)
            radius: Style.space(10)
            color: Util.alpha(root.accent, 0.16)
            border.width: 1
            border.color: Util.alpha(root.accent, 0.28)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "󰄲"
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            Text {
              textFormat: Text.PlainText
              text: strings.t("title")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
              text: root.pendingCount > 0
                ? strings.tn("header.pending", root.pendingCount).arg(Commons.I18n.formatNumber(root.pendingCount))
                : strings.t("header.allDone")
              color: root.pendingCount > 0 ? Util.alpha(root.foreground, 0.58) : root.successColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)

          Rectangle {
            id: addHeaderButton
            width: addHeaderLabel.implicitWidth + Style.space(22)
            height: Style.space(28)
            radius: height / 2
            color: Util.alpha(root.accent, addHeaderMouse.containsMouse || root.formOpen ? 0.32 : 0.20)
            border.width: 1
            border.color: Util.alpha(root.accent, root.formOpen ? 0.75 : 0.45)
            scale: addHeaderMouse.pressed ? 0.96 : 1
            Behavior on color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

            Text {
              id: addHeaderLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.formOpen ? "󰅖  " + strings.t("form.cancel") : "󰐕  " + strings.t("form.add")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            MouseArea {
              id: addHeaderMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openForm()
            }
          }

          Rectangle {
            id: hideButton
            width: Style.space(28)
            height: Style.space(28)
            radius: height / 2
            color: hideMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
            border.width: 1
            border.color: hideMouse.containsMouse ? Util.alpha(root.foreground, 0.14) : "transparent"
            scale: hideMouse.pressed ? 0.94 : 1
            Behavior on color { ColorAnimation { duration: Style.duration(120) } }
            Behavior on border.color { ColorAnimation { duration: Style.duration(120) } }
            Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "󰅖"
              color: hideMouse.containsMouse ? root.foreground : Util.alpha(root.foreground, 0.62)
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              id: hideMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.hideCard()
            }
          }
        }
      }

      // --------------------------------------------------------- progress
      Rectangle {
        width: parent.width
        height: Style.space(4)
        radius: height / 2
        color: Util.alpha(root.foreground, 0.07)
        visible: root.counts.total > 0

        Rectangle {
          width: Math.max(height, parent.width * root.progress)
          height: parent.height
          radius: parent.radius
          color: root.pendingCount === 0 ? root.successColor : root.accent
          Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
          Behavior on color { ColorAnimation { duration: Style.duration(180) } }
        }
      }

      // -------------------------------------------------------- calendar
      Component {
        id: calendarComponent

        Item {
          id: calendarHost
          width: parent.width
          height: root.formOpen ? 0 : calendarBlock.implicitHeight
          opacity: root.formOpen ? 0 : 1
          clip: true
          Behavior on height {
            NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
          }
          Behavior on opacity {
            NumberAnimation { duration: Style.duration(root.formOpen ? 120 : 180); easing.type: Easing.OutCubic }
          }

      Column {
        id: calendarBlock
        width: parent.width
        spacing: Style.space(4)

        Item {
          width: parent.width
          height: Style.space(24)

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)

            Rectangle {
              width: Style.space(24); height: Style.space(24); radius: height / 2
              color: prevMonthMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }
              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "󰅁"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              MouseArea {
                id: prevMonthMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.stepMonth(-1)
              }
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.monthTitle()
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }

            Rectangle {
              width: Style.space(24); height: Style.space(24); radius: height / 2
              color: nextMonthMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }
              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "󰅂"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              MouseArea {
                id: nextMonthMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.stepMonth(1)
              }
            }
          }

          Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(22)
            width: todayLabel.implicitWidth + Style.space(16)
            radius: height / 2
            color: Util.alpha(root.accent, todayMouse.containsMouse ? 0.22 : 0.12)
            border.width: 1
            border.color: Util.alpha(root.accent, 0.35)
            Behavior on color { ColorAnimation { duration: Style.duration(120) } }

            Text {
              id: todayLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: strings.t("calendar.today")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            MouseArea {
              id: todayMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.goToday()
                root.selectedDayKey = root.todayKey()
              }
            }
          }
        }

        Row {
          width: parent.width
          spacing: 0
          Repeater {
            model: root.weekdayLabels
            delegate: Text {
              required property string modelData
              width: calendarBlock.width / 7
              horizontalAlignment: Text.AlignHCenter
              textFormat: Text.PlainText
              text: modelData
              color: Util.alpha(root.foreground, 0.42)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Grid {
          id: monthGrid
          width: parent.width
          columns: 7
          rowSpacing: Style.space(1)
          columnSpacing: 0

          Repeater {
            model: root.calendarCells
            delegate: Item {
              id: dayCell
              required property var modelData
              readonly property var markers: root.markerMap[modelData.key] || []
              readonly property bool selected: root.selectedDayKey === modelData.key
              readonly property bool isToday: !!modelData.isToday
              readonly property bool inMonth: !!modelData.inMonth

              width: monthGrid.width / 7
              height: Style.space(28)

              Rectangle {
                anchors.centerIn: parent
                width: Style.space(26)
                height: Style.space(26)
                radius: Style.space(8)
                color: dayCell.selected
                  ? Util.alpha(root.accent, 0.28)
                  : (dayMouse.containsMouse ? Util.alpha(root.foreground, 0.08) : "transparent")
                border.width: dayCell.isToday && !dayCell.selected ? 1 : 0
                border.color: Util.alpha(root.accent, 0.70)
                scale: dayMouse.pressed ? 0.94 : 1
                Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

                Column {
                  anchors.centerIn: parent
                  spacing: Style.space(2)

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: Commons.I18n.formatNumber(dayCell.modelData.day)
                    color: !dayCell.inMonth
                      ? Util.alpha(root.foreground, 0.28)
                      : (dayCell.selected ? root.foreground : root.foreground)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: dayCell.isToday || dayCell.selected
                  }

                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Style.space(2)
                    visible: dayCell.markers.length > 0
                    Repeater {
                      model: dayCell.markers
                      delegate: Rectangle {
                        required property string modelData
                        width: Style.space(4)
                        height: width
                        radius: width / 2
                        color: root.statusColor(modelData)
                      }
                    }
                  }
                }

                MouseArea {
                  id: dayMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.selectDay(dayCell.modelData)
                }
              }
            }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("calendar.hint")
          color: Util.alpha(root.foreground, 0.40)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
      } // calendarHost
      }

      // ----------------------------------------------------- day filter
      Rectangle {
        width: parent.width
        height: Style.space(30)
        radius: Style.space(10)
        visible: root.selectedDayKey !== "" && root.listTab !== "goal"
        color: Util.alpha(root.accent, 0.12)
        border.width: 1
        border.color: Util.alpha(root.accent, 0.28)
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.fmt("filter.day", root.formatDayKey(root.selectedDayKey))
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Rectangle {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(22)
          width: clearFilterLabel.implicitWidth + Style.space(12)
          radius: height / 2
          color: clearFilterMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"

          Text {
            id: clearFilterLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("filter.showAll")
            color: Util.alpha(root.foreground, 0.72)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: clearFilterMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clearDayFilter()
          }
        }
      }

      // ---------------------------------------------------------- form
      Item {
        id: formHost
        width: parent.width
        height: root.formOpen ? formBody.implicitHeight : 0
        clip: true
        opacity: root.formOpen ? 1 : 0
        Behavior on height {
          NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
        Behavior on opacity {
          NumberAnimation { duration: Style.duration(root.formOpen ? 180 : 120); easing.type: Easing.OutCubic }
        }

        Column {
          id: formBody
          width: parent.width
          spacing: Style.space(8)

          TextField {
            id: titleField
            width: parent.width
            placeholderText: strings.t("form.titlePlaceholder")
            onTextChanged: root.draftTitle = text
            Keys.onReturnPressed: root.submit()
            Keys.onEnterPressed: root.submit()
            Keys.onEscapePressed: root.closeForm()
          }

          Row {
            spacing: Style.space(6)

            Repeater {
              model: [
                { id: "task", label: strings.t("form.kindTask"), glyph: "󰄱" },
                { id: "goal", label: strings.t("form.kindGoal"), glyph: "󰓎" }
              ]
              delegate: Rectangle {
                required property var modelData
                readonly property bool selected: root.draftKind === modelData.id
                height: Style.space(28)
                width: kindLabel.implicitWidth + Style.space(22)
                radius: height / 2
                color: selected ? Util.alpha(root.accent, 0.24) : (kindMouse.containsMouse ? Util.alpha(root.foreground, 0.08) : Util.alpha(root.foreground, 0.04))
                border.width: 1
                border.color: selected ? Util.alpha(root.accent, 0.55) : Util.alpha(root.foreground, 0.10)
                Behavior on color { ColorAnimation { duration: Style.duration(120) } }

                Text {
                  id: kindLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: modelData.glyph + "  " + modelData.label
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: selected
                }

                MouseArea {
                  id: kindMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setKind(modelData.id)
                }
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: root.draftKind === "task"
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Style.duration(140) } }

            // Preferred row
            Row {
              width: parent.width
              spacing: Style.space(6)

              Text {
                width: Style.space(72)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: strings.t("form.preferred")
                color: Util.alpha(root.foreground, 0.62)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Rectangle {
                height: Style.space(28)
                width: Math.max(Style.space(110), prefDateLabel.implicitWidth + Style.space(18))
                radius: Style.space(8)
                color: Util.alpha(root.foreground, prefDateMouse.containsMouse || (root.pickerOpen && root.pickerTarget === "preferred" && root.pickerMode === "date") ? 0.12 : 0.06)
                border.width: 1
                border.color: Util.alpha(root.accent, root.pickerOpen && root.pickerTarget === "preferred" && root.pickerMode === "date" ? 0.55 : 0.18)
                Text {
                  id: prefDateLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.chipDateLabel(root.draftPreferredDate)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
                MouseArea {
                  id: prefDateMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openPicker("preferred", "date")
                }
              }

              Rectangle {
                height: Style.space(28)
                width: Math.max(Style.space(70), prefTimeLabel.implicitWidth + Style.space(18))
                radius: Style.space(8)
                color: Util.alpha(root.foreground, prefTimeMouse.containsMouse || (root.pickerOpen && root.pickerTarget === "preferred" && root.pickerMode === "time") ? 0.12 : 0.06)
                border.width: 1
                border.color: Util.alpha(root.accent, root.pickerOpen && root.pickerTarget === "preferred" && root.pickerMode === "time" ? 0.55 : 0.18)
                Text {
                  id: prefTimeLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.draftPreferredTime || strings.t("form.timePlaceholder")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
                MouseArea {
                  id: prefTimeMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openPicker("preferred", "time")
                }
              }
            }

            // Deadline row
            Row {
              width: parent.width
              spacing: Style.space(6)

              Text {
                width: Style.space(72)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: strings.t("form.deadline")
                color: Util.alpha(root.foreground, 0.62)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Rectangle {
                height: Style.space(28)
                width: Math.max(Style.space(110), deadDateLabel.implicitWidth + Style.space(18))
                radius: Style.space(8)
                color: Util.alpha(root.foreground, deadDateMouse.containsMouse || (root.pickerOpen && root.pickerTarget === "deadline" && root.pickerMode === "date") ? 0.12 : 0.06)
                border.width: 1
                border.color: Util.alpha(root.accent, root.pickerOpen && root.pickerTarget === "deadline" && root.pickerMode === "date" ? 0.55 : 0.18)
                Text {
                  id: deadDateLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.chipDateLabel(root.draftDeadlineDate)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
                MouseArea {
                  id: deadDateMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openPicker("deadline", "date")
                }
              }

              Rectangle {
                height: Style.space(28)
                width: Math.max(Style.space(70), deadTimeLabel.implicitWidth + Style.space(18))
                radius: Style.space(8)
                color: Util.alpha(root.foreground, deadTimeMouse.containsMouse || (root.pickerOpen && root.pickerTarget === "deadline" && root.pickerMode === "time") ? 0.12 : 0.06)
                border.width: 1
                border.color: Util.alpha(root.accent, root.pickerOpen && root.pickerTarget === "deadline" && root.pickerMode === "time" ? 0.55 : 0.18)
                Text {
                  id: deadTimeLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.draftDeadlineTime || strings.t("form.timePlaceholder")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
                MouseArea {
                  id: deadTimeMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.openPicker("deadline", "time")
                }
              }
            }
          }

          Text {
            width: parent.width
            visible: root.draftKind === "goal"
            textFormat: Text.PlainText
            text: strings.t("form.goalHint")
            color: Util.alpha(root.foreground, 0.50)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          // ----------------------------------------------------- picker
          Rectangle {
            width: parent.width
            radius: Style.space(12)
            color: Util.alpha(root.foreground, 0.04)
            border.width: 1
            border.color: Util.alpha(root.accent, 0.22)
            visible: root.pickerOpen
            height: visible ? pickerColumn.implicitHeight + Style.space(16) : 0
            clip: true
            opacity: visible ? 1 : 0
            Behavior on height {
              NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
            }
            Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

            Column {
              id: pickerColumn
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.space(8)
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: root.pickerMode === "time" ? strings.t("picker.timeTitle") : strings.t("picker.dateTitle")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              // Date picker
              Column {
                width: parent.width
                spacing: Style.space(6)
                visible: root.pickerMode === "date"

                Item {
                  width: parent.width
                  height: Style.space(26)

                  Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(4)

                    Rectangle {
                      width: Style.space(24); height: Style.space(24); radius: height / 2
                      color: pPrevMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰅁"; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall }
                      MouseArea { id: pPrevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.stepPickerMonth(-1) }
                    }
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: root.pickerMonthTitle()
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                    Rectangle {
                      width: Style.space(24); height: Style.space(24); radius: height / 2
                      color: pNextMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰅂"; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall }
                      MouseArea { id: pNextMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.stepPickerMonth(1) }
                    }
                  }

                  Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: Style.space(22)
                    width: pTodayLabel.implicitWidth + Style.space(12)
                    radius: height / 2
                    color: Util.alpha(root.accent, 0.14)
                    Text {
                      id: pTodayLabel
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: strings.t("calendar.today")
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.pickerGoToday() }
                  }
                }

                Grid {
                  id: pickerGrid
                  width: parent.width
                  columns: 7
                  rowSpacing: Style.space(1)
                  columnSpacing: 0

                  Repeater {
                    model: root.pickerCells
                    delegate: Item {
                      id: pCell
                      required property var modelData
                      readonly property bool selected: root.draftDate(root.pickerTarget) === modelData.key
                      width: pickerGrid.width / 7
                      height: Style.space(28)

                      Rectangle {
                        anchors.centerIn: parent
                        width: Style.space(26)
                        height: Style.space(26)
                        radius: Style.space(8)
                        color: pCell.selected ? Util.alpha(root.accent, 0.30) : (pCellMouse.containsMouse ? Util.alpha(root.foreground, 0.08) : "transparent")
                        border.width: modelData.isToday && !pCell.selected ? 1 : 0
                        border.color: Util.alpha(root.accent, 0.65)

                        Text {
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: Commons.I18n.formatNumber(pCell.modelData.day)
                          color: pCell.modelData.inMonth ? root.foreground : Util.alpha(root.foreground, 0.28)
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.caption
                          font.bold: pCell.selected || pCell.modelData.isToday
                        }

                        MouseArea {
                          id: pCellMouse
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: root.pickDate(pCell.modelData)
                        }
                      }
                    }
                  }
                }
              }

              // Time picker
              Column {
                width: parent.width
                spacing: Style.space(8)
                visible: root.pickerMode === "time"

                Row {
                  anchors.horizontalCenter: parent.horizontalCenter
                  spacing: Style.space(14)

                  // Hour
                  Column {
                    spacing: Style.space(4)
                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: strings.t("picker.hour")
                      color: Util.alpha(root.foreground, 0.50)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                    Rectangle {
                      width: Style.space(36); height: Style.space(28); radius: Style.space(8)
                      color: Util.alpha(root.foreground, hourUpMouse.containsMouse ? 0.12 : 0.06)
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰅃"; color: root.foreground; font.family: root.fontFamily }
                      MouseArea { id: hourUpMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjustTime("hour", 1) }
                    }
                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: root.two(root.timeParts(root.pickerTarget).hour)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.subtitle
                      font.bold: true
                    }
                    Rectangle {
                      width: Style.space(36); height: Style.space(28); radius: Style.space(8)
                      color: Util.alpha(root.foreground, hourDownMouse.containsMouse ? 0.12 : 0.06)
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰅀"; color: root.foreground; font.family: root.fontFamily }
                      MouseArea { id: hourDownMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjustTime("hour", -1) }
                    }
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: ":"
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.subtitle
                    font.bold: true
                  }

                  // Minute (step 5)
                  Column {
                    spacing: Style.space(4)
                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: strings.t("picker.minute")
                      color: Util.alpha(root.foreground, 0.50)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                    Rectangle {
                      width: Style.space(36); height: Style.space(28); radius: Style.space(8)
                      color: Util.alpha(root.foreground, minUpMouse.containsMouse ? 0.12 : 0.06)
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰅃"; color: root.foreground; font.family: root.fontFamily }
                      MouseArea { id: minUpMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjustTime("minute", 5) }
                    }
                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: root.two(root.timeParts(root.pickerTarget).minute)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.subtitle
                      font.bold: true
                    }
                    Rectangle {
                      width: Style.space(36); height: Style.space(28); radius: Style.space(8)
                      color: Util.alpha(root.foreground, minDownMouse.containsMouse ? 0.12 : 0.06)
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "󰅀"; color: root.foreground; font.family: root.fontFamily }
                      MouseArea { id: minDownMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.adjustTime("minute", -5) }
                    }
                  }
                }

                Rectangle {
                  anchors.horizontalCenter: parent.horizontalCenter
                  height: Style.space(28)
                  width: doneLabel.implicitWidth + Style.space(22)
                  radius: height / 2
                  color: Util.alpha(root.accent, doneMouse.containsMouse ? 0.30 : 0.20)
                  border.width: 1
                  border.color: Util.alpha(root.accent, 0.45)
                  Text {
                    id: doneLabel
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: strings.t("picker.done")
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  MouseArea {
                    id: doneMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pickerOpen = false
                  }
                }
              }
            }
          }

          Text {
            width: parent.width
            visible: root.formError !== ""
            textFormat: Text.PlainText
            text: root.formError
            color: Commons.Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Row {
            spacing: Style.space(8)

            Rectangle {
              height: Style.space(30)
              width: submitLabel.implicitWidth + Style.space(24)
              radius: height / 2
              color: Util.alpha(root.accent, submitMouse.containsMouse ? 0.36 : 0.24)
              border.width: 1
              border.color: Util.alpha(root.accent, 0.55)
              scale: submitMouse.pressed ? 0.96 : 1
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }
              Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

              Text {
                id: submitLabel
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "󰐕  " + strings.t("form.add")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              MouseArea {
                id: submitMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.submit()
              }
            }

            Rectangle {
              height: Style.space(30)
              width: cancelLabel.implicitWidth + Style.space(20)
              radius: height / 2
              color: cancelMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
              border.width: 1
              border.color: Util.alpha(root.foreground, 0.12)

              Text {
                id: cancelLabel
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("form.cancel")
                color: Util.alpha(root.foreground, 0.72)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              MouseArea {
                id: cancelMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeForm()
              }
            }
          }
        }
      }

      // ------------------------------------------------------- list tabs
      Item {
        width: parent.width
        height: Style.space(30)

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)

          Repeater {
            model: [
              { id: "task", label: TodoModel.formatTemplate(strings.t("list.tasks"), [Commons.I18n.formatNumber(root.taskTodos.length)]) },
              { id: "goal", label: TodoModel.formatTemplate(strings.t("list.goals"), [Commons.I18n.formatNumber(root.goalTodos.length)]) }
            ]
            delegate: Rectangle {
              required property var modelData
              readonly property bool selected: root.listTab === modelData.id
              height: Style.space(28)
              width: tabLabel.implicitWidth + Style.space(18)
              radius: height / 2
              color: selected ? Util.alpha(root.accent, 0.22) : (tabMouse.containsMouse ? Util.alpha(root.foreground, 0.08) : "transparent")
              border.width: 1
              border.color: selected ? Util.alpha(root.accent, 0.50) : "transparent"
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }

              Text {
                id: tabLabel
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: modelData.label
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: selected
              }

              MouseArea {
                id: tabMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.listTab = modelData.id
                  root.pickerOpen = false
                }
              }
            }
          }
        }

        Rectangle {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.completedCount > 0
          height: Style.space(26)
          width: clearDoneLabel.implicitWidth + Style.space(14)
          radius: height / 2
          color: clearDoneMouse.containsMouse ? Util.alpha(root.foreground, 0.10) : "transparent"
          border.width: 1
          border.color: clearDoneMouse.containsMouse ? Util.alpha(root.foreground, 0.14) : "transparent"

          Text {
            id: clearDoneLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("list.clearCompleted")
            color: Util.alpha(root.foreground, 0.62)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: clearDoneMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clearCompleted()
          }
        }
      }

      // ----------------------------------------------------------- list
      Item {
        id: listHost
        width: parent.width
        height: todoList.contentHeight > 0
          ? Math.min(todoList.contentHeight, card.listMaxHeight)
          : Style.space(144)
        Behavior on height {
          NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }

        ListView {
          id: todoList
          anchors.fill: parent
          clip: true
          spacing: Style.space(6)
          model: root.visibleTodos
          boundsBehavior: Flickable.StopAtBounds
          opacity: root.entered ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

          delegate: Rectangle {
            id: row
            required property var modelData
            readonly property string todoStatus: TodoModel.status(modelData, root.nowMs)
            readonly property color tone: root.statusColor(todoStatus)
            readonly property bool done: !!modelData.completed

            width: todoList.width
            height: Style.space(56)
            radius: Style.space(12)
            color: rowMouse.containsMouse
              ? Util.alpha(root.foreground, 0.07)
              : Util.alpha(root.foreground, 0.035)
            border.width: 1
            border.color: Util.alpha(row.tone, rowMouse.containsMouse ? 0.35 : 0.16)
            opacity: root.entered ? 1 : 0
            scale: root.entered ? 1 : 0.98
            Behavior on color { ColorAnimation { duration: Style.duration(120) } }
            Behavior on border.color { ColorAnimation { duration: Style.duration(120) } }
            Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.margins: Style.space(6)
              width: Style.space(3)
              radius: width / 2
              color: row.tone
            }

            // Checkbox
            Rectangle {
              id: check
              anchors.left: parent.left
              anchors.leftMargin: Style.space(14)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(22)
              height: Style.space(22)
              radius: Style.space(7)
              color: row.done ? Util.alpha(row.tone, 0.28) : Util.alpha(root.foreground, 0.05)
              border.width: 1
              border.color: Util.alpha(row.tone, row.done ? 0.70 : 0.40)
              scale: checkMouse.pressed ? 0.90 : 1
              Behavior on color { ColorAnimation { duration: Style.duration(140) } }
              Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: row.done ? "󰄬" : ""
                color: row.tone
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                opacity: row.done ? 1 : 0
                scale: row.done ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
              }

              MouseArea {
                id: checkMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleTodo(row.modelData.id)
              }
            }

            Column {
              anchors.left: check.right
              anchors.leftMargin: Style.space(10)
              anchors.right: deleteBtn.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(1)

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: row.modelData.title || ""
                color: row.done ? Util.alpha(root.foreground, 0.45) : root.foreground
                Behavior on color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: !row.done
                elide: Text.ElideRight
                font.strikeout: row.done
              }

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: root.metaText(row.modelData, row.todoStatus)
                color: Util.alpha(row.tone, 0.90)
                Behavior on color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            Rectangle {
              id: deleteBtn
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(26)
              height: Style.space(26)
              radius: height / 2
              color: deleteMouse.containsMouse ? Util.alpha(Commons.Color.urgent, 0.18) : "transparent"
              opacity: rowMouse.containsMouse || deleteMouse.containsMouse ? 1 : 0.48
              Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "󰩺"
                color: deleteMouse.containsMouse ? Commons.Color.urgent : Util.alpha(root.foreground, 0.55)
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: deleteMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.deleteTodo(row.modelData.id)
              }
            }

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.NoButton
              z: -1
            }
          }
        }

        Text {
          id: emptyLabel
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.visibleTodos.length === 0
          textFormat: Text.PlainText
          text: root.listTab === "goal"
            ? strings.t("list.emptyGoals")
            : (root.selectedDayKey !== "" ? strings.t("list.emptyDay") : strings.t("list.empty"))
          color: Util.alpha(root.foreground, 0.45)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
        }
      }

      Loader {
        id: calendarLoader
        width: parent.width
        height: item ? item.height : 0
        sourceComponent: calendarComponent
      }
    }
  }
}
