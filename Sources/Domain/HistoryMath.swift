import Foundation

/// Barre de battements, comme dans l'interface web : les plus récents à
/// droite, des cases vides à gauche si l'historique est court.
enum HeartbeatBar {
    static func slots(from beats: [Heartbeat], count: Int) -> [HeartbeatStatus?] {
        guard count > 0 else { return [] }
        let recent = beats.suffix(count).map { Optional($0.status) }
        return Array(repeating: nil, count: count - recent.count) + recent
    }
}

/// Temps de réponse minimal, maximal et moyen d'un historique.
struct PingStatistics: Equatable, Sendable {
    let minimum: Double
    let maximum: Double
    let average: Double

    init?(beats: [Heartbeat]) {
        self.init(pings: beats.compactMap(\.ping))
    }

    init?(pings: [Double]) {
        guard let minimum = pings.min(), let maximum = pings.max() else { return nil }
        self.minimum = minimum
        self.maximum = maximum
        average = pings.reduce(0, +) / Double(pings.count)
    }
}

/// Point du graphique des temps de réponse.
struct PingPoint: Hashable, Sendable {
    let date: Date
    let ping: Double
}

enum PingSeries {
    /// Points du graphique depuis l'historique brut. Au-delà de
    /// `maximumPoints`, les battements sont regroupés par paquets dont on
    /// garde la moyenne : 24 heures de contrôles toutes les 20 secondes
    /// donnent plus de 4 000 points, illisibles sur un téléphone.
    static func points(from beats: [Heartbeat], maximumPoints: Int) -> [PingPoint] {
        let measured = beats.filter { $0.ping != nil }
        guard maximumPoints > 0, measured.count > maximumPoints else {
            return measured.compactMap { beat in beat.ping.map { PingPoint(date: beat.time, ping: $0) } }
        }
        let bucketSize = Int((Double(measured.count) / Double(maximumPoints)).rounded(.up))
        return stride(from: 0, to: measured.count, by: bucketSize).compactMap { start in
            let bucket = measured[start..<min(start + bucketSize, measured.count)]
            let pings = bucket.compactMap(\.ping)
            guard let first = bucket.first, !pings.isEmpty else { return nil }
            return PingPoint(date: first.time, ping: pings.reduce(0, +) / Double(pings.count))
        }
    }

    /// Points depuis les données agrégées d'Uptime Kuma 2.x ; les périodes
    /// sans contrôle réussi n'ont pas de temps de réponse.
    static func points(from chart: [ChartPoint]) -> [PingPoint] {
        chart.compactMap { point in
            guard point.up > 0, let ping = point.averagePing, ping > 0 else { return nil }
            return PingPoint(date: point.date, ping: ping)
        }
    }
}

/// Périodes de panne à surligner sur le graphique.
enum DowntimeSpans {
    /// Chaque suite de battements « en panne » va du premier d'entre eux au
    /// battement suivant (ou à lui-même s'il est le dernier).
    static func spans(in beats: [Heartbeat]) -> [DateInterval] {
        var spans: [DateInterval] = []
        var start: Date?
        for beat in beats {
            if beat.status == .down {
                if start == nil { start = beat.time }
            } else if let begin = start {
                spans.append(DateInterval(start: begin, end: max(begin, beat.time)))
                start = nil
            }
        }
        if let begin = start, let last = beats.last {
            spans.append(DateInterval(start: begin, end: max(begin, last.time)))
        }
        return spans
    }

    /// Périodes agrégées contenant au moins un contrôle en échec.
    static func spans(in chart: [ChartPoint], bucket: TimeInterval) -> [DateInterval] {
        chart.filter { $0.down > 0 }.map { DateInterval(start: $0.date, duration: bucket) }
    }
}

/// Délai avant une nouvelle tentative de connexion : rapide au début, puis
/// toutes les 30 secondes.
enum ReconnectPolicy {
    private static let delays: [TimeInterval] = [1, 2, 5, 10, 30]

    static func delay(attempt: Int) -> TimeInterval {
        delays[min(max(attempt, 0), delays.count - 1)]
    }
}

/// Événements d'une même journée, pour l'onglet Événements.
struct EventDay: Identifiable, Equatable, Sendable {
    /// Début de la journée, dans le fuseau du calendrier utilisé.
    let day: Date
    let events: [Heartbeat]

    var id: Date { day }

    /// Regroupe des événements triés du plus récent au plus ancien, sans
    /// changer leur ordre.
    static func group(_ events: [Heartbeat], calendar: Calendar) -> [EventDay] {
        var days: [EventDay] = []
        for event in events {
            let day = calendar.startOfDay(for: event.time)
            if let last = days.last, last.day == day {
                days[days.count - 1] = EventDay(day: day, events: last.events + [event])
            } else {
                days.append(EventDay(day: day, events: [event]))
            }
        }
        return days
    }
}
