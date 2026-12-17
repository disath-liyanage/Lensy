import SwiftUI
import UIKit

struct LensyLogoMark: View {
    @Environment(\.colorScheme) private var colorScheme
    var size: CGFloat = 80

    var body: some View {
        let radius = size * 0.24
        let inset = size * 0.14

        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.95) : Color.white)

            Image("LensyLogo")
                .resizable()
                .scaledToFit()
                .padding(inset)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.06),
                    lineWidth: 0.75
                )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08),
            radius: size * 0.18,
            y: size * 0.08
        )
    }
}

private struct IrisHoleShape: Shape {
    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        if radius > 0 {
            let hole = CGRect(
                x: rect.midX - radius,
                y: rect.midY - radius,
                width: radius * 2,
                height: radius * 2
            )
            path.addEllipse(in: hole)
        }
        return path
    }
}

struct IOSSplashView: View {
    let ready: Bool
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var logoScale: CGFloat = 1.0
    @State private var logoOpacity: Double = 1.0
    @State private var clickRingScale: CGFloat = 0.85
    @State private var clickRingOpacity: Double = 0.0
    @State private var revealRadius: CGFloat = 0
    @State private var overlayOpacity: Double = 1.0
    @State private var didAnimate = false
    @State private var clickTrigger = false

    var body: some View {
        GeometryReader { geo in
            let maxRadius = hypot(geo.size.width / 2, geo.size.height / 2) + 24

            ZStack {
                Color(uiColor: .systemBackground)

                Circle()
                    .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1.5)
                    .frame(width: 112, height: 112)
                    .scaleEffect(clickRingScale)
                    .opacity(clickRingOpacity)
                    .allowsHitTesting(false)

                LensyLogoMark(size: 96)
                    .scaleEffect(logoScale)
                    .opacity(logoOpacity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(IrisHoleShape(radius: revealRadius), style: FillStyle(eoFill: true))
            .opacity(overlayOpacity)
            .sensoryFeedback(.impact(weight: .light), trigger: clickTrigger)
            .task(id: ready) {
                guard ready, !didAnimate else { return }
                didAnimate = true
                await runAnimation(maxRadius: maxRadius)
            }
        }
        .ignoresSafeArea()
    }

    @MainActor
    private func runAnimation(maxRadius: CGFloat) async {
        try? await Task.sleep(for: .milliseconds(320))

        if reduceMotion {
            withAnimation(.easeOut(duration: 0.3)) {
                overlayOpacity = 0
            }
            try? await Task.sleep(for: .milliseconds(320))
            onFinished()
            return
        }

        // Beat 1: Crisp logo "click" press-in with subtle ring pulse
        clickTrigger.toggle()
        withAnimation(.spring(response: 0.16, dampingFraction: 0.65)) {
            logoScale = 0.82
        }
        clickRingScale = 0.85
        clickRingOpacity = 0.75
        withAnimation(.easeOut(duration: 0.24)) {
            clickRingScale = 1.45
            clickRingOpacity = 0
        }

        try? await Task.sleep(for: .milliseconds(150))

        // Beat 2: Right after the click, logo disappears while the circle opens from the center
        withAnimation(.easeIn(duration: 0.22)) {
            logoScale = 0.6
            logoOpacity = 0
        }
        withAnimation(.easeInOut(duration: 0.5)) {
            revealRadius = maxRadius
        }

        try? await Task.sleep(for: .milliseconds(520))
        onFinished()
    }
}

struct IOSLoginView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(SyncService.self) private var sync
    @Environment(\.colorScheme) private var colorScheme

    enum Field: Hashable { case email, password }

    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var busy = false
    @FocusState private var focus: Field?

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty && !busy
    }

    private func submit() {
        guard canSubmit else { return }
        focus = nil
        busy = true
        Task {
            await auth.signIn(
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            if auth.isLoggedIn { await sync.sync(force: true) }
            busy = false
        }
    }

    private func inputField<Content: View>(
        icon: String,
        focused: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(focused ? Color.accentColor : Color.secondary)
                .frame(width: 18)

            HStack(spacing: 8) {
                content()
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    focused
                        ? Color.accentColor
                        : Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.08),
                    lineWidth: focused ? 1.5 : 1
                )
        )
        .animation(.snappy(duration: 0.18), value: focused)
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()

            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: 32)

                        VStack(spacing: 32) {
                            VStack(spacing: 14) {
                                LensyLogoMark(size: 82)

                                Text("Lensy")
                                    .font(.system(size: 32, weight: .bold, design: .rounded))
                                    .tracking(-0.5)
                            }

                            VStack(spacing: 12) {
                                inputField(icon: "envelope", focused: focus == .email) {
                                    TextField("Email", text: $email)
                                        .keyboardType(.emailAddress)
                                        .textContentType(.emailAddress)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .submitLabel(.next)
                                        .focused($focus, equals: .email)
                                        .onSubmit { focus = .password }
                                }

                                inputField(icon: "lock", focused: focus == .password) {
                                    Group {
                                        if showPassword {
                                            TextField("Password", text: $password)
                                                .textInputAutocapitalization(.never)
                                                .autocorrectionDisabled()
                                        } else {
                                            SecureField("Password", text: $password)
                                        }
                                    }
                                    .textContentType(.password)
                                    .submitLabel(.go)
                                    .focused($focus, equals: .password)
                                    .onSubmit(submit)

                                    Button {
                                        showPassword.toggle()
                                        focus = .password
                                    } label: {
                                        Image(systemName: showPassword ? "eye.slash" : "eye")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .contentTransition(.symbolEffect(.replace))
                                            .frame(width: 28, height: 28)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(showPassword ? "Hide password" : "Show password")
                                }
                            }

                            if let e = auth.errorMessage {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .font(.subheadline)
                                        .padding(.top, 1)
                                    Text(e)
                                        .font(.footnote)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(.red)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    Color.red.opacity(colorScheme == .dark ? 0.16 : 0.08),
                                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                                )
                                .transition(.opacity.combined(with: .move(edge: .top)))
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
                                .frame(height: 52)
                                .background(
                                    Color.accentColor.opacity(canSubmit || busy ? 1 : 0.35),
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(!canSubmit)
                            .animation(.snappy(duration: 0.18), value: canSubmit)
                        }
                        .frame(maxWidth: 380)

                        Spacer(minLength: 32)

                        Text("Your wear sessions sync across your devices.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 16)
                    }
                    .padding(.horizontal, 28)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { focus = nil }
        .animation(.snappy(duration: 0.22), value: auth.errorMessage)
        .sensoryFeedback(.impact(weight: .light), trigger: busy)
        .onAppear {
            auth.errorMessage = nil
        }
    }
}
