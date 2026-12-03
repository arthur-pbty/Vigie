import SwiftUI
import WidgetKit

struct StatusEntry: TimelineEntry {
    let date: Date
    /// `nil` tant que l'app n'a rien écrit : personne n'est connecté.
    let snapshot: StatusSnapshot?

    var isStale: Bool { snapshot?.isStale(now: date) ?? false }
}

struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry {
        StatusEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) {
        let snapshot: StatusSnapshot? = context.isPreview ? (SnapshotStore.load() ?? .placeholder) : SnapshotStore.load()
        completion(StatusEntry(date: .now, snapshot: snapshot))
    }

    /// Le widget ne se connecte pas au serveur : il relit l'instantané écrit
    /// par l'app, et passe en « données anciennes » au bon moment.
    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        let now = Date.now
        let snapshot = SnapshotStore.load()
        var entries = [StatusEntry(date: now, snapshot: snapshot)]
        let refresh = now.addingTimeInterval(15 * 60)
        if let snapshot {
            let staleDate = snapshot.generatedAt.addingTimeInterval(StatusSnapshot.staleAfter + 1)
            if staleDate > now, staleDate < refresh {
                entries.append(StatusEntry(date: staleDate, snapshot: snapshot))
            }
        }
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

struct StatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: VigieShared.statusWidgetKind, provider: StatusProvider()) { entry in
            StatusWidgetView(entry: entry)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .configurationDisplayName("État des sondes")
        .description("L'état de votre serveur Uptime Kuma, mis à jour par Vigie.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

struct StatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatusEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                content(snapshot)
            } else {
                signedOut
            }
        }
        .widgetURL(VigieLink.monitors.url)
        .containerBackground(for: .widget) {
            WidgetPalette.surface
        }
    }

    @ViewBuilder
    private func content(_ snapshot: StatusSnapshot) -> some View {
        switch family {
        case .accessoryCircular:
            CircularStatusView(snapshot: snapshot)
        case .accessoryRectangular:
            RectangularStatusView(snapshot: snapshot, isStale: entry.isStale)
        case .accessoryInline:
            Label(StatusSummary.headline(snapshot.counts), systemImage: StatusSummary.level(snapshot.counts).symbolName)
        case .systemMedium:
            MediumStatusView(snapshot: snapshot, isStale: entry.isStale)
        case .systemLarge, .systemExtraLarge:
            LargeStatusView(snapshot: snapshot, isStale: entry.isStale)
        default:
            SmallStatusView(snapshot: snapshot, isStale: entry.isStale)
        }
    }

    @ViewBuilder
    private var signedOut: some View {
        switch family {
        case .accessoryInline:
            Label("Vigie : connectez-vous", systemImage: "waveform.path.ecg")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "waveform.path.ecg")
                    .font(.title3.weight(.semibold))
            }
            .accessibilityLabel("Vigie : connectez-vous dans l'app")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Vigie", systemImage: "waveform.path.ecg")
                    .font(.headline)
                Text("Connectez-vous dans l'app")
                    .font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(WidgetPalette.accent)
                Spacer(minLength: 0)
                Text("Vigie")
                    .font(.headline)
                Text("Connectez-vous dans Vigie pour suivre votre serveur Uptime Kuma.")
                    .font(.caption)
                    .foregroundStyle(WidgetPalette.muted)
                    .lineLimit(4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Éléments communs

/// Icône et phrase d'état global.
private struct StatusHeadline: View {
    let counts: StatusCounts
    var font: Font = .headline

    var body: some View {
        let level = StatusSummary.level(counts)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: level.symbolName)
                .foregroundStyle(WidgetPalette.color(for: level))
            Text(StatusSummary.headline(counts))
                .font(font)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// « kuma.exemple.fr · il y a 4 min », ou l'alerte de données anciennes.
private struct FreshnessFooter: View {
    let snapshot: StatusSnapshot
    let isStale: Bool
    var showsServer = true

    var body: some View {
        HStack(spacing: 4) {
            if isStale {
                Image(systemName: "clock.badge.exclamationmark")
                    .foregroundStyle(WidgetPalette.warning)
                Text("Données d'il y a \(Text(snapshot.generatedAt, style: .relative))")
                    .foregroundStyle(WidgetPalette.warning)
            } else {
                if showsServer {
                    Text(snapshot.serverName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("·")
                }
                Text(snapshot.generatedAt, style: .time)
            }
        }
        .font(.caption2)
        .foregroundStyle(WidgetPalette.muted)
        .lineLimit(1)
    }
}

/// Ligne d'une sonde : état, nom, temps de réponse.
private struct EntryRow: View {
    let entry: StatusSnapshot.Entry
    var showsUptime = false

    var body: some View {
        Link(destination: VigieLink.monitor(entry.id).url) {
            HStack(spacing: 6) {
                Image(systemName: entry.state.symbolName)
                    .font(.caption)
                    .foregroundStyle(WidgetPalette.color(for: entry.state))
                Text(entry.name)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(detail)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(entry.state == .up ? WidgetPalette.muted : WidgetPalette.color(for: entry.state))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        switch entry.state {
        case .up:
            var parts: [String] = []
            if let ping = entry.ping { parts.append(KumaFormat.ping(ping)) }
            if showsUptime, let uptime = entry.uptimeDay { parts.append(KumaFormat.percent(uptime)) }
            return parts.isEmpty ? entry.state.title : parts.joined(separator: " · ")
        default:
            return entry.state.title
        }
    }
}

/// Compteurs : en ligne, problèmes, en pause.
private struct CountsRow: View {
    let counts: StatusCounts

    var body: some View {
        HStack(spacing: 0) {
            column(value: counts.up, label: "En ligne", tint: WidgetPalette.success)
            column(value: counts.problems, label: "Problèmes", tint: counts.problems > 0 ? WidgetPalette.danger : nil)
            column(value: counts.paused + counts.maintenance, label: "En pause", tint: nil)
        }
    }

    private func column(value: Int, label: String, tint: Color?) -> some View {
        VStack(spacing: 1) {
            Text("\(value)")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(tint ?? .primary)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption2)
                .foregroundStyle(WidgetPalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Écran d'accueil

private struct SmallStatusView: View {
    let snapshot: StatusSnapshot
    let isStale: Bool

    var body: some View {
        let level = StatusSummary.level(snapshot.counts)
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: level.symbolName)
                .font(.title.weight(.semibold))
                .foregroundStyle(WidgetPalette.color(for: level))
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(StatusSummary.headline(snapshot.counts))
                .font(.headline)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
            Text("\(snapshot.counts.up) sur \(snapshot.counts.total) en ligne")
                .font(.caption)
                .foregroundStyle(WidgetPalette.muted)
            FreshnessFooter(snapshot: snapshot, isStale: isStale, showsServer: false)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumStatusView: View {
    let snapshot: StatusSnapshot
    let isStale: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                StatusHeadline(counts: snapshot.counts)
                Spacer(minLength: 0)
                Text("\(snapshot.counts.up) sur \(snapshot.counts.total) en ligne")
                    .font(.caption)
                    .foregroundStyle(WidgetPalette.muted)
                FreshnessFooter(snapshot: snapshot, isStale: isStale, showsServer: false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(snapshot.entries.prefix(4)) { entry in
                    EntryRow(entry: entry)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct LargeStatusView: View {
    let snapshot: StatusSnapshot
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatusHeadline(counts: snapshot.counts, font: .title3.weight(.semibold))
            CountsRow(counts: snapshot.counts)
                .padding(.vertical, 6)
                .background(WidgetPalette.sunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 7) {
                ForEach(snapshot.entries.prefix(StatusSnapshot.maximumEntries)) { entry in
                    EntryRow(entry: entry, showsUptime: true)
                }
            }
            Spacer(minLength: 0)
            FreshnessFooter(snapshot: snapshot, isStale: isStale)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Écran verrouillé

private struct CircularStatusView: View {
    let snapshot: StatusSnapshot

    var body: some View {
        let counts = snapshot.counts
        let level = StatusSummary.level(counts)
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: level.symbolName)
                    .font(.body.weight(.semibold))
                    .widgetAccentable()
                Text(counts.problems > 0 ? "\(counts.problems)" : "\(counts.up)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatusSummary.headline(counts))
    }
}

private struct RectangularStatusView: View {
    let snapshot: StatusSnapshot
    let isStale: Bool

    var body: some View {
        let counts = snapshot.counts
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: StatusSummary.level(counts).symbolName)
                    .widgetAccentable()
                Text(StatusSummary.headline(counts))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if let first = snapshot.entries.first, first.state.isProblem {
                Text(first.name)
                    .font(.caption)
                    .lineLimit(1)
            } else {
                Text("\(counts.up) sur \(counts.total) en ligne")
                    .font(.caption)
            }
            if isStale {
                Text("Données d'il y a \(Text(snapshot.generatedAt, style: .relative))")
                    .font(.caption2)
                    .lineLimit(1)
            } else {
                Text(snapshot.serverName)
                    .font(.caption2)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
    #Preview("Petit", as: .systemSmall) {
        StatusWidget()
    } timeline: {
        StatusEntry(date: .now, snapshot: .placeholder)
        StatusEntry(date: .now, snapshot: nil)
    }

    #Preview("Moyen", as: .systemMedium) {
        StatusWidget()
    } timeline: {
        StatusEntry(date: .now, snapshot: .placeholder)
    }

    #Preview("Grand", as: .systemLarge) {
        StatusWidget()
    } timeline: {
        StatusEntry(date: .now, snapshot: .placeholder)
        StatusEntry(date: .now.addingTimeInterval(7200), snapshot: .placeholder)
    }

    #Preview("Écran verrouillé", as: .accessoryRectangular) {
        StatusWidget()
    } timeline: {
        StatusEntry(date: .now, snapshot: .placeholder)
    }
#endif
