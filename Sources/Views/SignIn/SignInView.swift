import SwiftUI

/// Connexion à un serveur Uptime Kuma : adresse, identifiant, mot de passe,
/// et code de double authentification si le compte l'utilise.
struct SignInView: View {
    @Environment(SessionStore.self) private var session

    @State private var address = ""
    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var needsCode = false
    @State private var isSigningIn = false
    @State private var errorMessage: String?
    @State private var didPrefill = false
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case address, username, password, code
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    header
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    TextField("Adresse du serveur", text: $address, prompt: Text(verbatim: "https://kuma.exemple.fr"))
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .address)
                        .onSubmit { focus = .username }
                        .themedRow()
                } header: {
                    Text("Serveur Uptime Kuma")
                } footer: {
                    addressFooter
                }

                Section {
                    TextField("Identifiant", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .username)
                        .onSubmit { focus = .password }
                        .themedRow()
                    SecureField("Mot de passe", text: $password)
                        .textContentType(.password)
                        .submitLabel(needsCode ? .next : .go)
                        .focused($focus, equals: .password)
                        .onSubmit {
                            if needsCode {
                                focus = .code
                            } else {
                                submit()
                            }
                        }
                        .themedRow()
                    if needsCode {
                        TextField("Code à 6 chiffres", text: $code)
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                            .focused($focus, equals: .code)
                            .accessibilityLabel("Code de vérification")
                            .themedRow()
                    }
                } header: {
                    Text("Compte")
                } footer: {
                    Text(
                        needsCode
                            ? "Ce compte utilise la double authentification : saisissez le code affiché par votre application d'authentification."
                            : "Laissez vide si l'authentification est désactivée sur votre serveur."
                    )
                    .foregroundStyle(Palette.muted)
                }

                if let message = errorMessage ?? session.signInNotice {
                    Section {
                        InlineMessage(kind: .error, message: message)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    Button(action: submit) {
                        if isSigningIn {
                            HStack(spacing: Spacing.xs) {
                                ProgressView()
                                    .tint(Palette.onAccent)
                                Text("Connexion…")
                            }
                        } else {
                            Text("Se connecter")
                        }
                    }
                    .buttonStyle(.primary)
                    .disabled(serverAddress == nil || isSigningIn || (needsCode && code.count < 6))
                } footer: {
                    Text(
                        "Vigie se connecte directement à votre serveur, comme son interface web. Seul le jeton de session est conservé, dans le trousseau de cet iPhone ; votre mot de passe n'est jamais enregistré."
                    )
                    .foregroundStyle(Palette.muted)
                    .padding(.top, Spacing.xs)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            .themedList()
            .navigationTitle("Connexion")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .onAppear(perform: prefill)
            .onChange(of: address) { _, _ in resetCode() }
            .onChange(of: username) { _, _ in resetCode() }
        }
    }

    private var header: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "waveform.path.ecg.rectangle.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Vigie")
                .font(.vgDisplay)
            Text("L'état de votre serveur Uptime Kuma, sur votre iPhone.")
                .font(.vgSupporting)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.l)
    }

    @ViewBuilder
    private var addressFooter: some View {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // `verbatim` : un texte littéral est lu comme du Markdown, et ses
            // adresses deviendraient des liens.
            Text(verbatim: "La même adresse que l'interface web, par exemple https://kuma.exemple.fr ou http://192.168.1.10:3001.")
                .foregroundStyle(Palette.muted)
        } else if let server = serverAddress {
            Label {
                Text(verbatim: "Connexion à " + server.baseURL.absoluteString)
            } icon: {
                Image(systemName: server.baseURL.scheme == "https" ? "lock.fill" : "lock.open")
            }
            .foregroundStyle(Palette.muted)
        } else {
            Label(addressProblem, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.danger)
        }
    }

    private var serverAddress: ServerAddress? {
        try? ServerAddress(address)
    }

    private var addressProblem: String {
        do {
            _ = try ServerAddress(address)
            return ""
        } catch let error as ServerAddressError {
            return error.message
        } catch {
            return ServerAddressError.invalid.message
        }
    }

    private func prefill() {
        guard !didPrefill else { return }
        didPrefill = true
        address = session.lastAddress
        username = session.lastUsername
        focus = address.isEmpty ? .address : .password
    }

    private func resetCode() {
        needsCode = false
        code = ""
    }

    private func submit() {
        guard let server = serverAddress, !isSigningIn else { return }
        focus = nil
        isSigningIn = true
        errorMessage = nil
        Task {
            let outcome = await session.signIn(
                address: server,
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password,
                twoFactorCode: needsCode ? code : nil
            )
            isSigningIn = false
            switch outcome {
            case .signedIn:
                Haptics.success()
                password = ""
                code = ""
            case .twoFactorRequired:
                Haptics.warning()
                needsCode = true
                focus = .code
            case .failed(let message):
                Haptics.error()
                errorMessage = message
            }
        }
    }
}

#if DEBUG
    #Preview {
        SignInView()
            .environment(SessionStore.preview(signedIn: false))
    }
#endif
