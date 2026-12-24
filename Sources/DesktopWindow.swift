import AppKit
import SwiftUI

final class DesktopWidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        minSize = NSSize(width: 300, height: 280)
        maxSize = NSSize(width: 640, height: 960)
        animationBehavior = .utilityWindow
    }

    func applyConfig(mode: WidgetMode, isLocked: Bool) {
        isMovableByWindowBackground = !isLocked

        switch mode {
        case .desktopPinned:
            let desktopIconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
            level = NSWindow.Level(rawValue: desktopIconLevel + 1)
            collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            orderBack(nil)
        case .floating:
            level = .floating
            collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            orderFrontRegardless()
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 18
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
