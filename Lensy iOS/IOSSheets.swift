import PhotosUI
import SwiftUI
import UIKit

struct IOSLoginView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(SyncService.self) private var sync

    enum Field: Hashable { case email, password }

    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var busy = false
    @FocusState private var focus: Field?

    private var canSubmit: Bool { !email.isEmpty && !password.isEmpty && !busy }

    private func submit() {
        guard canSubmit else { return }
        focus = nil
        busy = true
        Task {
            await auth.signIn(
                email: email.trimmingCharacters(in: .whitespaces),
                password: password
            )
            if auth.isLoggedIn { await sync.sync(force: true) }
            busy = false
        }
    }

    private var background: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            RadialGradient(
                colors: [Color.accentColor.opacity(0.22), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 460
            )
            RadialGradient(
                colors: [Color.purple.opacity(0.14), .clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
    }

    private func field<Content: View>(
        icon: String,
        focused: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(focused ? Color.accentColor : Color.secondary)
                .frame(width: 20)
            HStack(spacing: 8) {
                content()
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    focused ? Color.accentColor : Color.primary.opacity(0.1),
                    lineWidth: focused ? 2 : 1
                )
        )
        .animation(.snappy(duration: 0.15), value: focused)
    }

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color.accentColor.gradient)
                                .frame(width: 80, height: 80)
                            Image(systemName: "eye.fill")
                                .font(.system(size: 36, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .shadow(color: Color.accentColor.opacity(0.3), radius: 14, y: 6)

                        Text("Welcome to Lensy")
                            .font(.title.weight(.semibold))
                        Text("Sign in to track your lens wear")
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 12) {
                        field(icon: "envelope", focused: focus == .email) {
                            TextField("Email", text: $email)
                                .keyboardType(.emailAddress)
                                .textContentType(.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.next)
                                .focused($focus, equals: .email)
                                .onSubmit { focus = .password }
                        }

                        field(icon: "lock", focused: focus == .password) {
                            if showPassword {
                                TextField("Password", text: $password)
                                    .textContentType(.password)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .submitLabel(.go)
                                    .focused($focus, equals: .password)
                                    .onSubmit(submit)
                            } else {
                                SecureField("Password", text: $password)
                                    .textContentType(.password)
                                    .submitLabel(.go)
                                    .focused($focus, equals: .password)
                                    .onSubmit(submit)
                            }
                            Button {
                                showPassword.toggle()
                                focus = .password
                            } label: {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let e = auth.errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(e)
                                .font(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.red)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    Button(action: submit) {
                        ZStack {
                            Text("Sign in")
                                .opacity(busy ? 0 : 1)
                            if busy {
                                ProgressView()
                                    .tint(.white)
                            }
                        }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            Color.accentColor.opacity(canSubmit || busy ? 1 : 0.4),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSubmit)
                }
                .padding(24)
                .frame(maxWidth: 420)
                .padding(.top, 48)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            auth.errorMessage = nil
        }
    }
}

struct IOSStartTimeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("wearLimitHours") private var limit = 14
    @State private var start: Date

    let title: String
    let confirmTitle: String
    let showsWornSoFar: Bool
    let onConfirm: (Date) -> Void

    private let nudges = [-60, -30, -15, -5, 5, 15]

    init(
        title: String,
        confirmTitle: String,
        initial: Date,
        showsWornSoFar: Bool,
        onConfirm: @escaping (Date) -> Void
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.showsWornSoFar = showsWornSoFar
        self.onConfirm = onConfirm
        _start = State(initialValue: initial)
    }

    private func label(_ m: Int) -> String {
        let sign = m < 0 ? "-" : "+"
        let a = abs(m)
        return a >= 60 ? "\(sign)\(a / 60)h" : "\(sign)\(a)m"
    }

    private func nudge(_ m: Int) {
        start = min(start.addingTimeInterval(Double(m) * 60), Date.now)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                DatePicker("Put on at", selection: $start, in: ...Date.now)
                    .datePickerStyle(.compact)
                    .padding(16)
                    .background(
                        Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
                    spacing: 8
                ) {
                    ForEach(nudges, id: \.self) { m in
                        Button { nudge(m) } label: {
                            Text(label(m))
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(m > 0 && start.addingTimeInterval(Double(m) * 60) > Date.now)
                        .opacity(m > 0 && start.addingTimeInterval(Double(m) * 60) > Date.now ? 0.4 : 1)
                    }
                }

                HStack(spacing: 0) {
                    let limitSecs = Double(limit) * 3600
                    let wornSecs = Date.now.timeIntervalSince(start)
                    let removeAt = start.addingTimeInterval(limitSecs)

                    if showsWornSoFar {
                        PreviewStat(
                            title: "Worn so far",
                            main: wornSecs <= 0 ? "0m" : hm(wornSecs / 3600),
                            sub: wornSecs > limitSecs ? "Over limit" : " "
                        )
                    } else {
                        PreviewStat(
                            title: "Put on",
                            main: start.formatted(date: .omitted, time: .shortened),
                            sub: start.formatted(.dateTime.month(.abbreviated).day())
                        )
                    }
                    Divider().frame(height: 36).padding(.horizontal, 14)
                    PreviewStat(
                        title: "Remove at",
                        main: removeAt.formatted(date: .omitted, time: .shortened),
                        sub: removeAt.formatted(.dateTime.month(.abbreviated).day())
                    )
                }
                .padding(16)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )

                Spacer()
            }
            .padding(20)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle) {
                        onConfirm(start)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: start)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }
}

struct IOSWornTimeSheet: View {
    @Environment(SyncService.self) private var sync

    var body: some View {
        IOSStartTimeSheet(
            title: "Already wearing them?",
            confirmTitle: "Start",
            initial: Date.now.addingTimeInterval(-3600),
            showsWornSoFar: false
        ) { sync.start(at: $0) }
    }
}

struct IOSAdjustStartSheet: View {
    @Environment(SyncService.self) private var sync
    let initial: Date

    var body: some View {
        IOSStartTimeSheet(
            title: "Adjust start time",
            confirmTitle: "Save",
            initial: initial,
            showsWornSoFar: true
        ) { sync.adjustStart(to: $0) }
    }
}

struct IOSSessionEditor: View {
    @Environment(SyncService.self) private var sync
    @Environment(\.dismiss) private var dismiss
    let session: WearSession?
    private let wasRunning: Bool

    @State private var start: Date
    @State private var end: Date
    @State private var running: Bool
    @State private var note: String

    init(session: WearSession?) {
        self.session = session
        let active = session != nil && session?.endedAt == nil
        wasRunning = active
        _start = State(initialValue: session?.startedAt ?? Date.now.addingTimeInterval(-8 * 3600))
        _end = State(initialValue: session?.endedAt ?? .now)
        _running = State(initialValue: active)
        _note = State(initialValue: session?.note ?? "")
    }

    private var valid: Bool { running || end > start }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Lenses in", selection: $start, in: ...Date.now)
                if wasRunning {
                    Toggle("Still running", isOn: $running)
                }
                if !running {
                    DatePicker("Lenses out", selection: $end, in: ...Date.now)
                    LabeledContent("Duration") {
                        Text(valid ? hm(end.timeIntervalSince(start) / 3600) : "End must be after start")
                            .foregroundStyle(valid ? Color.secondary : Color.red)
                    }
                }
                TextField("Note", text: $note, axis: .vertical)
                    .lineLimit(1...4)
            }
            .navigationTitle(session == nil ? "Add session" : "Edit session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        sync.save(session, start: start, end: running ? nil : end, note: note)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }
}

private struct InlineStepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String = ""

    private var canDecrement: Bool { value > range.lowerBound }
    private var canIncrement: Bool { value < range.upperBound }

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            HStack(spacing: 12) {
                Button {
                    if canDecrement { value -= 1 }
                } label: {
                    Image(systemName: "minus")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 30, height: 30)
                        .background(.quaternary.opacity(0.6), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canDecrement)
                .opacity(canDecrement ? 1 : 0.35)
                .accessibilityLabel("Decrease \(title)")

                Text(unit.isEmpty ? "\(value)" : "\(value)\(unit)")
                    .font(.body.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 44)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText(value: Double(value)))

                Button {
                    if canIncrement { value += 1 }
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 30, height: 30)
                        .background(.quaternary.opacity(0.6), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canIncrement)
                .opacity(canIncrement ? 1 : 0.35)
                .accessibilityLabel("Increase \(title)")
            }
            .sensoryFeedback(.selection, trigger: value)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(unit.isEmpty ? "\(value)" : "\(value)\(unit)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                if canIncrement { value += 1 }
            case .decrement:
                if canDecrement { value -= 1 }
            @unknown default:
                break
            }
        }
    }
}

struct IOSSettingsSheet: View {
    @Environment(AuthStore.self) private var auth
    @Environment(ProfilePhotoStore.self) private var profilePhoto
    @Environment(SyncService.self) private var sync
    @Environment(NotificationService.self) private var notifier
    @Environment(\.dismiss) private var dismiss

    @AppStorage("wearLimitHours") private var limit = 14
    @AppStorage("maxDaysPerWeek") private var maxDays = 6
    @AppStorage("putOnReminder") private var putOnOn = true
    @AppStorage("removeReminder") private var removeOn = true
    @AppStorage("putOnMinutes") private var putOnMinutes = 480
    @AppStorage("snoozeMinutes") private var snooze = 15
    @AppStorage("appTheme") private var themeRaw = AppTheme.system.rawValue

    @State private var pickedPhoto: PhotosPickerItem?

    private var appTheme: AppTheme {
        AppTheme(rawValue: themeRaw) ?? .system
    }

    private var putOnTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: putOnMinutes / 60,
                    minute: putOnMinutes % 60,
                    second: 0,
                    of: .now
                ) ?? .now
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                putOnMinutes = (c.hour ?? 8) * 60 + (c.minute ?? 0)
            }
        )
    }

    private var settingsKey: String {
        "\(limit)|\(maxDays)|\(putOnOn)|\(removeOn)|\(putOnMinutes)|\(snooze)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    HStack(spacing: 14) {
                        Group {
                            if let image = profilePhoto.image {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 72, height: 72)
                                    .clipShape(Circle())
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                                    )
                            } else {
                                Image(systemName: "person.crop.circle.fill")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 72, height: 72)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            if let email = auth.email {
                                Text(email)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            HStack(spacing: 14) {
                                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                    HStack(spacing: 5) {
                                        Image(systemName: profilePhoto.image == nil ? "photo.badge.plus" : "photo")
                                        Text(profilePhoto.image == nil ? "Add Photo" : "Change Photo")
                                    }
                                    .font(.subheadline.weight(.medium))
                                }
                                .buttonStyle(.borderless)

                                if profilePhoto.image != nil {
                                    Button(role: .destructive) {
                                        profilePhoto.remove()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "trash")
                                            Text("Remove")
                                        }
                                        .font(.subheadline.weight(.medium))
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Appearance") {
                    HStack(spacing: 6) {
                        ForEach(AppTheme.allCases, id: \.self) { theme in
                            let selected = appTheme == theme
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    themeRaw = theme.rawValue
                                }
                                theme.apply()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: theme.icon)
                                        .font(.caption.weight(.semibold))
                                    Text(theme.rawValue)
                                        .font(.subheadline.weight(.medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                                .background(
                                    selected ? Color.primary.opacity(0.12) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }

                Section("Wear") {
                    InlineStepperRow(title: "Wear Time", value: $limit, range: 4...20, unit: "h")
                    InlineStepperRow(title: "Max Days per Week", value: $maxDays, range: 1...7)
                }

                Section("Reminders") {
                    Toggle("Remind me to put Lenses in", isOn: $putOnOn)
                    if putOnOn {
                        DatePicker("Time", selection: putOnTime, displayedComponents: .hourAndMinute)
                    }
                    Toggle("Remind me to take Lenses out", isOn: $removeOn)
                    Picker("Snooze for", selection: $snooze) {
                        ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) min").tag($0) }
                    }
                    if notifier.denied {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notifications are turned off for Lensy. Turn them on in Settings.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                        }
                    }
                }

                Section("Sync") {
                    HStack(spacing: 10) {
                        switch sync.state {
                        case .idle:
                            Image(systemName: "icloud")
                                .foregroundStyle(.secondary)
                            Text("Not synced yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        case .syncing:
                            ProgressView()
                                .controlSize(.small)
                            Text("Syncing...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        case .synced(let date):
                            Image(systemName: "checkmark.icloud.fill")
                                .foregroundStyle(.green)
                            Text(date.formatted(date: .omitted, time: .shortened))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        case .failed(let message):
                            Image(systemName: "exclamationmark.icloud.fill")
                                .foregroundStyle(.orange)
                            Text(message)
                                .font(.subheadline)
                                .foregroundStyle(.orange)
                        }

                        Spacer()

                        Button("Sync now") {
                            Task { await sync.sync(force: true) }
                        }
                        .disabled(sync.state == .syncing)
                    }
                }

            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(appTheme.colorScheme)
        .onAppear { appTheme.apply() }
        .onChange(of: settingsKey) { sync.replanReminders() }
        .onChange(of: pickedPhoto) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    profilePhoto.save(data: data)
                }
                pickedPhoto = nil
            }
        }
        .task { await notifier.refreshAuthorization() }
    }
}
