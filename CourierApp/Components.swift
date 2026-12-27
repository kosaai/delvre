import SwiftUI

/// لون العلامة الأساسي: أزرق.
extension Color {
    static let brandBlue = Color(red: 0.0, green: 0.48, blue: 1.0)
}

/// سطح زجاجي عائم فوق الخريطة: Liquid Glass في iOS 26، ومادة شفافة قبلها.
/// الزجاج لطبقة التحكم العائمة فقط حسب قواعد Apple HIG.
struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 24
    var tint: Color?

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if let tint {
                content.glassEffect(
                    .regular.tint(tint).interactive(),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
            } else {
                content.glassEffect(
                    .regular.interactive(),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
            }
        } else {
            content
                .background(
                    .ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.25), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
        }
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 24, tint: Color? = nil) -> some View {
        modifier(GlassSurface(cornerRadius: cornerRadius, tint: tint))
    }
}

/// علامة المندوب على الخريطة: شخص راكب دراجة أزرق مع سهم اتجاه، ونبضات عند الاتصال.
struct CourierMarker: View {
    let isPulsing: Bool
    var headingDegrees: Double = 0
    @State private var pulse = false

    var body: some View {
        ZStack {
            if isPulsing {
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .stroke(Color.brandBlue.opacity(0.5), lineWidth: 2)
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
            // سهم الاتجاه يدور مع حركة المندوب على المسار.
            Image(systemName: "location.north.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.brandBlue)
                .offset(y: -30)
                .rotationEffect(.degrees(headingDegrees))
                .animation(.linear(duration: 0.1), value: headingDegrees)
            Circle()
                .fill(Color.brandBlue)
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

/// زر أساسي أزرق بارتفاع 50: زجاجي بارز في iOS 26، ومصمت قبلها.
struct PrimaryButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        if #available(iOS 26, *) {
            Button(action: action) {
                Label(title, systemImage: systemImage)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.glassProminent)
            .tint(.brandBlue)
            .controlSize(.large)
        } else {
            Button(action: action) {
                Label(title, systemImage: systemImage)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(.brandBlue)
            .controlSize(.large)
        }
    }
}

/// زر ثانوي بارتفاع 50: زجاجي في iOS 26، ومحدد قبلها.
struct SecondaryButton: View {
    let title: String
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        if #available(iOS 26, *) {
            Button(role: isDestructive ? .destructive : nil, action: action) {
                Text(title)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.glass)
            .tint(isDestructive ? .red : .brandBlue)
            .controlSize(.large)
        } else {
            Button(role: isDestructive ? .destructive : nil, action: action) {
                Text(title)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.bordered)
            .tint(isDestructive ? .red : .brandBlue)
            .controlSize(.large)
        }
    }
}

/// تنسيق المبالغ باليورو.
func moneyText(_ value: Double) -> String {
    String(format: "%.2f €", value)
}
