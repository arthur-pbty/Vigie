import SwiftUI

/// Onglet « Événements » : les changements d'état de toutes les sondes,
/// jour par jour, du plus récent au plus ancien.
struct EventsView: View {
    @Environment(SessionStore.self) private var session

    @State private var showsProblemsOnly = false
    @State private var loadedPages = 0
    @State private var hasMore = true
    @State private var isLoading = false
    @State private var loadError: String?

    private let pageSize = 50
    /// Événements affichés avant tout chargement : ceux reçus à la connexion.
    private let initialLimit = 150

    var body: some View {
        let dashboard = session.dashboard
        let events = dashboard.recentEvents(limit: initialLimit + loadedPages * pageSize)
            .filter { !showsProblemsOnly || $0.status == .down || $0.status == .pending }
        let days = EventDay.group(events, calendar: .current)

        List {
            ForEach(days) { day in
                Section(AppFormatters.dayTitle(day.day)) {
                    ForEach(Array(day.events.enumerated()), id: \.offset) { _, event in
                        row(for: event, dashboard: dashboard)
                    }
                }
            }
            if dashboard.hasMonitorList, session.supportsServerHistory, hasMore {
                Section {
                    loadMoreButton
                } footer: {
                    if let loadError {
                        Text(loadError)
                            .foregroundStyle(Palette.danger)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.insetGrouped)
        .themedList()
        .overlay {
            emptyState(dashboard: dashboard, isEmpty: events.isEmpty)
        }
        .navigationTitle("Événements")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Toggle(isOn: $showsProblemsOnly) {
                    Label("Problèmes seulement", systemImage: "exclamationmark.triangle")
                }
                .toggleStyle(.button)
                .accessibilityHint("N'affiche que les pannes et les sondes en attente")
            }
        }
        .refreshable {
            await session.refresh()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ConnectionBanner()
        }
        .task(id: session.phase == .live && session.supportsServerHistory) {
            // Uptime Kuma 2.x n'envoie pas l'historique à la connexion : la
            // première page est chargée à l'ouverture de l'onglet.
            guard session.phase == .live, session.supportsServerHistory, loadedPages == 0 else { return }
            await loadPage()
        }
    }

    @ViewBuilder
    private func row(for event: Heartbeat, dashboard: DashboardState) -> some View {
        if let monitor = dashboard.monitors[event.monitorID] {
            NavigationLink(value: MonitorRoute(id: monitor.id)) {
                EventRow(event: event, monitorName: monitor.name)
            }
            .themedRow()
        } else {
            EventRow(event: event, monitorName: "Sonde supprimée")
                .themedRow()
        }
    }

    private var loadMoreButton: some View {
        Button {
            loadMore()
        } label: {
            if isLoading {
                ProgressView()
            } else {
                Text("Charger plus d'événements")
            }
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(isLoading || session.phase != .live)
        .padding(.vertical, Spacing.xs)
    }

    private func loadMore() {
        Task { await loadPage() }
    }

    private func loadPage() async {
        guard !isLoading else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            // Les pages recoupent les événements reçus en direct : les
            // doublons sont écartés à la fusion.
            let received = try await session.loadEvents(monitorID: nil, offset: loadedPages * pageSize, count: pageSize)
            loadedPages += 1
            hasMore = received == pageSize
        } catch {
            loadError = SessionStore.message(for: error)
        }
    }

    @ViewBuilder
    private func emptyState(dashboard: DashboardState, isEmpty: Bool) -> some View {
        if !dashboard.hasMonitorList {
            if case .offline(let message) = session.phase {
                ContentUnavailableView("Serveur injoignable", systemImage: "wifi.exclamationmark", description: Text(message))
            } else {
                ProgressView()
            }
        } else if isEmpty {
            ContentUnavailableView(
                showsProblemsOnly ? "Aucun problème récent" : "Aucun événement",
                systemImage: showsProblemsOnly ? "checkmark.seal" : "list.bullet.rectangle",
                description: Text(
                    showsProblemsOnly
                        ? "Aucune panne parmi les derniers changements d'état."
                        : "Les changements d'état de vos sondes (pannes, retours en ligne) apparaîtront ici."
                )
            )
        }
    }
}

#if DEBUG
    #Preview("Événements") {
        NavigationStack {
            EventsView()
        }
        .environment(SessionStore.preview())
    }

    #Preview("Vide") {
        NavigationStack {
            EventsView()
        }
        .environment(SessionStore.preview(dashboard: DashboardState()))
    }
#endif
