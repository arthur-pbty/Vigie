import BackgroundTasks
import Foundation

/// Rafraîchissement périodique en arrière-plan, pour le widget.
///
/// iOS décide du moment (souvent toutes les 15 à 60 minutes, selon l'usage
/// de l'app et la batterie) ; l'app demande simplement le prochain passage.
enum BackgroundRefresh {
    static let identifier = "fr.arthurp.vigie.refresh"
    static let interval: TimeInterval = 15 * 60

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        // Échoue sur le simulateur ou si l'actualisation en arrière-plan est
        // désactivée dans Réglages : le widget sera mis à jour à l'ouverture.
        try? BGTaskScheduler.shared.submit(request)
    }
}
