import SwiftUI

struct LandingView: View {
    @ObservedObject var store: PlanStore
    @ObservedObject var authStore: AuthStore
    var onEnableAndPin: (Bool) -> Void
    var onOpenAISettings: () -> Void

    @State private var showIntro = false
    @State private var showFeatures = false
    @State private var activeAuthMode: AuthMode?

    private let obsidianTop = Color(red: 0.045, green: 0.048, blue: 0.065)
    private let obsidianBottom = Color(red: 0.075, green: 0.082, blue: 0.11)
    private let champagne = Color(red: 0.85, green: 0.73, blue: 0.48)
    private let ivory = Color(red: 0.96, green: 0.95, blue: 0.92)

    var body: some View {
        ZStack {
            // Luxury deep obsidian gradient + subtle champagne ambient glow
            LinearGradient(
                colors: [obsidianTop, obsidianBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [champagne.opacity(0.11), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 460
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topNavBar
                    .padding(.horizontal, 36)
                    .padding(.top, 26)

                if authStore.isAuthenticated {
                    PostSignInWorkspaceView(
                        store: store,
                        onPinToDesktop: { onEnableAndPin(true) },
                        onOpenAISettings: onOpenAISettings
                    )
                } else {
                    Spacer(minLength: 24)

                    // Intro Hero
                    VStack(spacing: 14) {
                        Text("MACOS DESKTOP COMPANION")
                            .font(.system(size: 10.5, weight: .semibold))
                            .tracking(2.2)
                            .foregroundStyle(champagne)

                        Text("Turn Long-Term Ambition\ninto Today's Checklist.")
                            .font(.system(size: 36, weight: .semibold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(ivory)
                            .lineSpacing(3)

                        Text("DayPlan uses AI to break any big goal into a calm, day-by-day roadmap—then pins only today's tasks directly onto your desktop.")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(.white.opacity(0.62))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 540)
                            .lineSpacing(3)
                    }
                    .opacity(showIntro ? 1 : 0)
                    .offset(y: showIntro ? 0 : 14)

                    Spacer(minLength: 28)

                    // Minimalist Info Grid (What DayPlan Does)
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 14),
                            GridItem(.flexible(), spacing: 14)
                        ],
                        spacing: 14
                    ) {
                        infoCard(
                            icon: "sparkles",
                            title: "AI Goal-to-Roadmap",
                            detail: "Enter a goal like \"Cover Python in 30 days\" and get a structured daily plan in seconds."
                        )
                        infoCard(
                            icon: "macwindow.on.rectangle",
                            title: "Pinned to Your Wallpaper",
                            detail: "A frosted-glass card sits quietly behind normal windows with interactive checkboxes."
                        )
                        infoCard(
                            icon: "scope",
                            title: "Only Today's Focus",
                            detail: "Zero clutter or overwhelm—DayPlan automatically surfaces only what matters today."
                        )
                        infoCard(
                            icon: "icloud.and.arrow.up",
                            title: "Local-First & Cloud Ready",
                            detail: "Works offline with Ollama or OpenAI-compatible APIs, with Supabase sync ready."
                        )
                    }
                    .padding(.horizontal, 44)
                    .opacity(showFeatures ? 1 : 0)
                    .offset(y: showFeatures ? 0 : 18)

                    Spacer(minLength: 32)
                }
            }
        }
        .frame(width: 880, height: 560)
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) {
                showIntro = true
            }
            withAnimation(.easeOut(duration: 0.65).delay(0.28)) {
                showFeatures = true
            }
        }
        .sheet(item: $activeAuthMode) { mode in
            AuthSheet(authStore: authStore, mode: mode)
        }
    }

    private var topNavBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checklist.checked")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(champagne)
                    .frame(width: 28, height: 28)
                    .background(champagne.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Text("DayPlan")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(ivory)
            }

            Spacer()

            if authStore.isAuthenticated, let email = authStore.currentSession?.userEmail {
                HStack(spacing: 10) {
                    Text(email)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.7))

                    Button("Sign Out") {
                        authStore.signOut()
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08))
                    .foregroundStyle(ivory)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 10) {
                    Button("Sign In") {
                        activeAuthMode = .signIn
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.05))
                    .foregroundStyle(ivory)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                    )
                    .buttonStyle(.plain)

                    Button("Register") {
                        activeAuthMode = .register
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 15)
                    .padding(.vertical, 7)
                    .background(champagne)
                    .foregroundStyle(Color.black.opacity(0.9))
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func infoCard(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(champagne)
                .frame(width: 32, height: 32)
                .background(champagne.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(ivory)

                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.white.opacity(0.035))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}
