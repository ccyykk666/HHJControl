import SwiftUI

struct PlaceListButton: View {
    let title: String
    let subtitle: String
    var distanceText: String? = nil
    var showsChevron = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !typeSize.isAccessibilitySize { distanceLabel }
                    if showsChevron {
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                if !subtitle.isEmpty && subtitle != title {
                    Text(subtitle)
                        .font((showsChevron ? Font.footnote : Font.subheadline).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if typeSize.isAccessibilitySize { distanceLabel }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var distanceLabel: some View {
        if let distanceText {
            Text(distanceText)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
        }
    }
}
