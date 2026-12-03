import Foundation
import WidgetKit

/// Tient l'instantané du widget à jour à partir de la session : tout de
/// suite quand l'état d'une sonde change, sinon toutes les deux minutes au
/// plus, pour ménager le budget de rafraîchissement des widgets.
@MainActor
final class WidgetSnapshotWriter {
    private var throttle = SnapshotThrottle()
    private var hasSnapshot = SnapshotStore.load() != nil

    func update(from session: SessionStore) {
        guard session.account != nil else {
            clear()
            return
        }
        guard session.dashboard.hasMonitorList, session.dashboard.isInitialSyncComplete else { return }
        let snapshot = StatusSnapshot(dashboard: session.dashboard, serverName: session.serverName, generatedAt: .now)
        guard throttle.shouldPublish(snapshot) else { return }
        SnapshotStore.save(snapshot)
        hasSnapshot = true
        WidgetCenter.shared.reloadTimelines(ofKind: VigieShared.statusWidgetKind)
    }

    private func clear() {
        throttle.reset()
        guard hasSnapshot else { return }
        SnapshotStore.clear()
        hasSnapshot = false
        WidgetCenter.shared.reloadTimelines(ofKind: VigieShared.statusWidgetKind)
    }
}
