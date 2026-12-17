import SwiftUI
import SwiftData
import UIKit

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

    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    @MainActor
    func apply() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = userInterfaceStyle
            }
        }
    }
}

@Observable @MainActor
final class ProfilePhotoStore {
    var image: UIImage?

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("profile-photo.jpg")
    }

    init() {
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let img = UIImage(data: data) else {
            image = nil
            return
        }
        image = img
    }

    func save(data: Data) {
        guard let raw = UIImage(data: data) else { return }
        let prepared = Self.resizedSquare(raw, maxDimension: 512)
        guard let jpeg = prepared.jpegData(compressionQuality: 0.85) else { return }
        let url = Self.fileURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        do {
            try jpeg.write(to: url, options: .atomic)
            image = prepared
        } catch {
            print("PROFILE PHOTO SAVE ERROR:", error)
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: Self.fileURL)
        image = nil
    }

    private static func resizedSquare(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let side = min(size.width, size.height)
        let targetSide = min(side, maxDimension)
        let scale = targetSide / side
        let scaledWidth = size.width * scale
        let scaledHeight = size.height * scale
        let origin = CGPoint(
            x: (targetSide - scaledWidth) / 2,
            y: (targetSide - scaledHeight) / 2
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: targetSide, height: targetSide), format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: origin, size: CGSize(width: scaledWidth, height: scaledHeight)))
        }
    }
}

@main
struct LensyIOSApp: App {
    let container: ModelContainer?
    let storageError: String?
    @State private var auth = AuthStore()
    @State private var profilePhoto = ProfilePhotoStore()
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
            Group {
                if let container, let sync, let notifier {
                    IOSContentView()
                        .environment(auth)
                        .environment(profilePhoto)
                        .environment(sync)
                        .environment(notifier)
                        .modelContainer(container)
                } else {
                    ContentUnavailableView {
                        Label("Storage Unavailable", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(storageError ?? "Lensy couldn't open its local database. Restart the app or reinstall if the problem persists.")
                    }
                }
            }
            .preferredColorScheme(appTheme.colorScheme)
            .onAppear { appTheme.apply() }
            .onChange(of: themeRaw) { appTheme.apply() }
        }
    }
}
