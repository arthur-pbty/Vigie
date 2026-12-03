import SwiftUI

/// Ligne de la liste des sondes : état, nom, cible, temps de réponse,
/// disponibilité sur 24 heures et derniers contrôles.
struct MonitorRow: View {
    let summary: MonitorSummary

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            StatusIcon(state: summary.state, font: .title3)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: Spacing.xxs + 2) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(summary.name)
                        .font(.vgRowTitle)
                        .lineLimit(1)
                    Spacer(minLength: Spacing.xs)
                    trailingValue
                }
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(summary.subtitle)
                        .font(.vgCaption)
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: Spacing.xs)
                    if let uptime = summary.uptimeDay, summary.state != .paused {
                        Text(KumaFormat.percent(uptime))
                            .font(.vgCaption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(uptime < 0.99 ? Palette.warning : Palette.muted)
                    }
                }
                if let message = summary.message {
                    Text(message)
                        .font(.vgCaption)
                        .foregroundStyle(summary.state.color)
                        .lineLimit(2)
                }
                if !summary.slots.isEmpty {
                    HeartbeatBarView(slots: summary.slots, height: 12)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilityDescription)
    }

    @ViewBuilder
    private var trailingValue: some View {
        if summary.state == .paused {
            Pill(text: "En pause", symbol: "pause.fill")
        } else if let ping = summary.ping {
            Text(KumaFormat.ping(ping))
                .font(.vgMetricSmall)
                .monospacedDigit()
                .contentTransition(.numericText())
        } else if summary.state != .up {
            Text(summary.state.title)
                .font(.vgLabel)
                .foregroundStyle(summary.state.color)
        }
    }
}

/// Carte en tête de liste : l'état global et les compteurs.
struct StatusSummaryCard: View {
    let counts: StatusCounts
    let serverName: String

    var body: some View {
        let level = StatusSummary.level(counts)
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .center, spacing: Spacing.s) {
                Image(systemName: level.symbolName)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(level.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(StatusSummary.headline(counts))
                        .font(.vgSectionTitle)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    HStack(spacing: Spacing.xs) {
                        Text(serverName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        FreshnessLabel()
                    }
                    .font(.vgCaption)
                    .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: 0) {
                MetricColumn(value: "\(counts.up)", label: "En ligne", tint: counts.up > 0 ? Palette.success : nil)
                MetricDivider()
                MetricColumn(value: "\(counts.down)", label: "En panne", tint: counts.down > 0 ? Palette.danger : nil)
                MetricDivider()
                MetricColumn(value: "\(counts.pending)", label: "En attente", tint: counts.pending > 0 ? Palette.warning : nil)
                MetricDivider()
                MetricColumn(value: "\(counts.paused + counts.maintenance)", label: counts.maintenance > 0 ? "Pause, maint." : "En pause")
            }
        }
        .cardBackground()
    }
}

#if DEBUG
    #Preview("Lignes") {
        let dashboard = PreviewSamples.dashboard()
        List {
            ForEach(dashboard.monitors(matching: .all, search: "")) { monitor in
                MonitorRow(summary: MonitorSummary(monitor: monitor, dashboard: dashboard, barLength: 30))
            }
        }
        .environment(SessionStore.preview())
    }

    #Preview("Résumé") {
        StatusSummaryCard(counts: PreviewSamples.dashboard().counts, serverName: "kuma.exemple.fr")
            .padding()
            .background(Palette.canvas)
            .environment(SessionStore.preview())
    }
#endif
