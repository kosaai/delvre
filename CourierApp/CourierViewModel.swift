import CoreLocation
import MapKit
import Observation
import SwiftUI
import UIKit
import UserNotifications

/// منطق تطبيق المندوب: الحالة، الموقع، الطلبات التجريبية، والمسارات الحقيقية.
@MainActor
@Observable
final class CourierViewModel: NSObject, CLLocationManagerDelegate {

    // MARK: - الحالة المعروضة

    private(set) var phase: CourierPhase = .offline
    private(set) var order: Order?
    /// الجزء المقطوع من المسار الحالي (أزرق مصمت) والباقي (أفتح متقطع).
    private(set) var travelledPoints: [CLLocationCoordinate2D] = []
    private(set) var remainingPoints: [CLLocationCoordinate2D] = []
    private(set) var courierCoordinate: CLLocationCoordinate2D
    /// اتجاه حركة المندوب بالدرجات (0 = شمال) لتدوير السهم على العلامة.
    private(set) var headingDegrees: Double = 0
    private(set) var earnings: Double = 0
    private(set) var tipsEarned: Double = 0
    private(set) var deliveries: Int = 0
    private(set) var elapsedSeconds: Int = 0
    /// كيلومترات الوردية الحالية، تتجمع لحظيًا أثناء المشي.
    private(set) var shiftKilometers: Double = 0
    /// المسافة والوقت المتبقيان في المرحلة الحالية، يتحدثان أثناء المشي.
    private(set) var remainingKm: Double = 0
    private(set) var remainingMinutes: Int = 0
    /// تقدم المرحلة الحالية من 0 إلى 1.
    private(set) var legProgress: Double = 0
    var cameraPosition: MapCameraPosition

    let stats = StatsStore()

    /// نقطة البداية الافتراضية: Königsallee في دوسلدورف،
    /// وتُستبدل بموقع المندوب الحقيقي عند منح إذن الموقع.
    static let defaultCoordinate = CLLocationCoordinate2D(latitude: 51.2244, longitude: 6.7790)

    // MARK: - داخلي

    private let locationManager = CLLocationManager()
    private var legToRestaurant: [CLLocationCoordinate2D] = []
    private var legToCustomer: [CLLocationCoordinate2D] = []
    private var offerTask: Task<Void, Never>?
    private var rideTask: Task<Void, Never>?
    private var tickerTask: Task<Void, Never>?
    private var orderIndex = 0

    private let restaurants = ["مطعم الشام", "بيتزا نابولي", "برجر المدينة", "سوشي البحر", "فلافل الحارة"]
    private let customers = ["أحمد", "سارة", "محمد", "ليلى", "عمر"]
    /// إزاحات (خط عرض، خط طول) للمطعم والعميل حول موقع المندوب، تتناوب مع كل طلب.
    private let offsets: [(restaurant: (Double, Double), customer: (Double, Double))] = [
        ((0.006, 0.008), (0.012, -0.004)),
        ((-0.007, 0.006), (-0.013, 0.011)),
        ((0.008, -0.007), (0.004, -0.015)),
        ((-0.005, -0.009), (0.009, -0.012)),
        ((0.011, 0.003), (0.016, 0.010)),
    ]
    private let tipOptions: [Double] = [0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0]

    override init() {
        courierCoordinate = Self.defaultCoordinate
        cameraPosition = .region(MKCoordinateRegion(
            center: Self.defaultCoordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
        ))
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
    }

    // MARK: - بدء وإنهاء العمل

    func startWork() {
        guard phase == .offline else { return }
        impactHaptic()
        requestLocation()
        phase = .goingOnline
        elapsedSeconds = 0
        earnings = 0
        tipsEarned = 0
        deliveries = 0
        shiftKilometers = 0
        startTicker()
        rideTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, phase == .goingOnline else { return }
            phase = .waiting
            scheduleOrder(after: 2.5)
        }
    }

    func endWork() {
        offerTask?.cancel()
        rideTask?.cancel()
        tickerTask?.cancel()
        order = nil
        clearRoute()
        legToRestaurant = []
        legToCustomer = []
        phase = .offline
        cameraPosition = .region(MKCoordinateRegion(
            center: courierCoordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
        ))
    }

    // MARK: - الطلب

    func acceptOrder() {
        guard phase == .orderOffer, let order else { return }
        impactHaptic()
        phase = .toRestaurant
        rideTask = Task {
            if legToRestaurant.count < 2 {
                legToRestaurant = await route(from: courierCoordinate, to: order.restaurantCoordinate)
            }
            await ride(along: legToRestaurant)
            guard !Task.isCancelled, phase == .toRestaurant else { return }
            phase = .atRestaurant
            notificationHaptic(.success)
        }
    }

    func rejectOrder() {
        guard phase == .orderOffer else { return }
        impactHaptic()
        order = nil
        clearRoute()
        legToRestaurant = []
        legToCustomer = []
        phase = .waiting
        scheduleOrder(after: 3)
    }

    func confirmPickup() {
        guard phase == .atRestaurant, let order else { return }
        impactHaptic()
        phase = .toCustomer
        rideTask = Task {
            if legToCustomer.count < 2 {
                legToCustomer = await route(from: courierCoordinate, to: order.customerCoordinate)
            }
            await ride(along: legToCustomer)
            guard !Task.isCancelled, phase == .toCustomer else { return }
            phase = .atCustomer
            notificationHaptic(.success)
        }
    }

    func confirmDelivery() {
        guard phase == .atCustomer, let order else { return }
        earnings += order.totalPay
        tipsEarned += order.tip
        deliveries += 1
        stats.append(DeliveryRecord(
            date: Date(),
            restaurantName: order.restaurantName,
            basePay: order.basePay,
            tip: order.tip,
            distanceKm: order.distanceKm
        ))
        phase = .delivered
        notificationHaptic(.success)
    }

    func nextOrder() {
        guard phase == .delivered else { return }
        order = nil
        clearRoute()
        legToRestaurant = []
        legToCustomer = []
        phase = .waiting
        scheduleOrder(after: 3)
    }

    private func clearRoute() {
        travelledPoints = []
        remainingPoints = []
        remainingKm = 0
        remainingMinutes = 0
        legProgress = 0
    }

    // MARK: - توليد الطلبات التجريبية

    private func scheduleOrder(after seconds: Double) {
        offerTask?.cancel()
        offerTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, phase == .waiting else { return }
            await presentOrder()
        }
    }

    private func presentOrder() async {
        let index = orderIndex % restaurants.count
        orderIndex += 1
        let offset = offsets[index % offsets.count]
        let restaurant = CLLocationCoordinate2D(
            latitude: courierCoordinate.latitude + offset.restaurant.0,
            longitude: courierCoordinate.longitude + offset.restaurant.1
        )
        let customer = CLLocationCoordinate2D(
            latitude: courierCoordinate.latitude + offset.customer.0,
            longitude: courierCoordinate.longitude + offset.customer.1
        )
        order = Order(
            restaurantName: restaurants[index],
            restaurantCoordinate: restaurant,
            customerName: customers[index],
            customerCoordinate: customer
        )
        phase = .orderOffer
        notificationHaptic(.warning)
        notifyNewOrder(restaurantName: restaurants[index])
        fitCamera(to: [courierCoordinate, restaurant, customer])

        // مسار حقيقي على الشوارع عبر MapKit، مع خط مستقيم عند التعذر.
        legToRestaurant = await route(from: courierCoordinate, to: restaurant)
        legToCustomer = await route(from: restaurant, to: customer)
        guard phase == .orderOffer, order != nil else { return }
        travelledPoints = []
        remainingPoints = legToRestaurant + legToCustomer
        let km = (pathLength(legToRestaurant) + pathLength(legToCustomer)) / 1000
        order?.distanceKm = (km * 10).rounded() / 10
        order?.etaMinutes = max(5, Int((km / 15 * 60).rounded()))
        order?.basePay = ((3.5 + km * 1.2) * 10).rounded() / 10
        order?.tip = tipOptions[index % tipOptions.count]
    }

    // MARK: - المسارات

    /// مسار مشاة/دراجة حقيقي من MapKit، أو خط مستقيم عند الفشل.
    private func route(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> [CLLocationCoordinate2D] {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        request.transportType = .walking
        if let response = try? await MKDirections(request: request).calculate(),
           let route = response.routes.first {
            let polyline = route.polyline
            var coordinates = [CLLocationCoordinate2D](
                repeating: kCLLocationCoordinate2DInvalid,
                count: polyline.pointCount
            )
            polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
            if coordinates.count >= 2 { return coordinates }
        }
        return [from, to]
    }

    private func pathLength(_ points: [CLLocationCoordinate2D]) -> Double {
        guard points.count > 1 else { return 0 }
        var total: Double = 0
        for i in 1..<points.count {
            total += distance(points[i - 1], points[i])
        }
        return total
    }

    private func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    // MARK: - الحركة الحقيقية الناعمة

    /// مسار مُجهز بأطوال متراكمة للاستيفاء حسب المسافة.
    private struct RoutePath {
        let points: [CLLocationCoordinate2D]
        let cumulative: [Double]   // المسافة من البداية لكل نقطة
        let total: Double

        init(points: [CLLocationCoordinate2D]) {
            self.points = points
            var lengths: [Double] = [0]
            var sum: Double = 0
            if points.count > 1 {
                for i in 1..<points.count {
                    sum += CLLocation(latitude: points[i - 1].latitude, longitude: points[i - 1].longitude)
                        .distance(from: CLLocation(latitude: points[i].latitude, longitude: points[i].longitude))
                    lengths.append(sum)
                }
            }
            cumulative = lengths
            total = sum
        }

        /// النقطة والاتجاه عند مسافة معينة من البداية (استيفاء خطي داخل القطعة).
        func sample(at target: Double) -> (coordinate: CLLocationCoordinate2D, heading: Double, segment: Int) {
            guard let first = points.first else {
                return (CLLocationCoordinate2D(latitude: 0, longitude: 0), 0, 0)
            }
            guard points.count > 1, total > 0 else { return (first, 0, 0) }
            let clamped = min(max(target, 0), total)
            var segment = 0
            while segment < cumulative.count - 2, cumulative[segment + 1] < clamped {
                segment += 1
            }
            let start = points[segment]
            let end = points[segment + 1]
            let segmentLength = cumulative[segment + 1] - cumulative[segment]
            let fraction = segmentLength > 0 ? (clamped - cumulative[segment]) / segmentLength : 0
            let coordinate = CLLocationCoordinate2D(
                latitude: start.latitude + (end.latitude - start.latitude) * fraction,
                longitude: start.longitude + (end.longitude - start.longitude) * fraction
            )
            return (coordinate, Self.bearing(from: start, to: end), segment)
        }

        static func bearing(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
            let lat1 = a.latitude * .pi / 180
            let lat2 = b.latitude * .pi / 180
            let deltaLon = (b.longitude - a.longitude) * .pi / 180
            let y = sin(deltaLon) * cos(lat2)
            let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
            let degrees = atan2(y, x) * 180 / .pi
            return (degrees + 360).truncatingRemainder(dividingBy: 360)
        }
    }

    /// يمشي المندوب على المسار بسرعة ثابتة وحركة متصلة لا ترجع للخلف أبدًا:
    /// المسافة المقطوعة تزيد فقط، والتحديث كل ~16ms، والكاميرا تلحقه بسلاسة.
    private func ride(along points: [CLLocationCoordinate2D]) async {
        let path = RoutePath(points: points)
        guard path.total > 0, points.count > 1 else {
            if let last = points.last { courierCoordinate = last }
            return
        }

        // مدة المرحلة حسب طولها: بين 9 و16 ثانية، بسرعة ثابتة طوال المرحلة.
        let duration = min(16, max(9, path.total / 120))
        let speed = path.total / duration   // متر/ثانية
        let startShiftKm = shiftKilometers
        var travelled: Double = 0
        let startTime = ContinuousClock.now

        while travelled < path.total {
            if Task.isCancelled { return }
            let elapsed = startTime.duration(to: ContinuousClock.now)
            let seconds = Double(elapsed.components.seconds)
                + Double(elapsed.components.attoseconds) / 1e18
            // المسافة لا تنقص أبدًا: حركة أحادية الاتجاه على المسار.
            travelled = max(travelled, min(path.total, speed * seconds))

            let sample = path.sample(at: travelled)
            courierCoordinate = sample.coordinate
            headingDegrees = sample.heading
            travelledPoints = Array(points[0...sample.segment]) + [sample.coordinate]
            remainingPoints = [sample.coordinate] + Array(points[(sample.segment + 1)...])
            shiftKilometers = startShiftKm + travelled / 1000
            remainingKm = (path.total - travelled) / 1000
            remainingMinutes = max(1, Int((remainingKm / 15 * 60).rounded(.up)))
            legProgress = travelled / path.total
            cameraPosition = .camera(MapCamera(
                centerCoordinate: sample.coordinate,
                distance: 1400,
                heading: 0,
                pitch: 0
            ))

            if travelled >= path.total { break }
            try? await Task.sleep(for: .milliseconds(16))
        }

        if let last = points.last { courierCoordinate = last }
        travelledPoints = points
        remainingPoints = []
        remainingKm = 0
        remainingMinutes = 0
        legProgress = 1
        shiftKilometers = startShiftKm + path.total / 1000
    }

    private func fitCamera(to points: [CLLocationCoordinate2D]) {
        guard let first = points.first else { return }
        var minLat = first.latitude, maxLat = first.latitude
        var minLon = first.longitude, maxLon = first.longitude
        for point in points {
            minLat = min(minLat, point.latitude)
            maxLat = max(maxLat, point.latitude)
            minLon = min(minLon, point.longitude)
            maxLon = max(maxLon, point.longitude)
        }
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.012, (maxLat - minLat) * 1.6),
            longitudeDelta: max(0.012, (maxLon - minLon) * 1.6)
        )
        withAnimation(.easeInOut(duration: 0.8)) {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
        }
    }

    // MARK: - الوقت والاهتزاز والإشعارات

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, phase != .offline else { return }
                elapsedSeconds += 1
            }
        }
    }

    private var hapticsEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true
    }

    private var notificationsEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.notifications) as? Bool ?? true
    }

    private func impactHaptic() {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func notificationHaptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    /// إشعار محلي عند وصول طلب إذا فعّله المندوب في الإعدادات.
    private func notifyNewOrder(restaurantName: String) {
        guard notificationsEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "طلب جديد"
            content.body = "طلب من \(restaurantName) بانتظار قبولك."
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    // MARK: - الموقع

    private func requestLocation() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.requestLocation()
        default:
            break
        }
    }

    private func handleLocation(_ coordinate: CLLocationCoordinate2D) {
        // لا نحرّك المندوب أثناء توصيلة جارية؛ الموقع الحقيقي نقطة بداية فقط.
        guard phase == .offline || phase == .goingOnline || phase == .waiting else { return }
        courierCoordinate = coordinate
        cameraPosition = .region(MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
        ))
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor in self.handleLocation(coordinate) }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didChangeAuthorization status: CLAuthorizationStatus
    ) {
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.requestLocation()
        }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        // عند تعذر الموقع نكمل من نقطة دوسلدورف الافتراضية.
    }
}
