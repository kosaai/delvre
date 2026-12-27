import Foundation
import Observation

/// مخزن سجلات التوصيل والإحصائيات، محفوظ في UserDefaults كـ JSON.
@MainActor
@Observable
final class StatsStore {
    private(set) var records: [DeliveryRecord] = []

    private let recordsKey = "deliveryRecords.v1"
    private let seededKey = "deliveryRecords.seeded.v1"

    init() {
        load()
        if !UserDefaults.standard.bool(forKey: seededKey) {
            seedDemoData()
            UserDefaults.standard.set(true, forKey: seededKey)
            save()
        }
    }

    // MARK: - إضافة وتصفير

    func append(_ record: DeliveryRecord) {
        records.append(record)
        save()
    }

    /// تصفير الإحصائيات من الإعدادات (لا يعيد زرع البيانات التجريبية).
    func reset() {
        records = []
        save()
    }

    // MARK: - التجميع حسب الفترة

    func records(in period: StatsPeriod, now: Date = Date()) -> [DeliveryRecord] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(period.dayCount - 1), to: startOfToday) else {
            return []
        }
        return records.filter { $0.date >= start && $0.date <= now }
    }

    struct Summary {
        var orders = 0
        var earnings: Double = 0
        var tips: Double = 0
        var kilometers: Double = 0

        var averagePerOrder: Double {
            orders > 0 ? earnings / Double(orders) : 0
        }
    }

    func summary(in period: StatsPeriod) -> Summary {
        var summary = Summary()
        for record in records(in: period) {
            summary.orders += 1
            summary.earnings += record.totalPay
            summary.tips += record.tip
            summary.kilometers += record.distanceKm
        }
        return summary
    }

    /// نقطة في الرسم البياني: اسم الفترة الفرعية وعدد الطلبات وأرباحها.
    struct Bucket: Identifiable {
        let id: Int
        let label: String
        var orders: Int
        var earnings: Double
    }

    /// اليوم: كل 3 ساعات. الأسبوع: كل يوم. الشهر: كل يوم من 30 يومًا.
    func buckets(in period: StatsPeriod, now: Date = Date()) -> [Bucket] {
        let calendar = Calendar.current
        let periodRecords = records(in: period, now: now)

        switch period {
        case .today:
            var result = (0..<8).map { Bucket(id: $0, label: "\($0 * 3)", orders: 0, earnings: 0) }
            for record in periodRecords {
                let hour = calendar.component(.hour, from: record.date)
                let index = min(hour / 3, 7)
                result[index].orders += 1
                result[index].earnings += record.totalPay
            }
            return result
        case .week, .month:
            let startOfToday = calendar.startOfDay(for: now)
            var result: [Bucket] = []
            for offset in stride(from: period.dayCount - 1, through: 0, by: -1) {
                guard let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday) else { continue }
                let label: String
                if period == .week {
                    label = day.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "ar")))
                } else {
                    label = "\(calendar.component(.day, from: day))"
                }
                var bucket = Bucket(id: period.dayCount - 1 - offset, label: label, orders: 0, earnings: 0)
                for record in periodRecords where calendar.isDate(record.date, inSameDayAs: day) {
                    bucket.orders += 1
                    bucket.earnings += record.totalPay
                }
                result.append(bucket)
            }
            return result
        }
    }

    // MARK: - الحفظ والتحميل

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: recordsKey),
              let decoded = try? JSONDecoder().decode([DeliveryRecord].self, from: data) else {
            records = []
            return
        }
        records = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: recordsKey)
        }
    }

    // MARK: - بيانات تجريبية لأول تشغيل

    /// توصيلات تجريبية واقعية لآخر 30 يومًا حتى تظهر الإحصائيات ممتلئة.
    private func seedDemoData() {
        let restaurants = ["مطعم الشام", "بيتزا نابولي", "برجر المدينة", "سوشي البحر", "فلافل الحارة"]
        let calendar = Calendar.current
        let now = Date()
        var seeded: [DeliveryRecord] = []

        for dayOffset in 0..<30 {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            // يوم راحة تقريبًا كل أسبوع، وطلبات أقل في الأيام الأقدم.
            if dayOffset % 7 == 6 { continue }
            let count = dayOffset == 0 ? Int.random(in: 3...6) : Int.random(in: 4...11)
            for index in 0..<count {
                let hour = Int.random(in: 10...22)
                let minute = Int.random(in: 0...59)
                guard let date = calendar.date(
                    bySettingHour: hour, minute: minute, second: 0, of: day
                ), date <= now else { continue }
                let km = Double.random(in: 1.2...6.5)
                let base = ((3.5 + km * 1.2) * 10).rounded() / 10
                let tip = [0, 0, 0.5, 1.0, 1.5, 2.0, 3.0].randomElement() ?? 0
                seeded.append(DeliveryRecord(
                    date: date,
                    restaurantName: restaurants[(dayOffset + index) % restaurants.count],
                    basePay: base,
                    tip: tip,
                    distanceKm: (km * 10).rounded() / 10
                ))
            }
        }
        records = seeded.sorted { $0.date < $1.date }
    }
}
