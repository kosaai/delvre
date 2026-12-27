import MapKit
import SwiftUI

/// شاشة المندوب الرئيسية: خريطة Apple حقيقية وبطاقة حالة سفلية.
/// التصميم على قواعد Apple HIG: هوامش 16، أزرار بارتفاع 50، خطوط نظام، مواد شفافة.
struct ContentView: View {
    @State private var viewModel = CourierViewModel()

    var body: some View {
        ZStack {
            map
            VStack(spacing: 0) {
                statusBar
                Spacer()
                bottomCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    // MARK: - الخريطة

    private var map: some View {
        Map(position: $viewModel.cameraPosition) {
            if viewModel.routePoints.count > 1 {
                MapPolyline(coordinates: viewModel.routePoints)
                    .stroke(
                        Color.accentColor,
                        style: StrokeStyle(
                            lineWidth: 5,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: viewModel.phase == .orderOffer ? [2, 8] : []
                        )
                    )
            }
            if let order = viewModel.order {
                Annotation("المطعم", coordinate: order.restaurantCoordinate) {
                    PinView(systemName: "fork.knife", color: .orange, label: order.restaurantName)
                }
                Annotation("العميل", coordinate: order.customerCoordinate) {
                    PinView(systemName: "house.fill", color: .blue, label: order.customerName)
                }
            }
            Annotation("موقعي", coordinate: viewModel.courierCoordinate) {
                CourierMarker(isPulsing: viewModel.phase == .goingOnline || viewModel.phase == .waiting)
            }
        }
        .mapStyle(.standard(elevation: .flat))
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .ignoresSafeArea()
    }

    // MARK: - شريط الحالة العلوي

    private var statusBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 8) {
                Circle()
                    .fill(viewModel.phase == .offline ? Color.secondary : Color.green)
                    .frame(width: 10, height: 10)
                Text(statusTitle)
                    .font(.headline)
            }
            Spacer()
            if viewModel.phase != .offline {
                stat(icon: "clock", value: timeText)
                stat(icon: "eurosign.circle", value: money(viewModel.earnings))
                stat(icon: "bag.fill", value: "\(viewModel.deliveries)")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }

    private var statusTitle: String {
        switch viewModel.phase {
        case .offline: return "غير متصل"
        case .goingOnline: return "جاري الاتصال"
        case .waiting: return "متصل"
        case .orderOffer: return "طلب جديد"
        case .toRestaurant, .atRestaurant: return "استلام الطلب"
        case .toCustomer, .atCustomer: return "توصيل الطلب"
        case .delivered: return "تم التسليم"
        }
    }

    private var timeText: String {
        let seconds = viewModel.elapsedSeconds
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func stat(icon: String, value: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - البطاقة السفلية حسب المرحلة

    private var bottomCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch viewModel.phase {
            case .offline:
                offlineContent
            case .goingOnline:
                goingOnlineContent
            case .waiting:
                waitingContent
            case .orderOffer:
                offerContent
            case .toRestaurant:
                ridingContent(title: "في الطريق إلى المطعم", subtitle: viewModel.order?.restaurantName ?? "")
            case .atRestaurant:
                arrivedContent(
                    title: "وصلت للمطعم",
                    subtitle: viewModel.order?.restaurantName ?? "",
                    buttonTitle: "تم الاستلام",
                    action: viewModel.confirmPickup
                )
            case .toCustomer:
                ridingContent(title: "في الطريق إلى العميل", subtitle: viewModel.order?.customerName ?? "")
            case .atCustomer:
                arrivedContent(
                    title: "وصلت عند العميل",
                    subtitle: viewModel.order?.customerName ?? "",
                    buttonTitle: "تم التسليم",
                    action: viewModel.confirmDelivery
                )
            case .delivered:
                deliveredContent
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
        .animation(.easeInOut(duration: 0.3), value: viewModel.phase)
    }

    private var offlineContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("المندوب")
                    .font(.title2.bold())
                Text("ابدأ العمل ليصلك أول طلب توصيل.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            PrimaryButton(title: "بدء العمل", systemImage: "play.fill", color: .green) {
                viewModel.startWork()
            }
        }
    }

    private var goingOnlineContent: some View {
        HStack(spacing: 12) {
            ProgressView()
            VStack(alignment: .leading, spacing: 2) {
                Text("جاري الاتصال…")
                    .font(.headline)
                Text("نبحث عن طلبات قريبة منك.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frame(minHeight: 50)
    }

    private var waitingContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.title3)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("بانتظار طلب جديد")
                        .font(.headline)
                    Text("أنت متصل الآن، سيصلك الطلب تلقائيًا.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            SecondaryButton(title: "إنهاء العمل", color: .red) {
                viewModel.endWork()
            }
        }
    }

    private var offerContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let order = viewModel.order {
                VStack(alignment: .leading, spacing: 10) {
                    Label(order.restaurantName, systemImage: "fork.knife")
                        .font(.headline)
                    Label("العميل: \(order.customerName)", systemImage: "person.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    chip(icon: "point.topleft.down.to.point.bottomright.curvepath",
                         value: String(format: "%.1f كم", order.distanceKm))
                    chip(icon: "clock", value: "\(order.etaMinutes) دقيقة")
                    chip(icon: "eurosign.circle.fill", value: money(order.pay))
                }
            }
            HStack(spacing: 12) {
                PrimaryButton(title: "قبول", systemImage: "checkmark", color: .green) {
                    viewModel.acceptOrder()
                }
                SecondaryButton(title: "رفض", color: .red) {
                    viewModel.rejectOrder()
                }
            }
        }
    }

    private func ridingContent(title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.outdoor.cycle")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            ProgressView()
        }
        .frame(minHeight: 50)
    }

    private func arrivedContent(
        title: String,
        subtitle: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.bold())
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            PrimaryButton(title: buttonTitle, systemImage: "checkmark.circle.fill", color: .green, action: action)
        }
    }

    private var deliveredContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("تم التسليم")
                        .font(.title3.bold())
                    if let order = viewModel.order {
                        Text(verbatim: "+\(money(order.pay))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            HStack(spacing: 12) {
                PrimaryButton(title: "طلب جديد", systemImage: "arrow.clockwise", color: .green) {
                    viewModel.nextOrder()
                }
                SecondaryButton(title: "إنهاء العمل", color: .red) {
                    viewModel.endWork()
                }
            }
        }
    }

    private func chip(icon: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(verbatim: value)
                .monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
        .background(Color.secondary.opacity(0.12), in: Capsule())
    }

    private func money(_ value: Double) -> String {
        String(format: "%.2f €", value)
    }
}

#Preview {
    ContentView()
        .environment(\.layoutDirection, .rightToLeft)
}
