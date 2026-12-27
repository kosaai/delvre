import CoreLocation
import Foundation
import SwiftUI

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

/// طلب توصيل تجريبي من مطعم إلى عميل، مع تفصيل الأجر والإكرامية.
struct Order: Identifiable {
    let id = UUID()
    let restaurantName: String
    let restaurantCoordinate: CLLocationCoordinate2D
    let customerName: String
    let customerCoordinate: CLLocationCoordinate2D
    var basePay: Double = 0      // أجر التوصيل
    var tip: Double = 0          // إكرامية العميل
    var distanceKm: Double = 0   // مجموع مسافة المرحلتين
    var etaMinutes: Int = 0

    var totalPay: Double { basePay + tip }
}

/// سجل توصيلة مكتملة يُحفظ للإحصائيات.
struct DeliveryRecord: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var restaurantName: String
    var basePay: Double
    var tip: Double
    var distanceKm: Double

    var totalPay: Double { basePay + tip }
}

/// فترة الإحصائيات المعروضة.
enum StatsPeriod: String, CaseIterable, Identifiable {
    case today = "اليوم"
    case week = "الأسبوع"
    case month = "الشهر"

    var id: String { rawValue }

    /// عدد الأيام المشمولة في الفترة (اليوم الحالي ضمنها).
    var dayCount: Int {
        switch self {
        case .today: return 1
        case .week: return 7
        case .month: return 30
        }
    }
}

/// مركبة المندوب.
enum Vehicle: String, CaseIterable, Identifiable {
    case bicycle = "دراجة"
    case eBike = "دراجة كهربائية"
    case car = "سيارة"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .bicycle: return "bicycle"
        case .eBike: return "bolt.fill"
        case .car: return "car.fill"
        }
    }
}

/// نمط الخريطة.
enum MapStyleChoice: String, CaseIterable, Identifiable {
    case standard = "قياسية"
    case satellite = "قمر صناعي"
    case hybrid = "هجينة"

    var id: String { rawValue }
}

/// مظهر التطبيق.
enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system = "النظام"
    case light = "فاتح"
    case dark = "داكن"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// مفاتيح الإعدادات المحفوظة في UserDefaults.
enum SettingsKey {
    static let courierName = "courierName"
    static let vehicle = "vehicle"
    static let notifications = "notificationsEnabled"
    static let haptics = "hapticsEnabled"
    static let mapStyle = "mapStyle"
    static let appearance = "appearance"
}
