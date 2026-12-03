import SwiftUI

/// Fiche d'une sonde : état et depuis quand, derniers contrôles, mesures,
/// temps de réponse, certificat, changements d'état et réglages.
struct MonitorDetailView: View {
    let monitorID: Int

    @Environment(SessionStore.self) private var session
    @Environment(\.openURL) private var openURL
    @State private var confirmingPause = false
    @State private var actionError: String?
    @State private var isLoadingEvents = false
    @State private var eventLimit = 10
    @State private var fetchedEventPages = 0
    @State private var serverHasMoreEvents = true

    private let barLength = 50
    private let eventPageSize = 25

    var body: some View {
        Group {
            if let monitor = session.dashboard.monitors[monitorID] {
                content(monitor)
            } else {
                ContentUnavailableView(
                    "Sonde introuvable",
                    systemImage: "questionmark.circle",
                    description: Text("Cette sonde a été supprimée ou n'est pas encore chargée.")
                )
            }
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ monitor: Monitor) -> some View {
        let dashboard = session.dashboard
        let state = dashboard.state(of: monitor.id)
        return ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing - Spacing.xs) {
                header(monitor, state: state, dashboard: dashboard)
                metrics(monitor, dashboard: dashboard)
                if monitor.type != "group", monitor.type != "push" {
                    ResponseTimeCard(monitorID: monitor.id)
                }
                certificateSection(monitor, dashboard: dashboard)
                childrenSection(monitor, dashboard: dashboard)
                eventsSection(monitor, dashboard: dashboard)
                informationSection(monitor)
            }
            .padding(.horizontal, Design.horizontalPadding)
            .padding(.vertical, Spacing.m)
        }
        .refreshable {
            await session.refresh()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ConnectionBanner()
        }
        .navigationTitle(monitor.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                actionsMenu(monitor)
            }
        }
        .confirmationDialog(
            "Mettre en pause « \(monitor.name) » ?",
            isPresented: $confirmingPause,
            titleVisibility: .visible
        ) {
            Button("Mettre en pause", role: .destructive) {
                setPaused(true)
            }
        } message: {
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

    // MARK: - En-tête

    private func header(_ monitor: Monitor, state: MonitorState, dashboard: DashboardState) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .center, spacing: Spacing.s) {
                Image(systemName: state.symbolName)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(state.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title)
                        .font(.vgDisplay)
                        .foregroundStyle(state.color)
                    if let since = dashboard.statusSince(of: monitor.id) {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text("depuis \(KumaFormat.duration(context.date.timeIntervalSince(since)))")
                        }
                        .font(.vgSupporting)
                        .foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            if state.isProblem, let message = dashboard.latestBeat(of: monitor.id)?.message, !message.isEmpty {
                InlineMessage(kind: state == .down ? .error : .warning, title: "Dernier contrôle", message: message)
            }

            VStack(alignment: .leading, spacing: Spacing.xs) {
                HeartbeatBarView(slots: HeartbeatBar.slots(from: dashboard.beats(of: monitor.id), count: barLength), height: 22)
                HStack {
                    if let first = dashboard.beats(of: monitor.id).suffix(barLength).first {
                        Text(AppFormatters.time(first.time))
                    }
                    Spacer()
                    Text(monitor.interval.map(KumaFormat.interval) ?? "")
                    Spacer()
                    Text("maintenant")
                }
                .font(.vgFootnote)
                .foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            }
        }
        .cardBackground()
    }

    // MARK: - Mesures

    private func metrics(_ monitor: Monitor, dashboard: DashboardState) -> some View {
        let latestPing = dashboard.state(of: monitor.id) == .up ? dashboard.latestBeat(of: monitor.id)?.ping : nil
        return VStack(spacing: Spacing.m) {
            if monitor.type != "group", monitor.type != "push" {
                HStack(spacing: 0) {
                    MetricColumn(value: KumaFormat.ping(latestPing), label: "Réponse")
                    MetricDivider()
                    MetricColumn(value: KumaFormat.ping(dashboard.averagePing(of: monitor.id)), label: "Moyenne 24 h")
                }
                Divider()
            }
            HStack(spacing: 0) {
                uptimeColumn(dashboard.uptime(of: monitor.id, period: .day), label: "Dispo. 24 h")
                MetricDivider()
                uptimeColumn(dashboard.uptime(of: monitor.id, period: .month), label: "30 jours")
                MetricDivider()
                uptimeColumn(dashboard.uptime(of: monitor.id, period: .year), label: "1 an")
            }
        }
        .cardBackground()
    }

    private func uptimeColumn(_ value: Double?, label: String) -> some View {
        let tint: Color? = value.map { $0 < 0.95 ? Palette.danger : ($0 < 0.99 ? Palette.warning : Palette.success) }
        return MetricColumn(value: KumaFormat.percent(value), label: label, tint: tint)
    }

    // MARK: - Certificat et domaine

    @ViewBuilder
    private func certificateSection(_ monitor: Monitor, dashboard: DashboardState) -> some View {
        let certificate = dashboard.certificate(of: monitor.id)
        let domain = dashboard.domainExpiry(of: monitor.id)
        if certificate != nil || domain != nil {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let certificate {
                    expiryRow(
                        symbol: certificate.isValid ? "lock.fill" : "lock.slash.fill",
                        title: "Certificat TLS",
                        status: certificate.isValid ? "Valide" : "Invalide",
                        daysRemaining: certificate.isValid ? certificate.daysRemaining : -1,
                        date: certificate.validTo,
                        detail: certificate.issuer.map { "Émis par \($0)" }
                    )
                }
                if certificate != nil, domain != nil {
                    Divider()
                }
                if let domain {
                    expiryRow(
                        symbol: "globe",
                        title: "Nom de domaine",
                        status: domain.daysRemaining < 0 ? "Expiré" : "Enregistré",
                        daysRemaining: domain.daysRemaining,
                        date: domain.date,
                        detail: nil
                    )
                }
            }
            .cardBackground()
        }
    }

    private func expiryRow(symbol: String, title: String, status: String, daysRemaining: Int?, date: Date?, detail: String?) -> some View {
        let tint: Color =
            switch daysRemaining {
            case .some(let days) where days < 0: Palette.danger
            case .some(let days) where days <= 14: Palette.warning
            default: Palette.success
            }
        return HStack(alignment: .top, spacing: Spacing.s) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(title)
                        .font(.vgCardTitle)
                    Spacer()
                    Pill(text: status, tint: tint)
                }
                if let daysRemaining, daysRemaining >= 0 {
                    Text(Self.expiryText(daysRemaining: daysRemaining, date: date))
                        .font(.vgSupporting)
                        .foregroundStyle(daysRemaining <= 14 ? tint : Palette.muted)
                }
                if let detail {
                    Text(detail)
                        .font(.vgCaption)
                        .foregroundStyle(Palette.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// « Expire dans 45 jours · 17 janv. 2027 ».
    private static func expiryText(daysRemaining: Int, date: Date?) -> String {
        let days = "Expire dans " + KumaFormat.days(daysRemaining)
        guard let date else { return days }
        return days + " · " + AppFormatters.shortDate(date)
    }

    // MARK: - Groupe

    @ViewBuilder
    private func childrenSection(_ monitor: Monitor, dashboard: DashboardState) -> some View {
        let children = dashboard.children(of: monitor.id)
        if !children.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                SectionHeader(title: "Sondes du groupe", detail: "\(children.count)")
                VStack(spacing: 0) {
                    ForEach(children) { child in
                        NavigationLink(value: MonitorRoute(id: child.id)) {
                            MonitorRow(summary: MonitorSummary(monitor: child, dashboard: dashboard, barLength: 24))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if child.id != children.last?.id {
                            Divider()
                                .padding(.vertical, Spacing.xs)
                        }
                    }
                }
                .cardBackground()
            }
        }
    }

    // MARK: - Événements

    private func eventsSection(_ monitor: Monitor, dashboard: DashboardState) -> some View {
        let events = dashboard.events(of: monitor.id)
        let canFetchMore = session.supportsServerHistory && serverHasMoreEvents
        return VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Changements d'état")
            VStack(alignment: .leading, spacing: 0) {
                if events.isEmpty {
                    Text(isLoadingEvents ? "Chargement…" : "Aucun changement d'état récent.")
                        .font(.vgSupporting)
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(Array(events.prefix(eventLimit).enumerated()), id: \.offset) { index, event in
                        if index > 0 {
                            Divider()
                                .padding(.vertical, Spacing.xs)
                        }
                        EventRow(event: event, showsDate: true)
                    }
                }
                if events.count > eventLimit || canFetchMore {
                    Button {
                        showMoreEvents(available: events.count)
                    } label: {
                        if isLoadingEvents {
                            ProgressView()
                        } else {
                            Text("Afficher plus")
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(isLoadingEvents || (events.count <= eventLimit && session.phase != .live))
                    .padding(.top, Spacing.s)
                }
            }
            .cardBackground()
        }
        .task(id: session.phase == .live && session.supportsServerHistory) {
            // Uptime Kuma 2.x n'envoie pas l'historique à la connexion : la
            // première page est chargée à l'ouverture de la fiche.
            // En cas d'échec, pas d'alerte : le bouton « Afficher plus » reste.
            guard session.phase == .live, session.supportsServerHistory, fetchedEventPages == 0 else { return }
            await fetchEventPage(reportsErrors: false)
        }
    }

    private func showMoreEvents(available: Int) {
        if available > eventLimit {
            eventLimit += eventPageSize
            return
        }
        Task {
            await fetchEventPage(reportsErrors: true)
            eventLimit += eventPageSize
        }
    }

    private func fetchEventPage(reportsErrors: Bool) async {
        guard !isLoadingEvents else { return }
        isLoadingEvents = true
        defer { isLoadingEvents = false }
        do {
            let received = try await session.loadEvents(
                monitorID: monitorID,
                offset: fetchedEventPages * eventPageSize,
                count: eventPageSize
            )
            fetchedEventPages += 1
            serverHasMoreEvents = received == eventPageSize
        } catch {
            if reportsErrors {
                actionError = SessionStore.message(for: error)
            }
        }
    }

    // MARK: - Informations

    private func informationSection(_ monitor: Monitor) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Informations")
            VStack(alignment: .leading, spacing: Spacing.s) {
                LabeledContent("Type", value: MonitorPresentation.typeLabel(monitor.type))
                if let target = MonitorPresentation.target(of: monitor) {
                    LabeledContent("Cible") {
                        Text(target)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                }
                if let interval = monitor.interval {
                    LabeledContent("Contrôles", value: KumaFormat.interval(interval))
                }
                if let keyword = monitor.keyword, monitor.type == "keyword" {
                    LabeledContent("Mot-clé", value: keyword)
                }
                if let description = monitor.description {
                    Text(description)
                        .font(.vgSupporting)
                        .foregroundStyle(Palette.muted)
                }
                if !monitor.tags.isEmpty {
                    FlowTags(tags: monitor.tags)
                }
            }
            .font(.vgSupporting)
            .cardBackground()

            if let account = session.account {
                Link(destination: account.address.dashboardURL(monitorID: monitor.id)) {
                    Label("Ouvrir dans Uptime Kuma", systemImage: "safari")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    // MARK: - Actions

    private func actionsMenu(_ monitor: Monitor) -> some View {
        Menu {
            if monitor.isActive {
                Button {
                    confirmingPause = true
                } label: {
                    Label("Mettre en pause", systemImage: "pause.fill")
                }
            } else {
                Button {
                    setPaused(false)
                } label: {
                    Label("Reprendre les contrôles", systemImage: "play.fill")
                }
            }
            if let account = session.account {
                Button {
                    openURL(account.address.dashboardURL(monitorID: monitor.id))
                } label: {
                    Label("Ouvrir dans Uptime Kuma", systemImage: "safari")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .frame(minWidth: Design.minTapSize, minHeight: Design.minTapSize)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Actions")
        .disabled(session.phase != .live)
    }

    private func setPaused(_ paused: Bool) {
        Task {
            do {
                try await session.setPaused(paused, monitorID: monitorID)
                Haptics.success()
            } catch {
                Haptics.error()
                actionError = SessionStore.message(for: error)
            }
        }
    }
}

/// Étiquettes d'une sonde, sur plusieurs lignes si besoin.
struct FlowTags: View {
    let tags: [MonitorTag]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xs) {
                pills
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                pills
            }
        }
    }

    @ViewBuilder
    private var pills: some View {
        ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in
            Pill(
                text: tag.value.map { "\(tag.name) : \($0)" } ?? tag.name,
                symbol: "tag.fill",
                tint: Color(kumaHex: tag.colorHex)
            )
        }
    }
}

#if DEBUG
    #Preview("En panne") {
        NavigationStack {
            MonitorDetailView(monitorID: PreviewSamples.Monitors.database)
        }
        .environment(SessionStore.preview())
        .environment(PreferencesStore())
    }

    #Preview("Site web") {
        NavigationStack {
            MonitorDetailView(monitorID: PreviewSamples.Monitors.website)
        }
        .environment(SessionStore.preview())
        .environment(PreferencesStore())
    }

    #Preview("Groupe, sombre") {
        NavigationStack {
            MonitorDetailView(monitorID: PreviewSamples.Monitors.home)
        }
        .environment(SessionStore.preview())
        .environment(PreferencesStore())
        .preferredColorScheme(.dark)
    }
#endif
