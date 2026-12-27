import CoreLocation
import MapKit
import Observation
import SwiftUI
import UIKit

/// منطق تطبيق المندوب: الحالة، الموقع، الطلبات التجريبية، والمسارات الحقيقية.
@MainActor
@Observable
final class CourierViewModel: NSObject, CLLocationManagerDelegate {

    // MARK: - الحالة المعروضة

    private(set) var phase: CourierPhase = .offline
    private(set) var order: Order?
    private(set) var routePoints: [CLLocationCoordinate2D] = []
    private(set) var courierCoordinate: CLLocationCoordinate2D
    private(set) var earnings: Double = 0
    private(set) var deliveries: Int = 0
    private(set) var elapsedSeconds: Int = 0
    var cameraPosition: MapCameraPosition

    /// نقطة البداية الافتراضية: Königsallee في دوسلدورف،
    /// وتُستبدل بموقع المندوب الحقيقي عند منح إذن الموقع.
    static let defaultCoordinate = CLLocationCoordinate2D(latitude: 51.2244, longitude: 6.7790)

    // MARK: - داخلي

    private let locationManager = CLLocationManager()
    private var hasRealLocation = false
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
        routePoints = []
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
            routePoints = legToRestaurant
            await animateAlong(legToRestaurant, duration: 10)
            guard !Task.isCancelled, phase == .toRestaurant else { return }
            phase = .atRestaurant
            notificationHaptic(.success)
        }
    }

    func rejectOrder() {
        guard phase == .orderOffer else { return }
        impactHaptic()
        order = nil
        routePoints = []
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
            routePoints = legToCustomer
            await animateAlong(legToCustomer, duration: 10)
            guard !Task.isCancelled, phase == .toCustomer else { return }
            phase = .atCustomer
            notificationHaptic(.success)
        }
    }

    func confirmDelivery() {
        guard phase == .atCustomer, let order else { return }
        earnings += order.pay
        deliveries += 1
        phase = .delivered
        notificationHaptic(.success)
    }

    func nextOrder() {
        guard phase == .delivered else { return }
        order = nil
        routePoints = []
        legToRestaurant = []
        legToCustomer = []
        phase = .waiting
        scheduleOrder(after: 3)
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
            customerCoordinate: customer,
            pay: 0,
            distanceKm: 0,
            etaMinutes: 0
        )
        phase = .orderOffer
        notificationHaptic(.warning)
        fitCamera(to: [courierCoordinate, restaurant, customer])

        // مسار حقيقي على الشوارع عبر MapKit، مع خط مستقيم عند التعذر.
        legToRestaurant = await route(from: courierCoordinate, to: restaurant)
        legToCustomer = await route(from: restaurant, to: customer)
        guard phase == .orderOffer, order != nil else { return }
        routePoints = legToRestaurant + legToCustomer
        let km = (pathLength(legToRestaurant) + pathLength(legToCustomer)) / 1000
        order?.distanceKm = km
        order?.etaMinutes = max(5, Int((km / 15 * 60).rounded()))
        order?.pay = ((3.5 + km * 1.2) * 10).rounded() / 10
    }

    // MARK: - المسارات والحركة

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
            total += CLLocation(latitude: points[i - 1].latitude, longitude: points[i - 1].longitude)
                .distance(from: CLLocation(latitude: points[i].latitude, longitude: points[i].longitude))
        }
        return total
    }

    /// تحريك علامة المندوب على طول المسار بسرعة ثابتة.
    private func animateAlong(_ points: [CLLocationCoordinate2D], duration: Double) async {
        guard points.count > 1 else { return }
        var segmentLengths: [Double] = []
        var total: Double = 0
        for i in 1..<points.count {
            let length = CLLocation(latitude: points[i - 1].latitude, longitude: points[i - 1].longitude)
                .distance(from: CLLocation(latitude: points[i].latitude, longitude: points[i].longitude))
            segmentLengths.append(length)
            total += length
        }
        guard total > 0 else { return }

        let steps = Int(duration * 20)
        for step in 0...steps {
            if Task.isCancelled { return }
            let target = total * Double(step) / Double(steps)
            courierCoordinate = point(atDistance: target, in: points, segmentLengths: segmentLengths)
            cameraPosition = .region(MKCoordinateRegion(
                center: courierCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.018, longitudeDelta: 0.018)
            ))
            try? await Task.sleep(for: .milliseconds(50))
        }
        if let last = points.last { courierCoordinate = last }
    }

    private func point(
        atDistance target: Double,
        in points: [CLLocationCoordinate2D],
        segmentLengths: [Double]
    ) -> CLLocationCoordinate2D {
        var remaining = target
        for i in segmentLengths.indices {
            let length = segmentLengths[i]
            if remaining <= length {
                let fraction = length > 0 ? remaining / length : 0
                let start = points[i]
                let end = points[i + 1]
                return CLLocationCoordinate2D(
                    latitude: start.latitude + (end.latitude - start.latitude) * fraction,
                    longitude: start.longitude + (end.longitude - start.longitude) * fraction
                )
            }
            remaining -= length
        }
        return points.last ?? courierCoordinate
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

    // MARK: - الوقت والاهتزاز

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

    private func impactHaptic() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func notificationHaptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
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
        hasRealLocation = true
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
