import SwiftUI

enum AuthMode: String, CaseIterable, Identifiable {
    case signIn = "Sign In"
    case register = "Register"
    case forgotPassword = "Forgot"
    case confirmLink = "Confirm"

    var id: Self { self }
}

struct AuthSheet: View {
    @ObservedObject var authStore: AuthStore
    @State var mode: AuthMode
    @Environment(\.dismiss) private var dismiss

    @State private var email: String = ""
    @State private var password: String = ""
    @State private var codeOrLink: String = ""
    @State private var newPassword: String = ""
    @State private var resetEmailSent: Bool = false

    @State private var isLoading: Bool = false
    @State private var statusMessage: String?
    @State private var isError: Bool = false

    private let bgObsidian = Color(red: 0.06, green: 0.065, blue: 0.085)
    private let cardSurface = Color.white.opacity(0.05)
    private let champagne = Color(red: 0.85, green: 0.73, blue: 0.48)
    private let ivory = Color(red: 0.96, green: 0.95, blue: 0.92)

    var body: some View {
        ZStack {
            bgObsidian.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                headerSection

                if mode == .signIn || mode == .register {
                    Picker("", selection: $mode) {
                        Text("Sign In").tag(AuthMode.signIn)
                        Text("Register").tag(AuthMode.register)
                    }
                    .pickerStyle(.segmented)
                }

                formFields

                if let statusMessage {
                    Text(statusMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(isError ? Color.red.opacity(0.9) : champagne)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                primaryButton

                footerLinks
            }
            .padding(24)
        }
        .frame(width: 400, height: dynamicHeight)
        .preferredColorScheme(.dark)
    }

    private var dynamicHeight: CGFloat {
        switch mode {
        case .forgotPassword:
            return resetEmailSent ? 440 : 340
        case .confirmLink:
            return 390
        case .signIn, .register:
            return 400
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(headerTitle)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(ivory)
                Text(headerSubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var headerTitle: String {
        switch mode {
        case .signIn: return "Welcome back"
        case .register: return "Create your account"
        case .forgotPassword: return "Reset your password"
        case .confirmLink: return "Confirm your email"
        }
    }

    private var headerSubtitle: String {
        switch mode {
        case .signIn, .register:
            return "Sync your roadmaps and daily progress with Supabase"
        case .forgotPassword:
            return resetEmailSent
                ? "Paste your recovery code or link and set a new password"
                : "We'll send a recovery code & link to your email"
        case .confirmLink:
            return "Paste the verification code or confirmation link from your email"
        }
    }

    @ViewBuilder
    private var formFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            inputField(label: "EMAIL", placeholder: "you@example.com", text: $email, isSecure: false)

            switch mode {
            case .signIn, .register:
                inputField(label: "PASSWORD", placeholder: "••••••••", text: $password, isSecure: true)

            case .forgotPassword:
                if resetEmailSent {
                    inputField(
                        label: "RECOVERY CODE OR LINK",
                        placeholder: "Paste 6-digit code or full link...",
                        text: $codeOrLink,
                        isSecure: false
                    )
                    inputField(
                        label: "NEW PASSWORD",
                        placeholder: "New password",
                        text: $newPassword,
                        isSecure: true
                    )
                }

            case .confirmLink:
                inputField(
                    label: "CONFIRMATION CODE OR LINK",
                    placeholder: "Paste code or https://... confirmation link",
                    text: $codeOrLink,
                    isSecure: false
                )
            }
        }
    }

    private func inputField(label: String, placeholder: String, text: Binding<String>, isSecure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(champagne.opacity(0.9))

            Group {
                if isSecure {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
            )
            .foregroundStyle(ivory)
        }
    }

    private var primaryButton: some View {
        Button {
            handlePrimaryAction()
        } label: {
            HStack {
                Spacer()
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.black)
                } else {
                    Text(primaryButtonTitle)
                        .font(.system(size: 13, weight: .semibold))
                }
                Spacer()
            }
            .padding(.vertical, 10)
            .background(champagne)
            .foregroundStyle(Color.black.opacity(0.9))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isPrimaryDisabled)
    }

    private var primaryButtonTitle: String {
        switch mode {
        case .signIn: return "Sign In"
        case .register: return "Create Account"
        case .forgotPassword: return resetEmailSent ? "Verify & Update Password" : "Send Reset Code"
        case .confirmLink: return "Confirm & Sign In"
        }
    }

    private var isPrimaryDisabled: Bool {
        if isLoading { return true }
        let hasEmail = !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        switch mode {
        case .signIn, .register:
            return !hasEmail || password.isEmpty
        case .forgotPassword:
            if !resetEmailSent { return !hasEmail }
            return !hasEmail || codeOrLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newPassword.isEmpty
        case .confirmLink:
            return codeOrLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    @ViewBuilder
    private var footerLinks: some View {
        HStack {
            if mode == .signIn {
                Button("Forgot password?") {
                    statusMessage = nil
                    resetEmailSent = false
                    mode = .forgotPassword
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(champagne.opacity(0.9))
                .buttonStyle(.plain)

                Spacer()

                Button("Paste confirm link/code") {
                    statusMessage = nil
                    mode = .confirmLink
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.6))
                .buttonStyle(.plain)
            } else if mode == .register {
                Button("Already have a confirm code or link?") {
                    statusMessage = nil
                    mode = .confirmLink
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.6))
                .buttonStyle(.plain)
            } else {
                Button("← Back to Sign In") {
                    statusMessage = nil
                    mode = .signIn
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(champagne.opacity(0.9))
                .buttonStyle(.plain)

                if mode == .forgotPassword && resetEmailSent {
                    Spacer()
                    Button("Resend code") {
                        sendResetEmail()
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.6))
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func handlePrimaryAction() {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoading = true
        statusMessage = nil
        isError = false

        Task {
            do {
                switch mode {
                case .signIn:
                    try await authStore.signIn(email: cleanEmail, password: password)
                    await finishSuccess()

                case .register:
                    try await authStore.register(email: cleanEmail, password: password)
                    await finishSuccess()

                case .forgotPassword:
                    if !resetEmailSent {
                        try await authStore.sendPasswordReset(email: cleanEmail)
                        await MainActor.run {
                            isLoading = false
                            isError = false
                            resetEmailSent = true
                            statusMessage = "Reset email sent! Paste the code or link from your email below."
                        }
                    } else {
                        try await authStore.completePasswordReset(
                            email: cleanEmail,
                            codeOrLink: codeOrLink,
                            newPassword: newPassword
                        )
                        await finishSuccess()
                    }

                case .confirmLink:
                    try await authStore.confirmWithCodeOrLink(email: cleanEmail, codeOrLink: codeOrLink, type: "signup")
                    await finishSuccess()
                }
            } catch SupabaseAuthError.confirmationRequired(let message) {
                await MainActor.run {
                    isLoading = false
                    isError = false
                    statusMessage = message
                    mode = .confirmLink
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    isError = true
                    statusMessage = error.localizedDescription
                }
            }
        }
    }

    private func sendResetEmail() {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty else { return }
        isLoading = true
        statusMessage = nil
        Task {
            do {
                try await authStore.sendPasswordReset(email: cleanEmail)
                await MainActor.run {
                    isLoading = false
                    isError = false
                    statusMessage = "Reset email resent to \(cleanEmail)."
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    isError = true
                    statusMessage = error.localizedDescription
                }
            }
        }
    }

    @MainActor
    private func finishSuccess() {
        isLoading = false
        dismiss()
    }
}
