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
    private init() {}
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: DesktopWidgetPanel!
    private var onboardingWindow: NSWindow?
    private let store = PlanStoreHolder.shared.store
    private let uiState = WidgetUIState()

    private let frameKey = "DayPlan.windowFrame"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupPanel()

        store.onWindowConfigChanged = { [weak self] in
            guard let self else { return }
            self.panel.applyConfig(mode: self.store.widgetMode, isLocked: self.store.isPositionLocked)
        }

        if !store.hasCompletedOnboarding {
            showOnboardingModal()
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

    private func showOnboardingModal() {
        let view = OnboardingView(
            onEnableAndPin: { [weak self] enableLaunchAtLogin in
                guard let self else { return }
                if enableLaunchAtLogin {
                    try? SMAppService.mainApp.register()
                }
                self.store.hasCompletedOnboarding = true
                self.store.widgetMode = .desktopPinned
                self.panel.applyConfig(mode: .desktopPinned, isLocked: self.store.isPositionLocked)
                self.panel.makeKeyAndOrderFront(nil)
                self.onboardingWindow?.close()
                self.onboardingWindow = nil
            }
        )

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to DayPlan"
        window.center()
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.onboardingWindow = window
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
