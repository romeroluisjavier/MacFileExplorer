import AppKit
import CoreGraphics
import Foundation
import QuartzCore

// MARK: - Non-Activating Transparent Click-Through Panel

@MainActor
private final class DesktopAnimationOverlayPanel: NSPanel {

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        canHide = false
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Per-Screen Runtime Container

@MainActor
private final class DesktopAnimationScreenContext {
    let displayID: CGDirectDisplayID
    var screenFrame: CGRect
    let panel: DesktopAnimationOverlayPanel
    let overlayView: DesktopAnimationOverlayView
    let engine: DesktopAnimationPhysicsEngine
    var cachedWindows: [TrackedDesktopWindow] = []
    var hasFullScreenApp: Bool = false
    var allowDesktopToys: Bool = true
    var allowGlobalEffects: Bool = true

    init(
        displayID: CGDirectDisplayID,
        screen: NSScreen,
        level: NSWindow.Level,
        preferences: DesktopAnimationsPreferences
    ) {
        self.displayID = displayID
        self.screenFrame = screen.frame

        let localBounds = CGRect(origin: .zero, size: screen.frame.size)
        let panel = DesktopAnimationOverlayPanel(contentRect: screen.frame)
        panel.level = level

        let engine = DesktopAnimationPhysicsEngine(initialBounds: localBounds)
        engine.bottomOffset = DesktopAnimationScreenContext.computeBottomOffset(for: screen)

        let view = DesktopAnimationOverlayView(frame: localBounds)
        view.autoresizingMask = [.width, .height]
        view.engine = engine
        view.preferences = preferences

        panel.contentView = view
        panel.orderFrontRegardless()

        self.panel = panel
        self.overlayView = view
        self.engine = engine
    }

    func updateGeometry(for screen: NSScreen) {
        let newFrame = screen.frame
        if screenFrame != newFrame {
            screenFrame = newFrame
            panel.setFrame(newFrame, display: false)
            overlayView.frame = CGRect(origin: .zero, size: newFrame.size)
        }
        engine.bottomOffset = Self.computeBottomOffset(for: screen)
    }

    func tearDown() {
        overlayView.engine = nil
        panel.orderOut(nil)
        panel.close()
    }

    private static func computeBottomOffset(for screen: NSScreen) -> CGFloat {
        let visibleBottomInset = max(0, screen.visibleFrame.minY - screen.frame.minY)
        if visibleBottomInset >= 18.0 {
            return min(110.0, visibleBottomInset)
        }
        return 4.0
    }
}

// MARK: - Multi-Monitor Overlay Window Manager

@MainActor
public final class DesktopAnimationsManager {

    public static let shared = DesktopAnimationsManager()

    // MARK: - Internal State

    private let preferences: DesktopAnimationsPreferences = .shared
    private let windowTracker = DesktopWindowTracker()

    private var contextsByDisplayID: [CGDirectDisplayID: DesktopAnimationScreenContext] = [:]
    private var animationTimer: Timer?
    private var lastTickTimestamp: CFTimeInterval = 0
    private var frameIndex: Int = 0

    private var lastGlobalMouseLocation: CGPoint?
    private var smoothedMouseVelocity: CGVector = .zero
    private var cachedClockHour: Double = 12.0
    private var lastClockUpdateFrame: Int = -1000
    private var activeMotionPollFrames: Int = 0

    private var observersInstalled: Bool = false
    private var isSystemAsleep: Bool = false
    private var notificationObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []

    private init() {}

    // MARK: - Public Inspection

    public var ownedWindowNumbers: Set<Int> {
        var numbers = Set<Int>()
        for context in contextsByDisplayID.values {
            let num = context.panel.windowNumber
            if num > 0 {
                numbers.insert(num)
            }
        }
        return numbers
    }

    public var isRunning: Bool {
        animationTimer != nil && !contextsByDisplayID.isEmpty
    }

    // MARK: - Public Lifecycle API

    public func startIfEnabled() {
        installObserversIfNeeded()
        refreshConfiguration()
    }

    public func refreshConfiguration() {
        installObserversIfNeeded()

        guard preferences.isEnabled && preferences.hasAnyActiveModule else {
            stopAll()
            return
        }

        rebuildOrUpdateScreenContexts()
        updateWindowLevels()

        if preferences.isPaused || isSystemAsleep {
            stopTimerOnly()
        } else {
            startTimerIfNeeded()
        }
    }

    public func stopAll() {
        stopTimerOnly()

        for context in contextsByDisplayID.values {
            context.tearDown()
        }
        contextsByDisplayID.removeAll()
        lastGlobalMouseLocation = nil
        smoothedMouseVelocity = .zero
        frameIndex = 0
    }

    // MARK: - Interactive One-Shot Triggers

    public func triggerSnowGlobe() {
        guard preferences.isEnabled else { return }
        if contextsByDisplayID.isEmpty {
            refreshConfiguration()
        }
        for context in contextsByDisplayID.values {
            context.engine.triggerSnowGlobe()
            if preferences.isPaused {
                context.overlayView.setNeedsDisplay(context.overlayView.bounds)
            }
        }
    }

    public func triggerSnowplough() {
        guard preferences.isEnabled else { return }
        if contextsByDisplayID.isEmpty {
            refreshConfiguration()
        }
        for context in contextsByDisplayID.values {
            context.engine.triggerSnowplough()
            if preferences.isPaused {
                context.overlayView.setNeedsDisplay(context.overlayView.bounds)
            }
        }
    }

    public func triggerBrushOffAll() {
        guard preferences.isEnabled else { return }
        if contextsByDisplayID.isEmpty {
            refreshConfiguration()
        }
        for context in contextsByDisplayID.values {
            context.engine.triggerBrushOffAll()
            if preferences.isPaused {
                context.overlayView.setNeedsDisplay(context.overlayView.bounds)
            }
        }
    }

    public func triggerFormula1Burst() {
        if !preferences.isFormula1Enabled {
            preferences.isFormula1Enabled = true
        } else if !preferences.isEnabled {
            preferences.isEnabled = true
        }
        if contextsByDisplayID.isEmpty {
            refreshConfiguration()
        }
        for context in contextsByDisplayID.values {
            context.engine.triggerFormula1Burst()
            if preferences.isPaused {
                context.overlayView.setNeedsDisplay(context.overlayView.bounds)
            }
        }
    }

    // MARK: - Observers Setup

    private func installObserversIfNeeded() {
        guard !observersInstalled else { return }
        observersInstalled = true

        // Keep transparent overlay panels excluded from Taskbar & AltTab window lists
        TaskbarWindowTracker.shared.registerOwnedWindowNumbersProvider(key: "desktopAnimations") { [weak self] in
            self?.ownedWindowNumbers ?? []
        }

        let nc = NotificationCenter.default
        let prefsObserver = nc.addObserver(
            forName: .desktopAnimationsPreferencesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshConfiguration()
            }
        }

        let screenObserver = nc.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleScreenParametersChanged()
            }
        }
        notificationObservers = [prefsObserver, screenObserver]

        let wsnc = NSWorkspace.shared.notificationCenter
        let sleepObserver = wsnc.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemWillSleep()
            }
        }

        let wakeObserver = wsnc.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemDidWake()
            }
        }
        workspaceObservers = [sleepObserver, wakeObserver]
    }

    private func handleScreenParametersChanged() {
        guard preferences.isEnabled else { return }
        rebuildOrUpdateScreenContexts()
        updateWindowLevels()
    }

    private func handleSystemWillSleep() {
        isSystemAsleep = true
        stopTimerOnly()
    }

    private func handleSystemDidWake() {
        isSystemAsleep = false
        guard preferences.isEnabled else { return }
        rebuildOrUpdateScreenContexts()
        updateWindowLevels()
        if !preferences.isPaused {
            startTimerIfNeeded()
        }
    }

    // MARK: - Screen Context & Window Level Management

    private func targetScreens() -> [NSScreen] {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return [] }
        if preferences.showOnAllMonitors {
            return screens
        }
        var selected: [NSScreen] = []
        if let primary = screens.first {
            selected.append(primary)
        }
        // If user selected a specific secondary monitor for Desktop Toys, ensure it has an overlay panel too
        let toysDisplayID = preferences.desktopToysMonitorDisplayID
        if preferences.desktopToysEnabled && !preferences.enabledToys.isEmpty && toysDisplayID > 0 {
            if let toysScreen = screens.first(where: { displayID(for: $0) == toysDisplayID }),
               !selected.contains(where: { displayID(for: $0) == toysDisplayID }) {
                selected.append(toysScreen)
            }
        }
        return selected
    }

    private func shouldShowDesktopToys(
        on id: CGDirectDisplayID,
        availableDisplayIDs: Set<CGDirectDisplayID>,
        primaryDisplayID: CGDirectDisplayID
    ) -> Bool {
        let targetID = preferences.desktopToysMonitorDisplayID
        if targetID == 0 {
            return true
        }
        if availableDisplayIDs.contains(targetID) {
            return id == targetID
        }
        return id == primaryDisplayID
    }

    private func resolvedWindowLevel() -> NSWindow.Level {
        switch preferences.layerMode {
        case .overWindows:
            return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)))
        case .behindActiveWindow:
            return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return CGDirectDisplayID(number.uint32Value)
        }
        return CGMainDisplayID()
    }

    private func rebuildOrUpdateScreenContexts() {
        let screens = targetScreens()
        let level = resolvedWindowLevel()
        let allConnectedScreens = NSScreen.screens
        let primaryID = allConnectedScreens.first.map(displayID(for:)) ?? CGMainDisplayID()
        let availableIDs = Set(allConnectedScreens.map(displayID(for:)))

        var activeDisplayIDs = Set<CGDirectDisplayID>()
        activeDisplayIDs.reserveCapacity(screens.count)

        for screen in screens {
            let id = displayID(for: screen)
            activeDisplayIDs.insert(id)
            let allowToys = shouldShowDesktopToys(on: id, availableDisplayIDs: availableIDs, primaryDisplayID: primaryID)
            let allowGlobal = preferences.showOnAllMonitors || (id == primaryID)

            if let existing = contextsByDisplayID[id] {
                existing.updateGeometry(for: screen)
                existing.overlayView.preferences = preferences
                existing.allowDesktopToys = allowToys
                existing.allowGlobalEffects = allowGlobal
            } else {
                let context = DesktopAnimationScreenContext(
                    displayID: id,
                    screen: screen,
                    level: level,
                    preferences: preferences
                )
                context.allowDesktopToys = allowToys
                context.allowGlobalEffects = allowGlobal
                contextsByDisplayID[id] = context
            }
        }

        // Tear down contexts for disconnected screens or when `showOnAllMonitors` is disabled
        for staleID in Array(contextsByDisplayID.keys) where !activeDisplayIDs.contains(staleID) {
            if let removed = contextsByDisplayID.removeValue(forKey: staleID) {
                removed.tearDown()
            }
        }
    }

    private func updateWindowLevels() {
        let level = resolvedWindowLevel()
        for context in contextsByDisplayID.values {
            if context.panel.level != level {
                context.panel.level = level
            }
            if !context.hasFullScreenApp || !preferences.pauseInFullScreen {
                if !context.panel.isVisible {
                    context.panel.orderFrontRegardless()
                }
            }
        }
    }

    // MARK: - 60 FPS Timer Loop

    private func startTimerIfNeeded() {
        guard animationTimer == nil else { return }
        lastTickTimestamp = CACurrentMediaTime()
        refreshClockHour()

        // `.common` + `.eventTracking` keeps animations silky smooth while dragging windows or opening menus
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleAnimationTick()
            }
        }
        timer.tolerance = 0.002
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .eventTracking)
        animationTimer = timer
    }

    private func stopTimerOnly() {
        animationTimer?.invalidate()
        animationTimer = nil
        lastTickTimestamp = 0
    }

    private func refreshClockHour() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let hour = Double(comps.hour ?? 12)
        let minute = Double(comps.minute ?? 0)
        cachedClockHour = hour + minute / 60.0
        lastClockUpdateFrame = frameIndex
    }

    private func handleAnimationTick() {
        guard preferences.isEnabled, !preferences.isPaused, !isSystemAsleep else {
            stopTimerOnly()
            return
        }
        guard !contextsByDisplayID.isEmpty else { return }

        let now = CACurrentMediaTime()
        let rawDt: CGFloat
        if lastTickTimestamp > 0 {
            rawDt = CGFloat(now - lastTickTimestamp)
        } else {
            rawDt = 1.0 / 60.0
        }
        lastTickTimestamp = now
        let dt = min(max(rawDt, 1.0 / 120.0), 1.0 / 20.0)

        frameIndex &+= 1

        // Refresh time-of-day clock once per ~1 second
        if frameIndex - lastClockUpdateFrame >= 60 {
            refreshClockHour()
        }

        // Track global mouse position & smoothed velocity without requiring Accessibility permissions
        let globalMouse = NSEvent.mouseLocation
        if let previousMouse = lastGlobalMouseLocation {
            let instVx = (globalMouse.x - previousMouse.x) / dt
            let instVy = (globalMouse.y - previousMouse.y) / dt
            let smoothAlpha: CGFloat = 0.45
            smoothedMouseVelocity = CGVector(
                dx: smoothedMouseVelocity.dx * (1.0 - smoothAlpha) + instVx * smoothAlpha,
                dy: smoothedMouseVelocity.dy * (1.0 - smoothAlpha) + instVy * smoothAlpha
            )
        } else {
            smoothedMouseVelocity = .zero
        }
        lastGlobalMouseLocation = globalMouse

        // Adaptive window polling: 60 Hz while dragging/moving windows (or primary mouse button held) for crisp shake physics,
        // relaxing back to ~20 Hz (every 3 frames) when windows are stationary to minimize CPU.
        let isDraggingWithMouse = (NSEvent.pressedMouseButtons & 1) != 0
        let shouldPollWindows = isDraggingWithMouse || (activeMotionPollFrames > 0) || (frameIndex % 3 == 1) || (frameIndex == 1)
        let excludedWindows = shouldPollWindows ? ownedWindowNumbers : []
        let screensByID: [CGDirectDisplayID: NSScreen]
        if shouldPollWindows {
            var map: [CGDirectDisplayID: NSScreen] = [:]
            for screen in NSScreen.screens {
                map[displayID(for: screen)] = screen
            }
            screensByID = map
        } else {
            screensByID = [:]
        }

        var detectedWindowMotion = false

        for (id, context) in contextsByDisplayID {
            if shouldPollWindows, let screen = screensByID[id] {
                let result = windowTracker.pollWindows(for: screen, excludingWindowNumbers: excludedWindows)
                context.cachedWindows = result.windows
                context.hasFullScreenApp = result.hasFullScreenApp
                if !detectedWindowMotion {
                    for win in result.windows {
                        if abs(win.deltaX) > 0.4 || abs(win.deltaY) > 0.4 || win.shakeImpulse > 0.04 || win.joltImpulse > 0.04 {
                            detectedWindowMotion = true
                            break
                        }
                    }
                }
            }

            // Respect auto-pause in fullscreen apps per monitor
            if preferences.pauseInFullScreen && context.hasFullScreenApp {
                if context.panel.isVisible {
                    context.panel.orderOut(nil)
                }
                continue
            } else if !context.panel.isVisible {
                context.panel.orderFrontRegardless()
            }

            // Map global AppKit cursor location into this screen's local coordinates
            let frame = context.screenFrame
            let expanded = frame.insetBy(dx: -24, dy: -24)
            let localMouse: CGPoint? = expanded.contains(globalMouse)
                ? CGPoint(x: globalMouse.x - frame.minX, y: globalMouse.y - frame.minY)
                : nil

            let localBounds = CGRect(origin: .zero, size: frame.size)
            context.engine.step(
                dt: dt,
                bounds: localBounds,
                windows: context.cachedWindows,
                mouseLocation: localMouse,
                mouseVelocity: localMouse != nil ? smoothedMouseVelocity : .zero,
                prefs: preferences,
                clockHour: cachedClockHour,
                allowDesktopToys: context.allowDesktopToys,
                allowGlobalEffects: context.allowGlobalEffects
            )

            context.overlayView.setNeedsDisplay(context.overlayView.bounds)
        }

        if detectedWindowMotion {
            activeMotionPollFrames = 24
        } else if activeMotionPollFrames > 0 {
            activeMotionPollFrames -= 1
        }
    }
}
