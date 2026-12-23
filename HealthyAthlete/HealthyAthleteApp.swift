import SwiftUI
import SwiftData
import UIKit
import UserNotifications

@main
struct HealthyAthleteApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    private let container: ModelContainer
    private let sync = CoachSync.shared

    init() {
        // `-demo` (used by UI tests and screenshots): throwaway in-memory store with sample data.
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        let schema = Schema(AppSchema.models)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: demo, cloudKitDatabase: .none)
        do {
            container = try ModelContainer(for: schema, configurations: config)
        } catch {
            fatalError("Could not open the database: \(error)")
        }
        if demo {
            DemoData.seed(container.mainContext)
            if ProcessInfo.processInfo.arguments.contains("-demo-sync") { CoachSync.shared.showDemo() }
        } else {
            CoachSync.shared.start(container: container)  // stays idle until paired
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .environment(sync)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: sync.appBecameActive()
            case .background: sync.appEnteredBackground()
            default: break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // Show the rest notification even while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
