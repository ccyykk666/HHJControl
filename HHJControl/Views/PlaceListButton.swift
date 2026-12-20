import SwiftUI
import UIKit

struct SoftHeaderBackdrop: View {
    var active: Bool = true

    var body: some View {
        ZStack {
            VariableBlurBackdropView()
            LinearGradient(
                stops: [
                    .init(color: Color(uiColor: .systemGroupedBackground).opacity(0.72), location: 0),
                    .init(color: Color(uiColor: .systemGroupedBackground).opacity(0.68), location: 0.66),
                    .init(color: Color(uiColor: .systemGroupedBackground).opacity(0.28), location: 0.84),
                    .init(color: Color(uiColor: .systemGroupedBackground).opacity(0), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .padding(.top, -180)
        .padding(.bottom, -6)
        .opacity(active ? 1 : 0)
        .allowsHitTesting(false)
    }
}

private struct VariableBlurBackdropView: UIViewRepresentable {
    func makeUIView(context: Context) -> VariableBlurContainerView {
        VariableBlurContainerView()
    }

    func updateUIView(_ uiView: VariableBlurContainerView, context: Context) {
        uiView.setNeedsLayout()
    }
}

private final class VariableBlurContainerView: UIView {
    private let backdrop = MotusSoftTopBlurLayer() ?? MotusMapBlurLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        if let backdrop { layer.addSublayer(backdrop) }
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let backdrop else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdrop.contentsScale = traitCollection.displayScale
        backdrop.frame = bounds
        CATransaction.commit()
    }
}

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
