import SwiftUI
import UIKit

// MARK: - Typographie

/// Échelle typographique. Tout passe par les styles de texte du système, donc
/// tout suit Dynamic Type.
///
/// - SF Pro pour la lecture ;
/// - SF Pro Rounded pour les valeurs chiffrées (temps de réponse,
///   disponibilité, compteurs), toujours en chiffres à chasse fixe pour que
///   les mises à jour en direct ne fassent pas bouger la mise en page.
extension Font {
    /// Grande valeur d'un écran : l'état global.
    static let vgDisplay = Font.system(.title, design: .rounded, weight: .bold)
    /// Valeur d'une carte de mesures.
    static let vgMetric = Font.system(.title2, design: .rounded, weight: .bold)
    /// Valeur secondaire, dans une ligne ou une petite carte.
    static let vgMetricSmall = Font.system(.subheadline, design: .rounded, weight: .semibold)
    /// Titre de section dans un écran défilant.
    static let vgSectionTitle = Font.title3.weight(.semibold)
    /// Titre d'une carte ou d'un bloc.
    static let vgCardTitle = Font.headline
    /// Nom d'une sonde dans une ligne.
    static let vgRowTitle = Font.body.weight(.medium)
    /// Libellés d'action et de puces.
    static let vgLabel = Font.subheadline.weight(.semibold)
    /// Texte d'accompagnement.
    static let vgSupporting = Font.subheadline
    /// Légendes, détails d'une ligne.
    static let vgCaption = Font.caption
    /// Petit titre au-dessus d'un groupe.
    static let vgOverline = Font.footnote.weight(.semibold)
    /// Mentions annexes.
    static let vgFootnote = Font.caption2
}

// MARK: - Espacements, rayons, dimensions

/// Espacements sur une grille de 4 points.
enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Rayons, toujours en courbe continue (`style: .continuous`).
enum Radius {
    static let xs: CGFloat = 6
    static let s: CGFloat = 10
    static let m: CGFloat = 14
    static let l: CGFloat = 22
}

/// Valeurs de mise en page partagées par les écrans.
enum Design {
    /// Zone tactile minimale (Human Interface Guidelines).
    static let minTapSize: CGFloat = 44
    static let cardCornerRadius = Radius.l
    /// Marge latérale des écrans, alignée sur les grands titres.
    static let horizontalPadding = Spacing.m
    /// Écart entre deux sections d'un écran.
    static let sectionSpacing = Spacing.xl
    static let cardPadding = Spacing.m
}

// MARK: - Mouvement

/// Animations de l'app : rapides, sans rebond appuyé. Avec « Réduire les
/// animations », les déplacements sont remplacés par un fondu bref.
enum Motion {
    static let quick = Animation.snappy(duration: 0.22)
    static let standard = Animation.snappy(duration: 0.32)

    @MainActor
    static func adaptive(_ animation: Animation) -> Animation {
        UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.15) : animation
    }

    /// `withAnimation` qui respecte « Réduire les animations ».
    @MainActor
    static func animate<Result>(_ animation: Animation = standard, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(adaptive(animation), body)
    }
}

extension View {
    /// `.animation(_:value:)` qui respecte « Réduire les animations ».
    func motion<V: Equatable>(_ animation: Animation = Motion.standard, value: V) -> some View {
        modifier(AdaptiveAnimation(animation: animation, value: value))
    }
}

private struct AdaptiveAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? .easeInOut(duration: 0.15) : animation, value: value)
    }
}
