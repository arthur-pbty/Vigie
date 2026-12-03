import SwiftUI

/// Onglet « Sondes » : l'état global, puis toutes les sondes, les problèmes
/// en premier.
struct MonitorsView: View {
    @Environment(SessionStore.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.openURL) private var openURL

    @State private var search = ""
    @State private var pendingPause: Monitor?
    @State private var actionError: String?

    /// Nombre de contrôles dans la barre de chaque ligne.
    private let barLength = 30

    var body: some View {
        let dashboard = session.dashboard
        let monitors = dashboard.monitors(matching: preferences.filter, search: search)

        List {
            if dashboard.hasMonitorList {
                Section {
                    StatusSummaryCard(counts: dashboard.counts, serverName: session.serverName)
                    ForEach(dashboard.activeMaintenances, id: \.id) { maintenance in
                        InlineMessage(kind: .info, title: "Maintenance en cours", message: maintenance.title)
                    }
                    if search.isEmpty {
                        filterBar(counts: dashboard.counts)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Design.horizontalPadding, bottom: Spacing.xs, trailing: Design.horizontalPadding))

                Section {
                    ForEach(monitors) { monitor in
                        NavigationLink(value: MonitorRoute(id: monitor.id)) {
                            MonitorRow(summary: MonitorSummary(monitor: monitor, dashboard: dashboard, barLength: barLength))
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            pauseButton(for: monitor)
                        }
                        .contextMenu {
                            pauseButton(for: monitor)
                            if let account = session.account {
                                Button {
                                    openURL(account.address.dashboardURL(monitorID: monitor.id))
                                } label: {
                                    Label("Ouvrir dans Uptime Kuma", systemImage: "safari")
                                }
                            }
                        }
                        .themedRow()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedList()
        .overlay {
            emptyState(dashboard: dashboard, isEmpty: monitors.isEmpty)
        }
        .navigationTitle("Sondes")
        .searchable(text: $search, prompt: "Nom, adresse, étiquette")
        .refreshable {
            await session.refresh()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ConnectionBanner()
        }
        .confirmationDialog(
            "Mettre en pause « \(pendingPause?.name ?? "") » ?",
            isPresented: Binding(get: { pendingPause != nil }, set: { if !$0 { pendingPause = nil } }),
            titleVisibility: .visible,
            presenting: pendingPause
        ) { monitor in
            Button("Mettre en pause", role: .destructive) {
                setPaused(true, monitor: monitor)
            }
        } message: { _ in
            Text("Les contrôles s'arrêtent et Uptime Kuma n'enverra plus d'alerte pour cette sonde jusqu'à sa reprise.")
        }
        .alert(
            "Action impossible",
            isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    // MARK: - Filtres

    private func filterBar(counts: StatusCounts) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                ForEach(MonitorFilter.allCases, id: \.self) { filter in
                    FilterChip(title: filter.title, count: count(of: filter, in: counts), isSelected: preferences.filter == filter) {
                        preferences.filter = filter
                    }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func count(of filter: MonitorFilter, in counts: StatusCounts) -> Int {
        switch filter {
        case .all: counts.total
        case .problems: counts.problems
        case .up: counts.up
        case .paused: counts.paused
        }
    }

    // MARK: - Pause

    @ViewBuilder
    private func pauseButton(for monitor: Monitor) -> some View {
        if monitor.isActive {
            Button {
                pendingPause = monitor
            } label: {
                Label("Pause", systemImage: "pause.fill")
            }
            .tint(Palette.muted)
        } else {
            Button {
                setPaused(false, monitor: monitor)
            } label: {
                Label("Reprendre", systemImage: "play.fill")
            }
            .tint(Palette.success)
        }
    }

    private func setPaused(_ paused: Bool, monitor: Monitor) {
        Task {
            do {
                try await session.setPaused(paused, monitorID: monitor.id)
                Haptics.success()
            } catch {
                Haptics.error()
                actionError = SessionStore.message(for: error)
            }
        }
    }

    // MARK: - États vides

    @ViewBuilder
    private func emptyState(dashboard: DashboardState, isEmpty: Bool) -> some View {
        if !dashboard.hasMonitorList {
            switch session.phase {
            case .offline(let message):
                EmptyStateView(symbol: "wifi.exclamationmark", title: "Serveur injoignable", message: message, actionTitle: "Réessayer") {
                    Task { await session.refresh() }
                }
            default:
                VStack(spacing: Spacing.s) {
                    ProgressView()
                    Text("Connexion à \(session.serverName)…")
                        .font(.vgSupporting)
                        .foregroundStyle(Palette.muted)
                }
            }
        } else if isEmpty {
            if !search.isEmpty {
                ContentUnavailableView.search(text: search)
            } else if dashboard.monitors.isEmpty {
                EmptyStateView(
                    symbol: "plus.circle",
                    title: "Aucune sonde",
                    message: "Ajoutez vos sondes depuis l'interface web d'Uptime Kuma : elles apparaîtront ici aussitôt."
                )
            } else if preferences.filter == .problems {
                EmptyStateView(symbol: "checkmark.seal", title: "Aucun problème", message: "Toutes les sondes actives répondent normalement.")
            } else {
                EmptyStateView(symbol: "line.3.horizontal.decrease.circle", title: "Aucune sonde", message: "Aucune sonde ne correspond à ce filtre.")
            }
        }
    }
}

#if DEBUG
    #Preview("En direct") {
        NavigationStack {
            MonitorsView()
        }
        .environment(SessionStore.preview())
        .environment(PreferencesStore())
    }

    #Preview("Hors ligne") {
        NavigationStack {
            MonitorsView()
        }
        .environment(SessionStore.preview(phase: .offline(KumaConnectionError.unreachable.message)))
        .environment(PreferencesStore())
    }

    #Preview("Grand texte") {
        NavigationStack {
            MonitorsView()
        }
        .environment(SessionStore.preview())
        .environment(PreferencesStore())
        .dynamicTypeSize(.accessibility3)
    }
#endif
