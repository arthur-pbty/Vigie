import SwiftUI

/// Écran de connexion tant qu'aucun compte n'est enregistré, puis les
/// onglets.
struct RootView: View {
    @Environment(SessionStore.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @Environment(AppRouter.self) private var router

    var body: some View {
        Group {
            if session.account == nil {
                SignInView()
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }
        }
        .motion(value: session.account == nil)
        .preferredColorScheme(preferences.theme.colorScheme)
        .tint(preferences.accent.color)
        .onOpenURL { url in
            guard let link = VigieLink(url: url) else { return }
            router.open(link)
        }
    }
}

struct MainTabView: View {
    @Environment(SessionStore.self) private var session
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.selectedTab) {
            NavigationStack(path: $router.monitorsPath) {
                MonitorsView()
                    .navigationDestination(for: MonitorRoute.self) { route in
                        MonitorDetailView(monitorID: route.id)
                    }
            }
            .tabItem {
                Label("Sondes", systemImage: "waveform.path.ecg")
            }
            .badge(session.dashboard.counts.problems)
            .tag(AppTab.monitors)

            NavigationStack(path: $router.eventsPath) {
                EventsView()
                    .navigationDestination(for: MonitorRoute.self) { route in
                        MonitorDetailView(monitorID: route.id)
                    }
            }
            .tabItem {
                Label("Événements", systemImage: "list.bullet.rectangle")
            }
            .tag(AppTab.events)

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Réglages", systemImage: "gearshape")
            }
            .tag(AppTab.settings)
        }
    }
}

#if DEBUG
    #Preview("Connecté") {
        RootView()
            .environment(SessionStore.preview())
            .environment(PreferencesStore())
            .environment(AppRouter())
    }

    #Preview("Connexion") {
        RootView()
            .environment(SessionStore.preview(signedIn: false))
            .environment(PreferencesStore())
            .environment(AppRouter())
    }
#endif
