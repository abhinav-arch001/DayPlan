import AppKit
import ServiceManagement
import SwiftUI

@main
struct DayPlanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var store = PlanStoreHolder.shared.store

    var body: some Scene {
        MenuBarExtra("DayPlan", systemImage: "checklist") {
            Button(store.isVisible ? "Hide Desktop Checklist" : "Show Desktop Checklist") {
                appDelegate.toggleVisibility()
            }
            .keyboardShortcut("h")

            Divider()

            Button {
                store.widgetMode = .desktopPinned
                if !store.isVisible { appDelegate.toggleVisibility() }
            } label: {
                Label(
                    "Pin to Desktop",
                    systemImage: store.widgetMode == .desktopPinned ? "checkmark" : "macwindow.on.rectangle"
                )
            }

            Button {
                store.widgetMode = .floating
                if !store.isVisible { appDelegate.toggleVisibility() }
            } label: {
                Label(
                    "Float on Top",
                    systemImage: store.widgetMode == .floating ? "checkmark" : "pin"
                )
            }

            Divider()

            Button {
                store.isPositionLocked.toggle()
            } label: {
                Label(
                    store.isPositionLocked ? "Unlock Position" : "Lock Position",
                    systemImage: store.isPositionLocked ? "lock.fill" : "lock.open"
                )
            }

            Button("Reset Position") {
                appDelegate.resetPosition()
            }

            Divider()

            Button("New AI Goal...") {
                appDelegate.openNewGoal()
            }
            .keyboardShortcut("n")

            Button("AI Provider Settings...") {
                appDelegate.openSettings()
            }
            .keyboardShortcut(",")

            Button("Open Landing Page...") {
                appDelegate.openLandingPage()
            }

            Divider()

            Button("Quit DayPlan") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

@MainActor
final class PlanStoreHolder {
    static let shared = PlanStoreHolder()
    let store = PlanStore()
    let authStore = AuthStore()
    private init() {}
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: DesktopWidgetPanel!
    private var landingWindow: NSWindow?
    private let store = PlanStoreHolder.shared.store
    private let authStore = PlanStoreHolder.shared.authStore
    private let uiState = WidgetUIState()

    private let frameKey = "DayPlan.windowFrame"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupPanel()

        store.onWindowConfigChanged = { [weak self] in
            guard let self else { return }
            self.panel.applyConfig(mode: self.store.widgetMode, isLocked: self.store.isPositionLocked)
        }

        store.onRoadmapChanged = { [weak self] roadmap in
            guard let self, self.authStore.isAuthenticated else { return }
            Task {
                try? await self.authStore.syncRoadmapToCloud(roadmap)
            }
        }

        if !store.hasCompletedOnboarding {
            showLandingWindow()
        }
    }

    private func setupPanel() {
        let initialFrame = loadSavedFrame() ?? defaultFrame()
        panel = DesktopWidgetPanel(contentRect: initialFrame)
        panel.delegate = self

        let rootView = ContentView(store: store, uiState: uiState)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        panel.applyConfig(mode: store.widgetMode, isLocked: store.isPositionLocked)
        panel.makeKeyAndOrderFront(nil)
    }

    func openLandingPage() {
        showLandingWindow()
    }

    private func showLandingWindow() {
        if let existing = landingWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = LandingView(
            store: store,
            authStore: authStore,
            onEnableAndPin: { [weak self] enableLaunchAtLogin in
                guard let self else { return }
                if enableLaunchAtLogin {
                    try? SMAppService.mainApp.register()
                }
                self.store.hasCompletedOnboarding = true
                self.panel.applyConfig(mode: self.store.widgetMode, isLocked: self.store.isPositionLocked)
                self.panel.makeKeyAndOrderFront(nil)
            },
            onOpenAISettings: { [weak self] in
                self?.openSettings()
            }
        )

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 560),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "DayPlan"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(red: 0.045, green: 0.048, blue: 0.065, alpha: 1.0)
        window.center()
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.landingWindow = window
    }

    func toggleVisibility() {
        if store.isVisible {
            panel.orderOut(nil)
            store.isVisible = false
        } else {
            panel.applyConfig(mode: store.widgetMode, isLocked: store.isPositionLocked)
            panel.makeKeyAndOrderFront(nil)
            store.isVisible = true
        }
    }

    func resetPosition() {
        let frame = defaultFrame()
        panel.setFrame(frame, display: true, animate: true)
        saveFrame(frame)
        if !store.isVisible { toggleVisibility() }
    }

    func openNewGoal() {
        if !store.isVisible { toggleVisibility() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        uiState.activeSheet = .newGoal
    }

    func openSettings() {
        if !store.isVisible { toggleVisibility() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        uiState.activeSheet = .settings
    }

    func windowDidMove(_ notification: Notification) {
        saveFrame(panel.frame)
    }

    func windowDidResize(_ notification: Notification) {
        saveFrame(panel.frame)
    }

    private func defaultFrame() -> NSRect {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width: CGFloat = 356
        let height: CGFloat = 480
        let margin: CGFloat = 28
        return NSRect(
            x: screenFrame.maxX - width - margin,
            y: screenFrame.maxY - height - margin,
            width: width,
            height: height
        )
    }

    private func saveFrame(_ frame: NSRect) {
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: frameKey)
    }

    private func loadSavedFrame() -> NSRect? {
        guard let str = UserDefaults.standard.string(forKey: frameKey) else { return nil }
        let rect = NSRectFromString(str)
        guard rect.width >= 300, rect.height >= 280 else { return nil }
        return rect
    }
}
