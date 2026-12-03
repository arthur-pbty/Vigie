import SwiftUI

@main
struct VigieApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model.session)
                .environment(model.preferences)
                .environment(model.router)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                model.session.activate()
            case .background:
                // iOS suspend les connexions des apps en arrière-plan : la
                // connexion est fermée proprement, et le widget sera tenu à
                // jour par le rafraîchissement périodique.
                model.session.deactivate()
                BackgroundRefresh.schedule()
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await AppModel.shared.refreshInBackground()
        }
    }
}

/// Objets de l'app, créés une seule fois, y compris lors d'un lancement en
/// arrière-plan pour rafraîchir le widget.
@MainActor
final class AppModel {
    static let shared = AppModel()

    let preferences: PreferencesStore
    let router: AppRouter
    let session: SessionStore
    private let widgetWriter: WidgetSnapshotWriter

    private init() {
        let writer = WidgetSnapshotWriter()
        widgetWriter = writer
        preferences = PreferencesStore()
        router = AppRouter()
        session = SessionStore(tokens: KeychainTokenStore()) { session in
            writer.update(from: session)
        }
    }

    /// Rafraîchissement demandé par iOS : données à jour pour le widget,
    /// puis demande du passage suivant.
    func refreshInBackground() async {
        BackgroundRefresh.schedule()
        await session.refreshInBackground()
    }
}
