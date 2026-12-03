import Observation
import SwiftUI

enum AppTab: Hashable {
    case monitors
    case events
    case settings
}

/// Destination de navigation vers la fiche d'une sonde.
struct MonitorRoute: Hashable {
    let id: Int
}

/// Onglet affiché et piles de navigation, pilotés aussi par les liens du
/// widget.
@MainActor
@Observable
final class AppRouter {
    var selectedTab: AppTab = .monitors
    var monitorsPath: [MonitorRoute] = []
    var eventsPath: [MonitorRoute] = []

    func open(_ link: VigieLink) {
        switch link {
        case .monitors:
            selectedTab = .monitors
            monitorsPath = []
        case .events:
            selectedTab = .events
            eventsPath = []
        case .monitor(let id):
            selectedTab = .monitors
            monitorsPath = [MonitorRoute(id: id)]
        }
    }
}
