import Foundation

/// Formats d'affichage en français, identiques dans l'app et le widget.
///
/// Les unités sont séparées du nombre par une espace insécable, pour qu'un
/// « 182 ms » ne soit jamais coupé en fin de ligne. Le calcul est fait à la
/// main plutôt qu'avec les formateurs système : le résultat ne dépend pas de
/// la langue de l'appareil et reste testable sous Linux.
enum KumaFormat {
    static let nbsp = "\u{00A0}"

    /// Temps de réponse : « 182 ms », « 1,2 s ».
    static func ping(_ milliseconds: Double?) -> String {
        guard let milliseconds, milliseconds.isFinite, milliseconds >= 0 else { return "—" }
        if milliseconds < 1 { return "<\(nbsp)1\(nbsp)ms" }
        let rounded = milliseconds.rounded()
        if rounded < 1000 { return "\(Int(rounded))\(nbsp)ms" }
        let seconds = milliseconds / 1000
        if seconds < 10 { return decimal(seconds, digits: 1) + "\(nbsp)s" }
        return "\(Int(seconds.rounded()))\(nbsp)s"
    }

    /// Disponibilité : « 99,95 % ». Arrondie vers le bas, pour ne jamais
    /// afficher 100 % quand il y a eu une coupure.
    static func percent(_ ratio: Double?) -> String {
        guard let ratio, ratio.isFinite else { return "—" }
        let clamped = min(max(ratio, 0), 1)
        if clamped >= 1 { return "100\(nbsp)%" }
        let hundredths = Int((clamped * 10_000 + 1e-6).rounded(.down))
        let integer = hundredths / 100
        let fraction = hundredths % 100
        if fraction == 0 { return "\(integer)\(nbsp)%" }
        if fraction % 10 == 0 { return "\(integer),\(fraction / 10)\(nbsp)%" }
        return "\(integer),\(fraction < 10 ? "0" : "")\(fraction)\(nbsp)%"
    }

    /// Durée compacte : « 45 s », « 12 min », « 3 h 05 », « 2 j 4 h ».
    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total < 60 { return "\(total)\(nbsp)s" }
        if total < 3600 { return "\(total / 60)\(nbsp)min" }
        if total < 86_400 {
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            return minutes == 0 ? "\(hours)\(nbsp)h" : "\(hours)\(nbsp)h\(nbsp)\(minutes < 10 ? "0" : "")\(minutes)"
        }
        let days = total / 86_400
        let hours = (total % 86_400) / 3600
        return hours == 0 ? "\(days)\(nbsp)j" : "\(days)\(nbsp)j\(nbsp)\(hours)\(nbsp)h"
    }

    /// « à l'instant », « il y a 12 min ».
    static func relative(_ date: Date, now: Date) -> String {
        let elapsed = now.timeIntervalSince(date)
        if elapsed < 10 { return "à l'instant" }
        return "il y a " + duration(elapsed)
    }

    /// « 1 jour », « 40 jours ».
    static func days(_ count: Int) -> String {
        "\(count)\(nbsp)" + (abs(count) <= 1 ? "jour" : "jours")
    }

    /// Fréquence des contrôles : « Toutes les 20 s », « Toutes les minutes ».
    static func interval(_ seconds: Int) -> String {
        switch seconds {
        case 60: "Toutes les minutes"
        case 3600: "Toutes les heures"
        case 86_400: "Tous les jours"
        default: "Toutes les " + duration(TimeInterval(seconds))
        }
    }

    private static func decimal(_ value: Double, digits: Int) -> String {
        String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
    }
}

/// Résumé de l'ensemble des sondes, en une phrase.
enum StatusSummary {
    /// État le plus urgent parmi les sondes.
    static func level(_ counts: StatusCounts) -> MonitorState {
        if counts.down > 0 { return .down }
        if counts.pending > 0 { return .pending }
        if counts.maintenance > 0 { return .maintenance }
        if counts.up > 0 { return .up }
        if counts.paused > 0, counts.unknown == 0 { return .paused }
        return .unknown
    }

    /// « Tout fonctionne », « 2 sondes en panne »…
    static func headline(_ counts: StatusCounts) -> String {
        switch level(counts) {
        case .down:
            counts.down == 1 ? "1 sonde en panne" : "\(counts.down) sondes en panne"
        case .pending:
            counts.pending == 1 ? "1 sonde à surveiller" : "\(counts.pending) sondes à surveiller"
        case .maintenance:
            "Maintenance en cours"
        case .up:
            "Tout fonctionne"
        case .paused:
            "Tout est en pause"
        case .unknown:
            counts.total == 0 ? "Aucune sonde" : "En attente des données"
        }
    }
}
