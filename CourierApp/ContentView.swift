import MapKit
import SwiftUI

/// جذر التطبيق: ثلاث تبويبات — الرئيسية، الإحصائيات، الإعدادات.
struct ContentView: View {
    @State private var viewModel = CourierViewModel()
    @AppStorage(SettingsKey.appearance) private var appearanceRaw = AppearanceChoice.system.rawValue

    var body: some View {
        TabView {
            HomeView(viewModel: viewModel)
                .tabItem { Label("الرئيسية", systemImage: "map.fill") }
            StatsView(store: viewModel.stats)
                .tabItem { Label("الإحصائيات", systemImage: "chart.bar.fill") }
            SettingsView(store: viewModel.stats)
                .tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
        }
        .tint(.brandBlue)
        .preferredColorScheme(
            (AppearanceChoice(rawValue: appearanceRaw) ?? .system).colorScheme
        )
    }
}

/// شاشة المندوب الرئيسية: خريطة Apple حقيقية وطبقة تحكم زجاجية عائمة.
/// التصميم على قواعد Apple HIG: هوامش 16، أزرار بارتفاع 50، خطوط نظام، لون أزرق.
struct HomeView: View {
    @Bindable var viewModel: CourierViewModel
    @AppStorage(SettingsKey.mapStyle) private var mapStyleRaw = MapStyleChoice.standard.rawValue
    @AppStorage(SettingsKey.courierName) private var courierName = "أبو لؤي"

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
            // الباقي من المسار: أزرق فاتح متقطع.
            if viewModel.remainingPoints.count > 1 {
                MapPolyline(coordinates: viewModel.remainingPoints)
                    .stroke(
                        Color.brandBlue.opacity(0.45),
                        style: StrokeStyle(
                            lineWidth: 5,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: [2, 8]
                        )
                    )
            }
            // المقطوع من المسار: أزرق مصمت.
            if viewModel.travelledPoints.count > 1 {
                MapPolyline(coordinates: viewModel.travelledPoints)
                    .stroke(
                        Color.brandBlue,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                    )
            }
            if let order = viewModel.order {
                Annotation("المطعم", coordinate: order.restaurantCoordinate) {
                    PinView(systemName: "fork.knife", color: .orange, label: order.restaurantName)
                }
                Annotation("العميل", coordinate: order.customerCoordinate) {
                    PinView(systemName: "house.fill", color: .brandBlue, label: order.customerName)
                }
            }
            Annotation("موقعي", coordinate: viewModel.courierCoordinate) {
                CourierMarker(
                    isPulsing: viewModel.phase == .goingOnline || viewModel.phase == .waiting,
                    headingDegrees: viewModel.headingDegrees
                )
            }
        }
        .mapStyle(mapStyle)
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .ignoresSafeArea()
    }

    private var mapStyle: MapStyle {
        switch MapStyleChoice(rawValue: mapStyleRaw) ?? .standard {
        case .standard: return .standard(elevation: .flat)
        case .satellite: return .imagery(elevation: .flat)
        case .hybrid: return .hybrid(elevation: .flat)
        }
    }

    // MARK: - شريط الحالة الزجاجي العلوي

    private var statusBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 8) {
                Circle()
                    .fill(viewModel.phase == .offline ? Color.secondary : Color.brandBlue)
                    .frame(width: 10, height: 10)
                Text(statusTitle)
                    .font(.headline)
            }
            Spacer()
            if viewModel.phase != .offline {
                stat(icon: "clock", value: timeText)
                stat(icon: "eurosign.circle", value: moneyText(viewModel.earnings))
                stat(icon: "bag.fill", value: "\(viewModel.deliveries)")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .glassSurface(cornerRadius: 16)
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

    // MARK: - البطاقة الزجاجية السفلية حسب المرحلة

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
        .glassSurface(cornerRadius: 24)
        .animation(.easeInOut(duration: 0.3), value: viewModel.phase)
    }

    private var offlineContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("مرحبًا \(courierName)")
                    .font(.title2.bold())
                Text("ابدأ العمل ليصلك أول طلب توصيل.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            PrimaryButton(title: "بدء العمل", systemImage: "play.fill") {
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
                    .foregroundStyle(Color.brandBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("بانتظار طلب جديد")
                        .font(.headline)
                    Text("أنت متصل الآن، سيصلك الطلب تلقائيًا.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            shiftSummaryRow
            SecondaryButton(title: "إنهاء العمل", isDestructive: true) {
                viewModel.endWork()
            }
        }
    }

    /// ملخص الوردية: أرباح، إكراميات، كيلومترات، طلبات.
    private var shiftSummaryRow: some View {
        HStack(spacing: 8) {
            chip(icon: "eurosign.circle.fill", value: moneyText(viewModel.earnings))
            chip(icon: "heart.fill", value: moneyText(viewModel.tipsEarned))
            chip(icon: "road.lanes", value: String(format: "%.1f كم", viewModel.shiftKilometers))
            chip(icon: "bag.fill", value: "\(viewModel.deliveries)")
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
                }
                // تفصيل الأجر: توصيل + إكرامية = المجموع.
                VStack(spacing: 6) {
                    payRow(label: "أجر التوصيل", value: order.basePay)
                    payRow(label: "إكرامية", value: order.tip)
                    Divider()
                    HStack {
                        Text("المجموع")
                            .font(.headline)
                        Spacer()
                        Text(verbatim: moneyText(order.totalPay))
                            .font(.headline)
                            .foregroundStyle(Color.brandBlue)
                            .monospacedDigit()
                    }
                }
            }
            HStack(spacing: 12) {
                PrimaryButton(title: "قبول", systemImage: "checkmark") {
                    viewModel.acceptOrder()
                }
                SecondaryButton(title: "رفض", isDestructive: true) {
                    viewModel.rejectOrder()
                }
            }
        }
    }

    private func payRow(label: String, value: Double) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: moneyText(value))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }

    private func ridingContent(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "figure.outdoor.cycle")
                    .font(.title2)
                    .foregroundStyle(Color.brandBlue)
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
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: String(format: "%.1f كم", viewModel.remainingKm))
                        .font(.headline)
                        .monospacedDigit()
                    Text("\(viewModel.remainingMinutes) دقيقة متبقية")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: viewModel.legProgress)
                .tint(.brandBlue)
            HStack(spacing: 8) {
                chip(icon: "road.lanes",
                     value: String(format: "قطعت %.1f كم", viewModel.shiftKilometers))
                chip(icon: "clock", value: timeText)
            }
        }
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
            PrimaryButton(title: buttonTitle, systemImage: "checkmark.circle.fill", action: action)
        }
    }

    private var deliveredContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Color.brandBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("تم التسليم")
                        .font(.title3.bold())
                    if let order = viewModel.order {
                        Text(verbatim: "+\(moneyText(order.totalPay))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if order.tip > 0 {
                            Text(verbatim: "منها إكرامية \(moneyText(order.tip))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
            }
            shiftSummaryRow
            HStack(spacing: 12) {
                PrimaryButton(title: "طلب جديد", systemImage: "arrow.clockwise") {
                    viewModel.nextOrder()
                }
                SecondaryButton(title: "إنهاء العمل", isDestructive: true) {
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
        .background(Color.brandBlue.opacity(0.12), in: Capsule())
    }
}

#Preview {
    ContentView()
        .environment(\.layoutDirection, .rightToLeft)
}
