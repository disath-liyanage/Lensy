import ActivityKit
import SwiftUI
import SwiftData
import UIKit

struct IOSContentView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(SyncService.self) private var sync
    @Environment(NotificationService.self) private var notifier
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \WearSession.startedAt, order: .reverse)
    private var all: [WearSession]

    @AppStorage("wearLimitHours") private var limit = 14
    @State private var tab: MainTab = .timer
    @State private var showSplash = true
    @State private var confirmSignOut = false
    @State private var hasUnsyncedOnSignOut = false

    private var sessions: [WearSession] { all.filter { $0.deletedAt == nil } }

    var body: some View {
        ZStack {
            if !auth.isLoading {
                if !auth.isLoggedIn {
                    IOSLoginView()
                        .transition(.opacity)
                } else {
                    mainView
                        .transition(.opacity)
                }
            }

            if showSplash {
                IOSSplashView(ready: !auth.isLoading) {
                    showSplash = false
                }
                .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: auth.isLoggedIn)
        .sheet(isPresented: Binding(
            get: { notifier.showSettings },
            set: { notifier.showSettings = $0 }
        )) {
            IOSSettingsSheet()
        }
        .task {
            sync.refreshActive()
            await auth.restore()
            if auth.isLoggedIn { await notifier.requestAccess() }
            await sync.sync(force: true)
            reconcileActivity()
        }
        .onChange(of: auth.isLoggedIn) { _, loggedIn in
            if loggedIn { Task { await notifier.requestAccess() } }
            reconcileActivity()
        }
        .onChange(of: sync.activeStartedAt) { reconcileActivity() }
        .onChange(of: limit) { reconcileActivity() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task {
                    await notifier.refreshAuthorization()
                    await sync.sync()
                }
                sync.replanReminders()
                reconcileActivity()
            case .background:
                syncInBackground()
            default:
                break
            }
        }
    }

    private func reconcileActivity() {
        let start = auth.isLoggedIn ? sync.activeStartedAt : nil
        LiveActivityController.reconcile(startedAt: start, limitHours: limit)
    }

    @MainActor
    private func syncInBackground() {
        final class TokenBox {
            var id: UIBackgroundTaskIdentifier = .invalid
        }
        let box = TokenBox()
        let endTask: @MainActor () -> Void = {
            guard box.id != .invalid else { return }
            let id = box.id
            box.id = .invalid
            UIApplication.shared.endBackgroundTask(id)
        }
        box.id = UIApplication.shared.beginBackgroundTask(withName: "LensySync") {
            Task { @MainActor in endTask() }
        }
        Task { @MainActor in
            await sync.sync()
            endTask()
        }
    }

    private var mainView: some View {
        TabView(selection: $tab) {
            Tab("Timer", systemImage: MainTab.timer.icon, value: MainTab.timer) {
                IOSTimerTab(
                    sessions: sessions,
                    limit: limit,
                    onRequestSignOut: { Task { await requestSignOut() } }
                )
            }

            Tab("History", systemImage: MainTab.history.icon, value: MainTab.history) {
                IOSHistoryTab(
                    sessions: sessions,
                    limit: limit,
                    onRequestSignOut: { Task { await requestSignOut() } }
                )
            }

            Tab("Reports", systemImage: MainTab.reports.icon, value: MainTab.reports) {
                IOSReportsTab(
                    sessions: sessions,
                    limit: limit,
                    onRequestSignOut: { Task { await requestSignOut() } }
                )
            }
        }
        .overlay(alignment: .bottom) { undoToast }
        .animation(.snappy, value: sync.lastDeleted == nil)
        .sheet(isPresented: Binding(
            get: { notifier.askWornTime },
            set: { notifier.askWornTime = $0 }
        )) {
            IOSWornTimeSheet()
        }
        .alert(
            hasUnsyncedOnSignOut ? "Some records haven't synced" : "Sign out?",
            isPresented: $confirmSignOut
        ) {
            Button(hasUnsyncedOnSignOut ? "Sign out and discard them" : "Sign out", role: .destructive) {
                Task { await finishSignOut() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                hasUnsyncedOnSignOut
                    ? "They only exist on this device. Check your connection and try again, or sign out and lose them."
                    : "Are you sure you want to sign out of Lensy on this device?"
            )
        }
    }

    @ViewBuilder
    private var undoToast: some View {
        if sync.lastDeleted != nil {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                Text("Session deleted")
                Button("Undo") { sync.undoDelete() }
                    .fontWeight(.semibold)
            }
            .font(.callout)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 76)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func requestSignOut() async {
        await sync.sync(force: true)
        hasUnsyncedOnSignOut = sync.unsyncedCount() > 0
        confirmSignOut = true
    }

    private func finishSignOut() async {
        await auth.signOut()
        sync.wipeLocal()
        tab = .timer
    }
}

struct IOSAccountMenu: View {
    @Environment(AuthStore.self) private var auth
    @Environment(ProfilePhotoStore.self) private var profilePhoto
    @Environment(SyncService.self) private var sync
    @Environment(NotificationService.self) private var notifier
    let onRequestSignOut: () -> Void

    private var syncLabel: (text: String, icon: String) {
        switch sync.state {
        case .idle:
            return ("Not synced yet", "icloud")
        case .syncing:
            return ("Syncing...", "arrow.triangle.2.circlepath.icloud")
        case .synced(let date):
            return ("Synced " + date.formatted(date: .omitted, time: .shortened), "checkmark.icloud")
        case .failed(let message):
            return (message, "exclamationmark.icloud")
        }
    }

    var body: some View {
        Menu {
            if let email = auth.email { Text(email) }
            Button {
                Task { await sync.sync(force: true) }
            } label: {
                Label(syncLabel.text, systemImage: syncLabel.icon)
            }
            Divider()
            Button {
                notifier.openSettings()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            Divider()
            Button(role: .destructive, action: onRequestSignOut) {
                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            if let image = profilePhoto.image {
                Image(uiImage: image)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 34, height: 34)
                    .clipShape(Circle())
            } else {
                Image(systemName: "person.crop.circle")
            }
        }
    }
}

@MainActor
enum LiveActivityController {
    private static var inFlight: Task<Void, Never>?
    private static var pending: (startedAt: Date?, limitHours: Int)?

    static func reconcile(startedAt: Date?, limitHours: Int) {
        pending = (startedAt, limitHours)
        guard inFlight == nil else { return }
        inFlight = Task { @MainActor in
            while let next = pending {
                pending = nil
                await performReconcile(startedAt: next.startedAt, limitHours: next.limitHours)
            }
            inFlight = nil
        }
    }

    private static func performReconcile(startedAt: Date?, limitHours: Int) async {
        let all = Activity<LensyActivityAttributes>.activities

        // Ended cards the system left on the lock screen: clear them
        for a in all where a.activityState == .ended || a.activityState == .dismissed {
            await a.end(nil, dismissalPolicy: .immediate)
        }
        let live = all.filter { $0.activityState == .active || $0.activityState == .stale }

        guard let startedAt else {
            for a in live { await a.end(nil, dismissalPolicy: .immediate) }
            return
        }

        let removeAt = startedAt.addingTimeInterval(Double(limitHours) * 3600)
        let state = LensyActivityAttributes.ContentState(startedAt: startedAt, removeAt: removeAt)
        let content = ActivityContent(
            state: state,
            staleDate: removeAt > .now ? removeAt : nil
        )

        if let current = live.first {
            for extra in live.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            let inWarningZone = removeAt > .now && removeAt.timeIntervalSinceNow < Double(limitHours) * 3600 * 0.15
            if current.content.state != state || (current.activityState == .stale && removeAt > .now) || inWarningZone {
                await current.update(content)
            }
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(
            attributes: LensyActivityAttributes(),
            content: content,
            pushType: nil
        )
    }
}
