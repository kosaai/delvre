import CoreLocation
import Foundation

/// مراحل عمل المندوب من بدء العمل حتى التسليم.
enum CourierPhase: Equatable {
    case offline          // غير متصل
    case goingOnline      // جاري الاتصال
    case waiting          // متصل وبانتظار طلب
    case orderOffer       // وصل طلب: قبول أو رفض
    case toRestaurant     // في الطريق إلى المطعم
    case atRestaurant     // وصل المطعم: تم الاستلام
    case toCustomer       // في الطريق إلى العميل
    case atCustomer       // وصل العميل: تم التسليم
    case delivered        // تم التسليم: ملخص
}

/// طلب توصيل تجريبي من مطعم إلى عميل.
struct Order: Identifiable {
    let id = UUID()
    let restaurantName: String
    let restaurantCoordinate: CLLocationCoordinate2D
    let customerName: String
    let customerCoordinate: CLLocationCoordinate2D
    var pay: Double
    var distanceKm: Double
    var etaMinutes: Int
}
