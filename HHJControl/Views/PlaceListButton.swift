import SwiftUI

struct PlaceListButton: View {
    let title: String
    let subtitle: String
    var status: String? = nil
    var showsChevron = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(Color(uiColor: .label))
                    if !subtitle.isEmpty && subtitle != title {
                        Text(subtitle)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Color(uiColor: .secondaryLabel))
                    }
                    if typeSize.isAccessibilitySize { statusLabel }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize { statusLabel }
                if showsChevron {
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(uiColor: .tertiaryLabel))
                        .accessibilityHidden(true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var statusLabel: some View {
        if let status {
            Text(status)
                .font(.footnote)
                .foregroundStyle(Color(uiColor: .secondaryLabel))
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}
