import SwiftUI

/// Changement d'état d'une sonde : passage en panne, retour en ligne…
struct EventRow: View {
    let event: Heartbeat
    /// Nom de la sonde, affiché dans la liste de tous les événements.
    var monitorName: String? = nil
    var showsDate = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Image(systemName: event.status.symbolName)
                .font(.body)
                .foregroundStyle(event.status.color)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(monitorName ?? event.status.title)
                        .font(.vgRowTitle)
                        .lineLimit(1)
                    Spacer(minLength: Spacing.xs)
                    Text(showsDate ? AppFormatters.dateTime(event.time) : AppFormatters.time(event.time))
                        .font(.vgCaption)
                        .foregroundStyle(Palette.muted)
                        .monospacedDigit()
                }
                if monitorName != nil {
                    Text(event.status.title)
                        .font(.vgCaption.weight(.semibold))
                        .foregroundStyle(event.status.color)
                }
                if !event.message.isEmpty {
                    Text(event.message)
                        .font(.vgCaption)
                        .foregroundStyle(Palette.muted)
                        .lineLimit(3)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
