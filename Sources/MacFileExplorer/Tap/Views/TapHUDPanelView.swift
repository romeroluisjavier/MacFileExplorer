import AppKit
import Observation
import SwiftUI

/// Panel flotante no activable para la cápsula de confirmación visual de **Tap**.
/// Nunca roba el foco ni bloquea clics del usuario.
public final class TapHUDPanel: NSPanel {
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }
}

@MainActor
@Observable
public final class TapHUDModel {
    public var gestureLabel: String = ""
    public var actionLabel: String = ""
    public var symbolName: String = "hand.tap.fill"
    public var isError: Bool = false
    public var isVisible: Bool = false
}

/// Controlador singleton del HUD flotante de **Tap**.
/// Al ocultarse retira la ventana y libera temporizadores para mantener 0% CPU en reposo.
@MainActor
public final class TapHUDWindowController {
    public static let shared = TapHUDWindowController()

    private let model = TapHUDModel()
    private var panel: TapHUDPanel?
    private var hideWorkItem: DispatchWorkItem?

    private init() {}

    public var windowNumber: Int? {
        panel?.windowNumber
    }

    public func showFeedback(
        gestureLabel: String,
        actionLabel: String,
        symbolName: String,
        isError: Bool = false,
        duration: TimeInterval = 1.45
    ) {
        hideWorkItem?.cancel()

        model.gestureLabel = gestureLabel
        model.actionLabel = actionLabel
        model.symbolName = symbolName
        model.isError = isError
        model.isVisible = true

        let targetPanel = ensurePanel()
        repositionPanel(targetPanel)
        targetPanel.alphaValue = 1.0
        targetPanel.orderFrontRegardless()

        let item = DispatchWorkItem { [weak self] in
            self?.fadeOutAndHide()
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    public func hideImmediately() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        model.isVisible = false
        panel?.orderOut(nil)
    }

    private func fadeOutAndHide() {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.hideWorkItem == nil || !self.model.isVisible {
                    self.panel?.orderOut(nil)
                } else {
                    self.model.isVisible = false
                    self.panel?.orderOut(nil)
                }
            }
        })
    }

    private func ensurePanel() -> TapHUDPanel {
        if let existing = panel {
            return existing
        }
        let created = TapHUDPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 64))
        created.contentView = NSHostingView(rootView: TapHUDContentView(model: model))
        panel = created
        return created
    }

    private func repositionPanel(_ panel: TapHUDPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }

        let width: CGFloat = 330
        let height: CGFloat = 66
        let visible = screen.visibleFrame
        let x = visible.midX - (width / 2.0)
        let y = visible.minY + 76
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

private struct TapHUDContentView: View {
    @Bindable var model: TapHUDModel

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(model.isError ? Color.orange.opacity(0.24) : Color.accentColor.opacity(0.24))
                    .frame(width: 36, height: 36)
                Image(systemName: model.symbolName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(model.isError ? Color.orange : Color.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(model.gestureLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(1)
                Text(model.actionLabel)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.84))
                .overlay(
                    Capsule()
                        .strokeBorder(
                            model.isError ? Color.orange.opacity(0.55) : Color.white.opacity(0.16),
                            lineWidth: 1
                        )
                )
        )
        .padding(4)
    }
}
