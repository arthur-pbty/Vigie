import SwiftUI

/// Onglet « Réglages » : le serveur, la connexion, l'apparence, le widget
/// et la déconnexion.
struct SettingsView: View {
    @Environment(SessionStore.self) private var session
    @Environment(PreferencesStore.self) private var preferences
    @State private var confirmingSignOut = false
    @State private var isReconnecting = false

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            serverSection
            connectionSection

            Section("Apparence") {
                Picker(selection: $preferences.theme) {
                    ForEach(ThemePreference.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                } label: {
                    Label("Thème", systemImage: "circle.lefthalf.filled")
                        .labelStyle(.settings(Palette.muted))
                }
                .themedRow()

                VStack(alignment: .leading, spacing: Spacing.s) {
                    Label("Couleur d'accent", systemImage: "paintpalette.fill")
                        .labelStyle(.settings(preferences.accent.color))
                    HStack(spacing: Spacing.s) {
                        ForEach(AccentTheme.allCases) { accent in
                            accentSwatch(accent, isSelected: preferences.accent == accent) {
                                preferences.accent = accent
                            }
                        }
                    }
                }
                .padding(.vertical, Spacing.xxs)
                .themedRow()
            }

            Section {
                Label {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Widget Vigie")
                        Text(
                            "Ajoutez-le à l'écran d'accueil ou à l'écran verrouillé pour voir l'état de vos sondes d'un coup d'œil. Il se met à jour dès que vous ouvrez Vigie, puis quand iOS le permet, en général toutes les 15 à 30 minutes."
                        )
                        .font(.vgCaption)
                        .foregroundStyle(Palette.muted)
                    }
                } icon: {
                    Image(systemName: "square.grid.2x2.fill")
                }
                .labelStyle(.settings(Palette.info))
                .themedRow()
            } header: {
                Text("Widget")
            } footer: {
                Text("Pour les mises à jour en arrière-plan, gardez « Actualisation en arrière-plan » activée pour Vigie dans les Réglages d'iOS.")
                    .foregroundStyle(Palette.muted)
            }

            Section {
                Button(role: .destructive) {
                    confirmingSignOut = true
                } label: {
                    Label("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right")
                        .foregroundStyle(Palette.danger)
                }
                .themedRow()
            } footer: {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(
                        "Vigie ne parle qu'à votre serveur : aucune donnée n'est envoyée ailleurs. Le jeton de session est rangé dans le trousseau de cet iPhone ; votre mot de passe n'est jamais enregistré."
                    )
                    Text("Vigie \(AppInfo.versionDescription)")
                }
                .foregroundStyle(Palette.muted)
                .padding(.top, Spacing.xs)
            }
        }
        .themedList()
        .navigationTitle("Réglages")
        .confirmationDialog(
            "Se déconnecter de \(session.serverName) ?",
            isPresented: $confirmingSignOut,
            titleVisibility: .visible
        ) {
            Button("Se déconnecter", role: .destructive) {
                // La session prévient aussi le widget, qui est vidé.
                session.signOut()
            }
        } message: {
            Text("Le jeton de session sera effacé de cet iPhone : il faudra saisir à nouveau votre mot de passe.")
        }
    }

    // MARK: - Serveur

    private var serverSection: some View {
        Section("Serveur") {
            if let account = session.account {
                LabeledContent("Adresse") {
                    Text(account.address.displayName)
                        .textSelection(.enabled)
                }
                .themedRow()
                LabeledContent("Compte", value: account.username ?? "Sans authentification")
                    .themedRow()
                LabeledContent("Uptime Kuma", value: session.dashboard.serverInfo?.version ?? "—")
                    .themedRow()
                if let update = session.dashboard.serverInfo?.availableUpdate {
                    InlineMessage(kind: .info, title: "Mise à jour disponible", message: "Uptime Kuma \(update) est disponible pour votre serveur.")
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                Link(destination: account.address.baseURL) {
                    Label("Ouvrir l'interface web", systemImage: "safari")
                }
                .themedRow()
            }
        }
    }

    // MARK: - Connexion

    private var connectionSection: some View {
        Section {
            LabeledContent("État") {
                HStack(spacing: Spacing.xs) {
                    Circle()
                        .fill(phaseColor)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(phaseTitle)
                }
            }
            .themedRow()
            if let lastUpdate = session.lastUpdate {
                LabeledContent("Dernières données") {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(KumaFormat.relative(lastUpdate, now: context.date).capitalizedFirst)
                    }
                }
                .themedRow()
            }
            Button {
                reconnect()
            } label: {
                HStack {
                    Label("Se reconnecter", systemImage: "arrow.clockwise")
                    Spacer()
                    if isReconnecting {
                        ProgressView()
                    }
                }
            }
            .disabled(isReconnecting)
            .themedRow()
        } header: {
            Text("Connexion")
        } footer: {
            if case .offline(let message) = session.phase {
                Text(message)
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    private var phaseTitle: String {
        switch session.phase {
        case .live: "En direct"
        case .connecting: "Connexion…"
        case .offline: "Hors ligne"
        case .idle: "En veille"
        }
    }

    private var phaseColor: Color {
        switch session.phase {
        case .live: Palette.success
        case .connecting: Palette.info
        case .offline: Palette.warning
        case .idle: Palette.muted
        }
    }

    private func reconnect() {
        isReconnecting = true
        Task {
            await session.refresh()
            isReconnecting = false
        }
    }

    // MARK: - Couleur d'accent

    private func accentSwatch(_ accent: AccentTheme, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(accent.color)
                .frame(width: 30, height: 30)
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.onAccent)
                    }
                }
                .frame(minWidth: Design.minTapSize, minHeight: Design.minTapSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accent.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
    #Preview {
        NavigationStack {
            SettingsView()
        }
        .environment(SessionStore.preview())
        .environment(PreferencesStore())
    }
#endif
