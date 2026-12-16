import SwiftUI
import SwiftData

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
            if phase == .active || phase == .background {
                Task { await sync.sync() }
            }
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
        .confirmationDialog(
            "Some records haven't synced",
            isPresented: $confirmSignOut,
            titleVisibility: .visible
        ) {
            Button("Sign out and discard them", role: .destructive) {
                Task { await finishSignOut() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They only exist on this device. Check your connection and try again, or sign out and lose them.")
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
            .padding(.bottom, 70)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func requestSignOut() async {
        await sync.sync(force: true)
        if sync.unsyncedCount() > 0 {
            confirmSignOut = true
        } else {
            await finishSignOut()
        }
    }

    private func finishSignOut() async {
        await auth.signOut()
        sync.wipeLocal()
        tab = .timer
    }
}

struct IOSAccountMenu: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NotificationService.self) private var notifier
    let onRequestSignOut: () -> Void

    var body: some View {
        Menu {
            if let email = auth.email { Text(email) }
            Divider()
            Button {
                notifier.openSettings()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            Divider()
            Button("Sign out", role: .destructive, action: onRequestSignOut)
        } label: {
            Image(systemName: "person.crop.circle")
        }
    }
}
