import SwiftUI

/// علامة المندوب على الخريطة: شخص راكب دراجة داخل دائرة، مع نبضات عند الاتصال.
struct CourierMarker: View {
    let isPulsing: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            if isPulsing {
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .stroke(Color.green.opacity(0.5), lineWidth: 2)
                        .frame(width: 44, height: 44)
                        .scaleEffect(pulse ? 2.2 : 1)
                        .opacity(pulse ? 0 : 0.8)
                        .animation(
                            .easeOut(duration: 1.8)
                                .repeatForever(autoreverses: false)
                                .delay(Double(index) * 0.9),
                            value: pulse
                        )
                }
            }
            Circle()
                .fill(Color.green)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(.white, lineWidth: 3))
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            Image(systemName: "figure.outdoor.cycle")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
        }
        .onAppear { pulse = true }
        .accessibilityLabel("موقع المندوب")
    }
}

/// دبوس المطعم أو العميل على الخريطة مع اسمه.
struct PinView: View {
    let systemName: String
    let color: Color
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 36, height: 36)
                    .overlay(Circle().stroke(.white, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(label)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.regularMaterial, in: Capsule())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }
}

/// زر أساسي بارتفاع 50 حسب قواعد Apple HIG.
struct PrimaryButton: View {
    let title: String
    let systemImage: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .tint(color)
        .controlSize(.large)
    }
}

/// زر ثانوي بارتفاع 50.
struct SecondaryButton: View {
    let title: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(role: color == .red ? .destructive : nil, action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.bordered)
        .tint(color)
        .controlSize(.large)
    }
}
