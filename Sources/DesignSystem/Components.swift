import SwiftUI

// MARK: - Surfaces

/// Carte : surface claire cernée d'un filet, sans ombre. La profondeur vient
/// du contraste entre le fond de l'écran et la surface.
struct CardBackground: ViewModifier {
    var padding: CGFloat = Design.cardPadding
    var radius: CGFloat = Design.cardCornerRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background(Palette.surface, in: shape)
            .overlay(shape.strokeBorder(Palette.hairline, lineWidth: 0.5))
    }
}

extension View {
    func cardBackground(padding: CGFloat = Design.cardPadding, radius: CGFloat = Design.cardCornerRadius) -> some View {
        modifier(CardBackground(padding: padding, radius: radius))
    }

    /// Surface flottante au-dessus du contenu (bandeau de connexion) :
    /// Liquid Glass à partir d'iOS 26, matériau translucide avant.
    @ViewBuilder
    func floatingSurface(cornerRadius: CGFloat = Radius.m) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Palette.hairline, lineWidth: 0.5))
        }
    }

    /// Fond des listes et formulaires natifs, accordé au reste de l'app.
    func themedList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
    }

    /// Fond d'une ligne de liste ou de formulaire.
    func themedRow() -> some View {
        listRowBackground(Palette.surface)
    }
}

// MARK: - Boutons

/// Action principale, remplie de l'accent.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fill: Color? = nil
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        configuration.label
            .font(.headline)
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 50)
            .background(fill.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint), in: shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
            .contentShape(shape)
    }
}

/// Action secondaire : teinte légère de l'accent ou d'une couleur donnée.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var tint: Color? = nil
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        let base = tint ?? Color.accentColor
        configuration.label
            .font(.vgLabel)
            .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
            .padding(.horizontal, Spacing.m)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: Design.minTapSize)
            .background(base.opacity(configuration.isPressed ? 0.2 : 0.12), in: shape)
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
            .contentShape(shape)
    }
}

/// Carte ou ligne entière touchable : léger enfoncement à l'appui.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .motion(Motion.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

// MARK: - Libellés

/// Libellé de réglage, à la manière de l'app Réglages : icône dans un carré
/// arrondi de couleur.
struct SettingsLabelStyle: LabelStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.s) {
            configuration.icon
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.onAccent)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            configuration.title
        }
    }
}

extension LabelStyle where Self == SettingsLabelStyle {
    static func settings(_ tint: Color) -> SettingsLabelStyle { SettingsLabelStyle(tint: tint) }
}

// MARK: - Puces et pastilles

/// Puce de filtre, sélectionnable, avec un compteur.
struct FilterChip: View {
    let title: String
    var count: Int? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            Motion.animate(Motion.quick, action)
        } label: {
            HStack(spacing: Spacing.xxs + 2) {
                Text(title)
                if let count {
                    Text("\(count)")
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Palette.onAccent.opacity(0.85) : Palette.muted)
                }
            }
            .font(.vgLabel)
            .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
            .padding(.horizontal, Spacing.s + 2)
            .frame(minHeight: 36)
            .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.sunken), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.pressable)
        .frame(minHeight: Design.minTapSize)
        .accessibilityLabel(count.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Pastille d'information courte : « 182 ms », « en pause ».
struct Pill: View {
    let text: String
    var symbol: String? = nil
    var tint: Color? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol)
                    .imageScale(.small)
            }
            Text(text)
                .monospacedDigit()
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint ?? Palette.muted)
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, 3)
        .background(tint.map { AnyShapeStyle($0.opacity(0.13)) } ?? AnyShapeStyle(Palette.sunken), in: Capsule())
    }
}

// MARK: - État des sondes

/// Icône d'état : symbole plein dans la couleur de l'état.
struct StatusIcon: View {
    let state: MonitorState
    var font: Font = .title3

    var body: some View {
        Image(systemName: state.symbolName)
            .font(font)
            .foregroundStyle(state.color)
            .accessibilityLabel(state.title)
    }
}

/// Pastille d'état : « En panne », « En ligne ».
struct StatusPill: View {
    let state: MonitorState

    var body: some View {
        Pill(text: state.title, symbol: state.symbolName, tint: state.color)
            .accessibilityElement(children: .combine)
    }
}

/// Barre de battements, comme dans l'interface web d'Uptime Kuma : une case
/// par contrôle, les plus récents à droite, des cases vides à gauche si
/// l'historique est court.
struct HeartbeatBarView: View {
    let slots: [HeartbeatStatus?]
    var height: CGFloat = 14

    var body: some View {
        Canvas { context, size in
            let count = slots.count
            guard count > 0 else { return }
            let gap: CGFloat = count > 40 ? 1.5 : 2.5
            let width = max(1, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            for (index, status) in slots.enumerated() {
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: size.height)
                let path = Path(roundedRect: rect, cornerRadius: min(width / 2, 3))
                context.fill(path, with: .color(status?.color ?? Palette.sunken))
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        let beats = slots.compactMap { $0 }
        guard !beats.isEmpty else { return "Aucun contrôle récent" }
        let failures = beats.filter { $0 == .down }.count
        let pending = beats.filter { $0 == .pending }.count
        var parts = ["\(beats.count) derniers contrôles"]
        parts.append(failures == 0 ? "aucune panne" : "\(failures) en panne")
        if pending > 0 { parts.append("\(pending) en attente") }
        if let last = beats.last { parts.append("dernier : \(last.title.lowercased())") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Messages

/// Message dans le flux de l'écran. Toujours une icône en plus de la
/// couleur, pour ne pas reposer sur la couleur seule.
struct InlineMessage: View {
    enum Kind {
        case info, success, warning, error

        var tint: Color {
            switch self {
            case .info: Palette.info
            case .success: Palette.success
            case .warning: Palette.warning
            case .error: Palette.danger
            }
        }

        var symbol: String {
            switch self {
            case .info: "info.circle.fill"
            case .success: "checkmark.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .error: "xmark.octagon.fill"
            }
        }
    }

    let kind: Kind
    var title: String? = nil
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: kind.symbol)
                .foregroundStyle(kind.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.vgLabel)
                }
                Text(message)
                    .font(.vgSupporting)
                    .foregroundStyle(title == nil ? Color.primary : Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.m - 2)
        .background(kind.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Valeurs

/// Une valeur et son libellé, en colonne, pour les bandeaux de chiffres.
struct MetricColumn: View {
    let value: String
    let label: String
    var tint: Color? = nil

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.vgMetricSmall)
                .monospacedDigit()
                .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(label)
                .font(.vgCaption)
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Séparateur vertical entre deux `MetricColumn`.
struct MetricDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: 0.5, height: 32)
            .accessibilityHidden(true)
    }
}

// MARK: - États vides

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.tint)
                .frame(width: 64, height: 64)
                .background(Color.accentColor.opacity(0.1), in: Circle())
                .accessibilityHidden(true)

            VStack(spacing: Spacing.xs - 2) {
                Text(title)
                    .font(.vgCardTitle)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.vgSupporting)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                    .padding(.top, Spacing.xxs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxl)
        .padding(.horizontal, Spacing.l)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Titres

/// Titre de section d'un écran défilant, avec un détail à droite.
struct SectionHeader: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(title)
                .font(.vgSectionTitle)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.xs)
            if let detail {
                Text(detail)
                    .font(.vgSupporting)
                    .foregroundStyle(Palette.muted)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }
}
