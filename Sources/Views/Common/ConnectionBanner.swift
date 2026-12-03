import SwiftUI

/// Bandeau affiché quand les données ne sont plus en direct : connexion en
/// cours ou perdue. Les dernières données restent visibles dessous.
struct ConnectionBanner: View {
    @Environment(SessionStore.self) private var session
    @State private var isRetrying = false

    var body: some View {
        switch session.phase {
        case .offline(let message):
            banner(
                symbol: "wifi.exclamationmark",
                tint: Palette.warning,
                title: "Hors ligne",
                message: message
            ) {
                Button {
                    retry()
                } label: {
                    if isRetrying {
                        ProgressView()
                    } else {
                        Text("Réessayer")
                    }
                }
                .font(.vgLabel)
                .frame(minWidth: Design.minTapSize, minHeight: Design.minTapSize)
                .disabled(isRetrying)
            }
        case .connecting where session.dashboard.hasMonitorList:
            banner(symbol: "arrow.triangle.2.circlepath", tint: Palette.info, title: "Reconnexion…", message: nil) {
                ProgressView()
            }
        default:
            EmptyView()
        }
    }

    private func banner<Accessory: View>(
        symbol: String,
        tint: Color,
        title: String,
        message: String?,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.vgLabel)
                if let lastUpdate = session.lastUpdate {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text("Données d'il y a \(KumaFormat.duration(context.date.timeIntervalSince(lastUpdate)))")
                    }
                    .font(.vgCaption)
                    .foregroundStyle(Palette.muted)
                }
                if let message {
                    Text(message)
                        .font(.vgCaption)
                        .foregroundStyle(Palette.muted)
                        .lineLimit(3)
                }
            }
            Spacer(minLength: Spacing.xs)
            accessory()
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .floatingSurface()
        .padding(.horizontal, Design.horizontalPadding)
        .padding(.bottom, Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func retry() {
        isRetrying = true
        Task {
            await session.refresh()
            isRetrying = false
        }
    }
}

/// « En direct » ou l'âge des dernières données, mis à jour tout seul.
struct FreshnessLabel: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        HStack(spacing: Spacing.xxs + 2) {
            Circle()
                .fill(session.phase == .live ? Palette.success : Palette.muted)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            TimelineView(.periodic(from: .now, by: 15)) { context in
                Text(text(now: context.date))
            }
        }
        .font(.vgCaption)
        .foregroundStyle(Palette.muted)
    }

    private func text(now: Date) -> String {
        switch session.phase {
        case .live:
            return "En direct"
        case .connecting:
            return "Connexion…"
        case .idle, .offline:
            guard let lastUpdate = session.lastUpdate else { return "Hors ligne" }
            return "Mis à jour " + KumaFormat.relative(lastUpdate, now: now)
        }
    }
}
