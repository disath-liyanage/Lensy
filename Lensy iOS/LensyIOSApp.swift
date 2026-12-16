import SwiftUI
import SwiftData

enum AppTheme: String, CaseIterable, Hashable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@main
struct LensyIOSApp: App {
    let container: ModelContainer?
    let storageError: String?
    @State private var auth = AuthStore()
    @State private var sync: SyncService?
    @State private var notifier: NotificationService?
    @AppStorage("appTheme") private var themeRaw = AppTheme.system.rawValue

    private var appTheme: AppTheme {
        AppTheme(rawValue: themeRaw) ?? .system
    }

    init() {
        do {
            let c = try ModelContainer(for: WearSession.self)
            container = c
            storageError = nil

            let s = SyncService(container: c)
            let n = NotificationService()
            n.sync = s
            s.notifier = n
            SyncService.shared = s
            s.refreshActive()
            _sync = State(initialValue: s)
            _notifier = State(initialValue: n)
        } catch {
            print("CONTAINER ERROR:", error)
            container = nil
            storageError = error.localizedDescription
            _sync = State(initialValue: nil)
            _notifier = State(initialValue: nil)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container, let sync, let notifier {
                IOSContentView()
                    .environment(auth)
                    .environment(sync)
                    .environment(notifier)
                    .modelContainer(container)
                    .preferredColorScheme(appTheme.colorScheme)
            } else {
                ContentUnavailableView {
                    Label("Storage Unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(storageError ?? "Lensy couldn't open its local database. Restart the app or reinstall if the problem persists.")
                }
                .preferredColorScheme(appTheme.colorScheme)
            }
        }
    }
}
