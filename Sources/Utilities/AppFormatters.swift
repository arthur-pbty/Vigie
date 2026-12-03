import Foundation

/// Dates en français, pour les listes et les fiches.
enum AppFormatters {
    static let frenchLocale = Locale(identifier: "fr_FR")

    /// « 14:32 ».
    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(frenchLocale))
    }

    /// « 3 déc. 2026 ».
    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(frenchLocale))
    }

    /// « 3 déc. à 14:32 ».
    static func dateTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(frenchLocale))
    }

    /// « Aujourd'hui », « Hier », sinon « Mardi 1 décembre ».
    static func dayTitle(_ day: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Aujourd'hui" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) {
            return "Hier"
        }
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: now)
        let style: Date.FormatStyle =
            sameYear
            ? .dateTime.weekday(.wide).day().month(.wide).locale(frenchLocale)
            : .dateTime.day().month(.wide).year().locale(frenchLocale)
        return day.formatted(style).capitalizedFirst
    }
}

extension String {
    /// Première lettre en majuscule : « mardi 1 décembre » → « Mardi 1 décembre ».
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
