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
    @State private var confirmSignOut = false
    @State private var hasUnsyncedOnSignOut = false

    private var sessions: [WearSession] { all.filter { $0.deletedAt == nil } }

    var body: some View {
        Group {
            if auth.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !auth.isLoggedIn {
                IOSLoginView()
            } else {
                mainView
            }
        }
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
        }
        .onChange(of: auth.isLoggedIn) { _, loggedIn in
            if loggedIn { Task { await notifier.requestAccess() } }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task { await sync.sync() }
            case .background:
                syncInBackground()
            default:
                break
            }
        }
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
        .safeAreaInset(edge: .bottom) { undoToast }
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
            .padding(.bottom, 16)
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
            Image(systemName: "person.crop.circle")
        }
    }
}
