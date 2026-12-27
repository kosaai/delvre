import SwiftUI

@main
struct CourierApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(.brandBlue)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        }
    }
}
