import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// Administra el Organizador de Barra de Menús tipo Bartender/Ice (#17),
/// la Personalización Visual superior (#18), el Espaciado (#19) y Perfiles Automáticos (#20).
@MainActor
@Observable
public final class MenuBarOrganizerManager {
    public static let shared = MenuBarOrganizerManager()

    private let prefs = MenuBarPreferences.shared
    private var toggleStatusItem: NSStatusItem?
    private var spacerStatusItem: NSStatusItem?
    private var visualOverlayWindows: [NSWindow] = []
    private var autoCollapseTask: Task<Void, Never>?
    private var profileMonitorTask: Task<Void, Never>?
    private var screenObserver: NSObjectProtocol?

    private init() {}

    public func startIfNeeded() {
        syncState()
        installObserversIfNeeded()
    }

    public func syncState() {
        syncOrganizerItems()
        syncVisualOverlayWindows()
    }

    public func toggleCollapsed() {
        prefs.isCollapsed.toggle()
        syncOrganizerItems()
        scheduleAutoCollapseIfNeeded()
    }

    public func applyIconSpacingPreset(_ preset: MenuBarIconSpacingPreset, restartSystemUIServer: Bool = true) {
        prefs.spacingPreset = preset
        let spacing = preset.spacingValue
        let padding = preset.paddingValue
        DispatchQueue.global(qos: .userInitiated).async {
            let runDefaults: ([String]) -> Void = { args in
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
                p.arguments = args
                try? p.run()
                p.waitUntilExit()
            }
            if let spacing, let padding {
                runDefaults(["-currentHost", "write", "-globalDomain", "NSStatusItemSpacing", "-int", "\(spacing)"])
                runDefaults(["-currentHost", "write", "-globalDomain", "NSStatusItemSelectionPadding", "-int", "\(padding)"])
                runDefaults(["write", "-globalDomain", "NSStatusItemSpacing", "-int", "\(spacing)"])
                runDefaults(["write", "-globalDomain", "NSStatusItemSelectionPadding", "-int", "\(padding)"])
            } else {
                runDefaults(["-currentHost", "delete", "-globalDomain", "NSStatusItemSpacing"])
                runDefaults(["-currentHost", "delete", "-globalDomain", "NSStatusItemSelectionPadding"])
                runDefaults(["delete", "-globalDomain", "NSStatusItemSpacing"])
                runDefaults(["delete", "-globalDomain", "NSStatusItemSelectionPadding"])
            }
            if restartSystemUIServer {
                for proc in ["ControlCenter", "SystemUIServer"] {
                    let kill = Process()
                    kill.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
                    kill.arguments = [proc]
                    try? kill.run()
                    kill.waitUntilExit()
                }
            }
        }
    }

    // MARK: - Organizador Bartender / Ice (#17)

    private static let toggleAutosaveName = "com.macfileexplorer.menubar.toggle.v2"
    private static let separatorAutosaveName = "com.macfileexplorer.menubar.separator.v2"

    public func resetDividerPositions() {
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(Self.toggleAutosaveName)")
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(Self.separatorAutosaveName)")
        if let s = spacerStatusItem {
            NSStatusBar.system.removeStatusItem(s)
            spacerStatusItem = nil
        }
        if let t = toggleStatusItem {
            NSStatusBar.system.removeStatusItem(t)
            toggleStatusItem = nil
        }
        prefs.isCollapsed = false
        syncOrganizerItems()
    }

    private func syncOrganizerItems() {
        guard prefs.isOrganizerEnabled else {
            autoCollapseTask?.cancel()
            if let s = spacerStatusItem {
                NSStatusBar.system.removeStatusItem(s)
                spacerStatusItem = nil
            }
            if let t = toggleStatusItem {
                NSStatusBar.system.removeStatusItem(t)
                toggleStatusItem = nil
            }
            return
        }

        // CRÍTICO en macOS NSStatusBar (inserta de derecha a izquierda):
        // 1º crear `toggleStatusItem` (« / ») para que quede a la DERECHA (siempre visible).
        if toggleStatusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: 22)
            item.autosaveName = Self.toggleAutosaveName
            if let btn = item.button {
                btn.target = self
                btn.action = #selector(handleDividerClick(_:))
                btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            toggleStatusItem = item
        }

        // 2º crear `spacerStatusItem` (separador `|`) DESPUÉS para que quede a la IZQUIERDA de « / ».
        if spacerStatusItem == nil {
            let spacer = NSStatusBar.system.statusItem(withLength: 16)
            spacer.autosaveName = Self.separatorAutosaveName
            if let btn = spacer.button {
                btn.image = makeSeparatorPipeImage()
                btn.imagePosition = .imageOnly
                btn.isEnabled = true
                btn.target = self
                btn.action = #selector(handleSeparatorClick(_:))
                btn.toolTip = LocalizationManager.shared.text(
                    es: "Separador de íconos: mantené ⌘ y arrastrá «|» o tus íconos a su izquierda para ocultarlos",
                    en: "Icon divider: hold ⌘ and drag \"|\" or icons to its left to hide them when collapsed"
                )
            }
            spacerStatusItem = spacer
        }

        // Protección: jamás expandir el separador a 10000 si quedó accidentalmente a la DERECHA del botón « / »
        // (eso empujaría al propio botón « / » fuera de pantalla).
        var isCollapsed = prefs.isCollapsed
        if isCollapsed,
           let toggleX = toggleStatusItem?.button?.window?.frame.minX,
           let spacerX = spacerStatusItem?.button?.window?.frame.minX,
           toggleX > 0, spacerX > 0,
           spacerX > toggleX {
            isCollapsed = false
            prefs.isCollapsed = false
        }

        if let spacer = spacerStatusItem {
            if isCollapsed {
                spacer.length = 10_000
                spacer.button?.image = nil
                spacer.button?.title = ""
                spacer.button?.isEnabled = false
            } else {
                spacer.length = 16
                spacer.button?.image = makeSeparatorPipeImage()
                spacer.button?.title = ""
                spacer.button?.isEnabled = true
            }
        }

        if let btn = toggleStatusItem?.button {
            // Cuando está colapsado muestra « (expandir hacia la izquierda); cuando está expandido muestra » (colapsar hacia la derecha)
            let symbol = isCollapsed ? "chevron.left.2" : "chevron.right.2"
            let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
            btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Menu Bar Organizer")?.withSymbolConfiguration(cfg)
            btn.image?.isTemplate = true
            btn.toolTip = LocalizationManager.shared.text(
                es: isCollapsed
                    ? "Clic: mostrar íconos ocultos • Clic derecho: opciones"
                    : "Clic: ocultar íconos a la izquierda de «|» • Clic derecho: opciones",
                en: isCollapsed
                    ? "Click: show hidden icons • Right-click: options"
                    : "Click: hide icons left of \"|\" • Right-click: options"
            )
        }
    }

    private func makeSeparatorPipeImage() -> NSImage {
        let size = NSSize(width: 10, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.withAlphaComponent(0.55).setFill()
            let bar = NSRect(x: (rect.width - 1.5) * 0.5, y: 3, width: 1.5, height: rect.height - 6)
            NSBezierPath(roundedRect: bar, xRadius: 0.75, yRadius: 0.75).fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    @objc private func handleSeparatorClick(_ sender: Any?) {
        // Clic directo sobre `|` colapsa/expande igual que el botón principal
        toggleCollapsed()
    }

    @objc private func handleDividerClick(_ sender: Any?) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            presentDividerContextMenu()
            return
        }
        toggleCollapsed()
    }

    private func presentDividerContextMenu() {
        guard let item = toggleStatusItem, let button = item.button else { return }
        let loc = LocalizationManager.shared
        let menu = NSMenu()

        let toggleTitle = prefs.isCollapsed
            ? loc.text(es: "Mostrar íconos ocultos", en: "Show Hidden Icons")
            : loc.text(es: "Ocultar íconos secundarios", en: "Hide Secondary Icons")
        let toggleEntry = NSMenuItem(title: toggleTitle, action: #selector(handleMenuToggleCollapsed(_:)), keyEquivalent: "")
        toggleEntry.target = self
        menu.addItem(toggleEntry)

        let privacyActive = PrivacyPresentationManager.shared.isPrivacyModeActive
        let privacyEntry = NSMenuItem(
            title: privacyActive
                ? loc.text(es: "Desactivar Modo Privacidad", en: "Disable Privacy Mode")
                : loc.text(es: "Activar Modo Privacidad (1 Clic)", en: "Enable Privacy Mode (1-Click)"),
            action: #selector(handleMenuTogglePrivacy(_:)),
            keyEquivalent: ""
        )
        privacyEntry.target = self
        privacyEntry.state = privacyActive ? .on : .off
        menu.addItem(privacyEntry)

        menu.addItem(.separator())

        let resetEntry = NSMenuItem(
            title: loc.text(es: "Restablecer posición del divisor «|»", en: "Reset Divider \"|\" Position"),
            action: #selector(handleMenuResetDivider(_:)),
            keyEquivalent: ""
        )
        resetEntry.target = self
        menu.addItem(resetEntry)

        let settingsEntry = NSMenuItem(
            title: loc.text(es: "Configurar Barra de Menús…", en: "Menu Bar Settings…"),
            action: #selector(handleMenuOpenSettings(_:)),
            keyEquivalent: ""
        )
        settingsEntry.target = self
        menu.addItem(settingsEntry)

        let disableEntry = NSMenuItem(
            title: loc.text(es: "Desactivar organizador de íconos", en: "Disable Icon Organizer"),
            action: #selector(handleMenuDisableOrganizer(_:)),
            keyEquivalent: ""
        )
        disableEntry.target = self
        menu.addItem(disableEntry)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func handleMenuToggleCollapsed(_ sender: Any?) { toggleCollapsed() }
    @objc private func handleMenuTogglePrivacy(_ sender: Any?) { PrivacyPresentationManager.shared.toggle() }
    @objc private func handleMenuResetDivider(_ sender: Any?) { resetDividerPositions() }
    @objc private func handleMenuOpenSettings(_ sender: Any?) { MenuBarSettingsWindowController.shared.show() }
    @objc private func handleMenuDisableOrganizer(_ sender: Any?) { prefs.isOrganizerEnabled = false }

    private func scheduleAutoCollapseIfNeeded() {
        autoCollapseTask?.cancel()
        guard prefs.isOrganizerEnabled, !prefs.isCollapsed, prefs.autoCollapseSeconds > 0 else { return }
        let delay = prefs.autoCollapseSeconds
        autoCollapseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, self.prefs.isOrganizerEnabled, !self.prefs.isCollapsed else { return }
            self.prefs.isCollapsed = true
            self.syncOrganizerItems()
        }
    }

    // MARK: - Personalización Visual de Barra Superior (#18)

    public func syncVisualOverlayWindows() {
        for win in visualOverlayWindows {
            win.orderOut(nil)
        }
        visualOverlayWindows.removeAll()

        guard prefs.visualStyle != .none else { return }

        for screen in NSScreen.screens {
            let barHeight = max(24.0, screen.frame.maxY - screen.visibleFrame.maxY)
            let frame = NSRect(
                x: screen.frame.minX,
                y: screen.frame.maxY - barHeight,
                width: screen.frame.width,
                height: barHeight
            )
            let win = NSWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            win.isOpaque = false
            win.backgroundColor = .clear
            win.ignoresMouseEvents = true
            win.hasShadow = false
            win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
            win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            win.contentView = NSHostingView(rootView: MenuBarVisualOverlayView(prefs: prefs, barHeight: barHeight))
            win.orderFrontRegardless()
            visualOverlayWindows.append(win)
        }
    }

    // MARK: - Perfiles Automáticos (#20)

    private func installObserversIfNeeded() {
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.evaluateAutomaticProfiles()
                    self?.syncVisualOverlayWindows()
                }
            }
        }
        if profileMonitorTask == nil {
            profileMonitorTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(12))
                    self?.evaluateAutomaticProfiles()
                }
            }
        }
    }

    public func evaluateAutomaticProfiles() {
        guard prefs.isOrganizerEnabled else { return }

        // Per-display limit based on the currently focused display
        if let activeScreen = NSScreen.main ?? NSScreen.screens.first,
           let screenNum = activeScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            let maxIcons = prefs.perDisplayMaxVisibleIcons(for: screenNum.uint32Value)
            if maxIcons > 0 && !prefs.isCollapsed {
                prefs.isCollapsed = true
                syncOrganizerItems()
            } else if maxIcons == 0 && prefs.isCollapsed && !prefs.autoCompactOnBuiltIn && !(prefs.autoHideOnScreenShare && isScreenSharingOrMeetingActive()) {
                prefs.isCollapsed = false
                syncOrganizerItems()
            }
        }

        if prefs.autoCompactOnBuiltIn {
            let onlyBuiltIn = NSScreen.screens.count == 1
            if onlyBuiltIn && !prefs.isCollapsed {
                prefs.isCollapsed = true
                syncOrganizerItems()
            }
        }

        if prefs.autoHideOnScreenShare && isScreenSharingOrMeetingActive() {
            if !prefs.isCollapsed {
                prefs.isCollapsed = true
                syncOrganizerItems()
            }
        }
    }

    private func isScreenSharingOrMeetingActive() -> Bool {
        let sharingIndicators = ["zoom.us", "meet.google.com", "Microsoft Teams", "OBS", "Loom"]
        for app in NSWorkspace.shared.runningApplications {
            if let name = app.localizedName,
               sharingIndicators.contains(where: { name.localizedCaseInsensitiveContains($0) }) {
                return true
            }
        }
        return false
    }
}

private struct MenuBarVisualOverlayView: View {
    @Bindable var prefs: MenuBarPreferences
    let barHeight: CGFloat

    private var tintColor: Color {
        if let ns = OfficeColorCodec.nsColor(fromHex: prefs.tintHex) {
            return Color(nsColor: ns)
        }
        return .accentColor
    }

    var body: some View {
        ZStack {
            switch prefs.visualStyle {
            case .none:
                Color.clear
            case .floatingCapsules:
                HStack {
                    RoundedRectangle(cornerRadius: prefs.cornerRadius, style: .continuous)
                        .fill(tintColor.opacity(prefs.tintOpacity))
                        .overlay(
                            RoundedRectangle(cornerRadius: prefs.cornerRadius, style: .continuous)
                                .strokeBorder(.white.opacity(0.28), lineWidth: 0.75)
                        )
                        .shadow(color: prefs.showShadow ? .black.opacity(0.20) : .clear, radius: 5, y: 2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                }
            case .subtleGradient:
                LinearGradient(
                    colors: [tintColor.opacity(prefs.tintOpacity * 1.3), tintColor.opacity(prefs.tintOpacity * 0.35)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            case .bottomBorder:
                VStack(spacing: 0) {
                    tintColor.opacity(prefs.tintOpacity * 0.45)
                    Rectangle()
                        .fill(tintColor.opacity(0.75))
                        .frame(height: 1.5)
                        .shadow(color: prefs.showShadow ? tintColor.opacity(0.45) : .clear, radius: 4, y: 2)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: barHeight, maxHeight: barHeight)
    }
}
