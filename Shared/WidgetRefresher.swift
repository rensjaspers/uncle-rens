import WidgetKit

struct WidgetRefresher {
    func refresh() {
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }
}
