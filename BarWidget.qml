import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "hat.todo"

  readonly property var todoService: bar && bar.shell ? bar.shell.serviceFor("hat.todo") : null
  readonly property int pendingCount: todoService ? todoService.pendingCount : 0
  readonly property int overdueCount: todoService ? todoService.overdueCount : 0
  readonly property bool hiddenByUser: todoService ? !!todoService.hiddenByUser : false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.pendingCount > 0
      ? (root.overdueCount > 0 ? "󰨱 " : "󰄬 ") + Commons.I18n.formatNumber(root.pendingCount)
      : "󰄬"
    tooltipText: root.pendingCount > 0
      ? strings.tn("header.pending", root.pendingCount).arg(Commons.I18n.formatNumber(root.pendingCount))
      : strings.t("tooltip")
    active: (root.overdueCount > 0 || root.pendingCount > 0) && !root.hiddenByUser
    onPressed: function(mouseButton) {
      if (!root.todoService) return
      root.todoService.toggleWidget()
    }
  }
}
