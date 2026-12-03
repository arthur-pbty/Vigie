import Charts
import SwiftUI

/// Période du graphique des temps de réponse.
enum ChartPeriod: Int, CaseIterable, Identifiable {
    case hour = 1
    case sixHours = 6
    case day = 24
    case week = 168
    case month = 720

    var id: Int { rawValue }
    var hours: Int { rawValue }

    var title: String {
        switch self {
        case .hour: "1 h"
        case .sixHours: "6 h"
        case .day: "24 h"
        case .week: "7 j"
        case .month: "30 j"
        }
    }

    /// Uptime Kuma 2.x fournit des données agrégées, plus légères, pour les
    /// longues périodes ; la 1.23 ne fournit que les contrôles bruts.
    var usesAggregatedData: Bool { hours >= 24 }

    static func available(serverHistory: Bool) -> [ChartPeriod] {
        serverHistory ? allCases : [.hour, .sixHours, .day]
    }

    var axisFormat: Date.FormatStyle {
        switch self {
        case .hour, .sixHours: .dateTime.hour().minute()
        case .day: .dateTime.hour()
        case .week, .month: .dateTime.day().month(.abbreviated)
        }
    }
}

/// Graphique des temps de réponse, avec les pannes surlignées.
struct ResponseTimeCard: View {
    let monitorID: Int

    @Environment(SessionStore.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @State private var period: ChartPeriod = .hour
    @State private var load: Load = .loading

    private enum Load {
        case loading
        case loaded(points: [PingPoint], downtime: [DateInterval])
        case failed(String)
    }

    private struct LoadKey: Equatable {
        let period: ChartPeriod
        let isLive: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Temps de réponse", detail: statisticsText)

            Picker("Période", selection: $period) {
                ForEach(ChartPeriod.available(serverHistory: session.supportsServerHistory)) { period in
                    Text(period.title).tag(period)
                }
            }
            .pickerStyle(.segmented)

            content
                .frame(height: 190)
        }
        .cardBackground()
        .task(id: LoadKey(period: period, isLive: session.phase == .live)) {
            await reload()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch load {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            Text(message)
                .font(.vgSupporting)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let points, let downtime):
            if points.isEmpty && downtime.isEmpty {
                Text("Aucune mesure sur cette période.")
                    .font(.vgSupporting)
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chart(points: points, downtime: downtime)
            }
        }
    }

    private func chart(points: [PingPoint], downtime: [DateInterval]) -> some View {
        let accent = preferences.accent.color
        return Chart {
            ForEach(downtime, id: \.self) { span in
                RectangleMark(
                    xStart: .value("Début de la panne", span.start),
                    xEnd: .value("Fin de la panne", span.end)
                )
                .foregroundStyle(Palette.danger.opacity(0.18))
            }
            ForEach(points, id: \.self) { point in
                AreaMark(
                    x: .value("Heure", point.date),
                    y: .value("Temps de réponse", point.ping)
                )
                .foregroundStyle(
                    LinearGradient(colors: [accent.opacity(0.28), accent.opacity(0.02)], startPoint: .top, endPoint: .bottom)
                )
                .interpolationMethod(.monotone)
                LineMark(
                    x: .value("Heure", point.date),
                    y: .value("Temps de réponse", point.ping)
                )
                .foregroundStyle(accent)
                .lineStyle(StrokeStyle(lineWidth: 1.8))
                .interpolationMethod(.monotone)
            }
        }
        .chartYScale(domain: .automatic(includesZero: true))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let milliseconds = value.as(Double.self) {
                        Text(KumaFormat.ping(milliseconds))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: period.axisFormat.locale(AppFormatters.frenchLocale))
            }
        }
        .accessibilityLabel("Temps de réponse, \(period.title)")
        .accessibilityValue(statisticsText ?? "aucune mesure")
    }

    private var statisticsText: String? {
        guard case .loaded(let points, _) = load, let statistics = PingStatistics(pings: points.map(\.ping)) else { return nil }
        return "moy. \(KumaFormat.ping(statistics.average)) · max \(KumaFormat.ping(statistics.maximum))"
    }

    private func reload() async {
        let requested = period
        load = .loading
        do {
            let result: Load
            if session.supportsServerHistory && requested.usesAggregatedData {
                let chart = try await session.chart(monitorID: monitorID, hours: requested.hours)
                result = .loaded(
                    points: PingSeries.points(from: chart),
                    downtime: DowntimeSpans.spans(in: chart, bucket: KumaConnection.chartBucket(hours: requested.hours))
                )
            } else {
                let beats = try await session.beats(monitorID: monitorID, hours: requested.hours)
                result = .loaded(
                    points: PingSeries.points(from: beats, maximumPoints: 240),
                    downtime: DowntimeSpans.spans(in: beats)
                )
            }
            guard !Task.isCancelled, requested == period else { return }
            load = result
        } catch {
            guard !Task.isCancelled, requested == period else { return }
            // Hors connexion, les derniers contrôles gardés en mémoire
            // suffisent pour la dernière heure.
            let beats = session.dashboard.beats(of: monitorID)
                .filter { $0.time > .now.addingTimeInterval(-Double(requested.hours) * 3600) }
            if requested == .hour, !beats.isEmpty {
                load = .loaded(points: PingSeries.points(from: beats, maximumPoints: 240), downtime: DowntimeSpans.spans(in: beats))
            } else {
                load = .failed(SessionStore.message(for: error))
            }
        }
    }
}
