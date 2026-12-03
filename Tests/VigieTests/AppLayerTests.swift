import Foundation
import Testing

@testable import Vigie

/// Couche propre à l'iPhone : navigation, dates, réglages et stockage
/// partagé avec le widget. Le cœur (protocole, modèles, session) est testé
/// à part avec SwiftPM (`swift test`).
@Suite(.serialized)
@MainActor
struct AppLayerTests {
    // MARK: - Liens du widget

    @Test("Un lien vers une sonde ouvre sa fiche dans l'onglet Sondes")
    func monitorLinkOpensItsDetail() throws {
        let router = AppRouter()
        router.selectedTab = .settings

        let url = try #require(URL(string: "vigie://monitor/12"))
        router.open(try #require(VigieLink(url: url)))

        #expect(router.selectedTab == .monitors)
        #expect(router.monitorsPath == [MonitorRoute(id: 12)])
    }

    @Test("Les liens généraux reviennent à la racine de l'onglet")
    func generalLinksResetTheTab() {
        let router = AppRouter()
        router.monitorsPath = [MonitorRoute(id: 3)]
        router.eventsPath = [MonitorRoute(id: 4)]

        router.open(.events)
        #expect(router.selectedTab == .events)
        #expect(router.eventsPath.isEmpty)

        router.open(.monitors)
        #expect(router.selectedTab == .monitors)
        #expect(router.monitorsPath.isEmpty)
    }

    // MARK: - Dates

    @Test("Les jours récents sont nommés, les autres écrits en entier")
    func dayTitles() throws {
        let calendar = Calendar.current
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 15)))
        let yesterday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 23)))
        let tuesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9)))
        let lastYear = try #require(calendar.date(from: DateComponents(year: 2024, month: 3, day: 5, hour: 12)))

        #expect(AppFormatters.dayTitle(now, now: now, calendar: calendar) == "Aujourd'hui")
        #expect(AppFormatters.dayTitle(yesterday, now: now, calendar: calendar) == "Hier")
        #expect(AppFormatters.dayTitle(tuesday, now: now, calendar: calendar) == "Mardi 1 décembre")
        #expect(AppFormatters.dayTitle(lastYear, now: now, calendar: calendar) == "5 mars 2024")
    }

    @Test("Seule la première lettre passe en majuscule")
    func capitalizedFirst() {
        #expect("mardi 1 décembre".capitalizedFirst == "Mardi 1 décembre")
        #expect("".capitalizedFirst == "")
        #expect("éCLAIR".capitalizedFirst == "ÉCLAIR")
    }

    // MARK: - Réglages

    @Test("Le thème, l'accent et le filtre sont retrouvés au lancement suivant")
    func preferencesPersist() throws {
        let suite = "vigie-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = PreferencesStore(defaults: defaults)
        #expect(first.theme == .system)
        #expect(first.accent == .indigo)
        #expect(first.filter == .all)
        first.theme = .dark
        first.accent = .orange
        first.filter = .problems

        let second = PreferencesStore(defaults: defaults)
        #expect(second.theme == .dark)
        #expect(second.accent == .orange)
        #expect(second.filter == .problems)
    }

    // MARK: - Widget

    @Test("L'instantané du widget survit à un aller-retour dans le stockage partagé")
    func snapshotRoundTrip() throws {
        let previous = SnapshotStore.load()
        defer {
            if let previous {
                SnapshotStore.save(previous)
            } else {
                SnapshotStore.clear()
            }
        }
        // Secondes entières : les dates font l'aller-retour JSON à l'identique.
        let now = Date(timeIntervalSince1970: 1_796_327_052)
        let snapshot = StatusSnapshot(dashboard: PreviewSamples.dashboard(now: now), serverName: "kuma.exemple.fr", generatedAt: now)

        SnapshotStore.save(snapshot)
        #expect(SnapshotStore.load() == snapshot)
        #expect(snapshot.entries.first?.state == .down)
        #expect(snapshot.entries.count <= StatusSnapshot.maximumEntries)

        SnapshotStore.clear()
        #expect(SnapshotStore.load() == nil)
    }

    @Test("Les aperçus disposent d'une session connectée, sans réseau")
    func previewSessionIsReady() {
        let session = SessionStore.preview()
        #expect(session.account != nil)
        #expect(session.isSynchronized)
        #expect(session.dashboard.counts.down == 1)
    }
}
