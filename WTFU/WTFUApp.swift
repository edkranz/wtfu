import SwiftData
import SwiftUI

@main
struct WTFUApp: App {
    init() {
        AppServices.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(AppServices.shared.container)
        .backgroundTask(.appRefresh(SyncEngine.refreshTaskID)) {
            await AppServices.backgroundSync()
        }
    }
}

/// Replaced in Task 10.
struct RootView: View {
    var body: some View { Text("Wake the f*** up!") }
}
