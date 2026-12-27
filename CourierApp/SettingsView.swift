import SwiftUI

/// شاشة الإعدادات: ملف المندوب، المركبة، الإشعارات، الاهتزاز، الخريطة، المظهر.
struct SettingsView: View {
    let store: StatsStore

    @AppStorage(SettingsKey.courierName) private var courierName = "أبو لؤي"
    @AppStorage(SettingsKey.vehicle) private var vehicleRaw = Vehicle.bicycle.rawValue
    @AppStorage(SettingsKey.notifications) private var notificationsEnabled = true
    @AppStorage(SettingsKey.haptics) private var hapticsEnabled = true
    @AppStorage(SettingsKey.mapStyle) private var mapStyleRaw = MapStyleChoice.standard.rawValue
    @AppStorage(SettingsKey.appearance) private var appearanceRaw = AppearanceChoice.system.rawValue

    @State private var showResetConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section("المندوب") {
                    TextField("اسم المندوب", text: $courierName)
                        .textContentType(.name)
                    Picker("المركبة", selection: $vehicleRaw) {
                        ForEach(Vehicle.allCases) { vehicle in
                            Label(vehicle.rawValue, systemImage: vehicle.systemImage)
                                .tag(vehicle.rawValue)
                        }
                    }
                }

                Section("التنبيهات") {
                    Toggle("إشعارات الطلبات", isOn: $notificationsEnabled)
                    Toggle("الاهتزاز", isOn: $hapticsEnabled)
                }

                Section("الخريطة والمظهر") {
                    Picker("نمط الخريطة", selection: $mapStyleRaw) {
                        ForEach(MapStyleChoice.allCases) { style in
                            Text(style.rawValue).tag(style.rawValue)
                        }
                    }
                    Picker("المظهر", selection: $appearanceRaw) {
                        ForEach(AppearanceChoice.allCases) { appearance in
                            Text(appearance.rawValue).tag(appearance.rawValue)
                        }
                    }
                }

                Section("البيانات") {
                    Button(role: .destructive) {
                        showResetConfirmation = true
                    } label: {
                        Label("تصفير الإحصائيات", systemImage: "trash")
                    }
                }

                Section("حول التطبيق") {
                    LabeledContent("الإصدار", value: appVersion)
                    LabeledContent("الخرائط", value: "Apple Maps")
                }
            }
            .navigationTitle("الإعدادات")
            .confirmationDialog(
                "تصفير الإحصائيات؟",
                isPresented: $showResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("تصفير", role: .destructive) {
                    store.reset()
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("ستُحذف كل سجلات التوصيل والإحصائيات نهائيًا.")
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "2"
        return "\(version) (\(build))"
    }
}
