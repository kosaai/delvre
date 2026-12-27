import Charts
import SwiftUI

/// شاشة الإحصائيات: اليوم / الأسبوع / الشهر مع رسم بياني وبطاقات تفاصيل.
struct StatsView: View {
    let store: StatsStore
    @State private var period: StatsPeriod = .today

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("الفترة", selection: $period) {
                        ForEach(StatsPeriod.allCases) { period in
                            Text(period.rawValue).tag(period)
                        }
                    }
                    .pickerStyle(.segmented)

                    summaryGrid
                    chartCard
                    recentCard
                }
                .padding(16)
            }
            .navigationTitle("الإحصائيات")
        }
    }

    private var summary: StatsStore.Summary {
        store.summary(in: period)
    }

    // MARK: - بطاقات الأرقام

    private var summaryGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            statCard(
                title: "الطلبات",
                value: "\(summary.orders)",
                icon: "bag.fill"
            )
            statCard(
                title: "الأرباح",
                value: moneyText(summary.earnings),
                icon: "eurosign.circle.fill"
            )
            statCard(
                title: "الإكراميات",
                value: moneyText(summary.tips),
                icon: "heart.fill"
            )
            statCard(
                title: "الكيلومترات",
                value: String(format: "%.1f كم", summary.kilometers),
                icon: "road.lanes"
            )
            statCard(
                title: "متوسط الربح للطلب",
                value: moneyText(summary.averagePerOrder),
                icon: "chart.line.uptrend.xyaxis"
            )
            statCard(
                title: "متوسط الكيلومترات للطلب",
                value: summary.orders > 0
                    ? String(format: "%.1f كم", summary.kilometers / Double(summary.orders))
                    : "0.0 كم",
                icon: "point.topleft.down.to.point.bottomright.curvepath"
            )
        }
    }

    private func statCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.brandBlue)
            Text(verbatim: value)
                .font(.title3.bold())
                .monospacedDigit()
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            Color.secondary.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - الرسم البياني

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(period == .today ? "طلبات اليوم حسب الساعة" : "الطلبات حسب اليوم")
                .font(.headline)
            Chart(store.buckets(in: period)) { bucket in
                BarMark(
                    x: .value("الفترة", bucket.label),
                    y: .value("الطلبات", bucket.orders)
                )
                .foregroundStyle(Color.brandBlue)
                .cornerRadius(4)
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .frame(height: 200)
            .accessibilityLabel("رسم بياني لعدد الطلبات في فترة \(period.rawValue)")
        }
        .padding(16)
        .background(
            Color.secondary.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }

    // MARK: - آخر التوصيلات في الفترة

    private var recentCard: some View {
        let recent = store.records(in: period)
            .sorted { $0.date > $1.date }
            .prefix(10)
        return VStack(alignment: .leading, spacing: 12) {
            Text("آخر التوصيلات")
                .font(.headline)
            if recent.isEmpty {
                Text("لا توجد توصيلات في هذه الفترة بعد.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(recent)) { record in
                    HStack(spacing: 12) {
                        Image(systemName: "fork.knife")
                            .foregroundStyle(Color.brandBlue)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.restaurantName)
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: record.date.formatted(
                                .dateTime.day().month().hour().minute()
                                    .locale(Locale(identifier: "ar"))
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(verbatim: moneyText(record.totalPay))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                            Text(verbatim: String(format: "%.1f كم", record.distanceKm))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    if record.id != recent.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .background(
            Color.secondary.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }
}
