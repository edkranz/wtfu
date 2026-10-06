import SwiftData
import SwiftUI

@main
struct WTFUApp: App {
    init() {
        #if DEBUG
        ScreenshotMode.prepare(.shared)
        #endif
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
