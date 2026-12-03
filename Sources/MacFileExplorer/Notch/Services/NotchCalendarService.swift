import AppKit
import EventKit
import Foundation
import Observation
import WebKit

/// Servicio de sincronización de **Google Calendar** (desde las cuentas Gmail logueadas en `MacFileExplorer`
/// mediante `WKWebsiteDataStore(forIdentifier:)`) + soporte opcional de **Calendario de macOS (`EventKit`)**,
/// con alertas inteligentes antes de iniciar una Meet y apertura directa en Google Chrome.
@MainActor
@Observable
public final class NotchCalendarService: NSObject {

    public static let shared = NotchCalendarService()

    public private(set) var events: [NotchCalendarEvent] = []
    public private(set) var isSyncing: Bool = false
    public private(set) var lastSyncedAt: Date?
    public private(set) var lastSyncStatusMessage: String?
    public private(set) var lastSyncNeedsAuth: Bool = false
    public private(set) var eventKitAuthorized: Bool = false
    /// Clave `YYYY-MM-DD` del día actual observada por SwiftUI para actualizar el Notch automáticamente al cambiar de día.
    public private(set) var currentDayKey: String = NotchCalendarService.dayKey(for: Date())

    /// Reunión inminente (o de prueba) activa para mostrar aviso superior en el Notch y botón «Unirse a Meet».
    public private(set) var activeAlertEvent: NotchCalendarEvent?

    private let eventStore = EKEventStore()
    private var refreshLoopTask: Task<Void, Never>?
    private var alertTickTask: Task<Void, Never>?
    private var wakeRecoveryTask: Task<Void, Never>?
    private var transientRetryTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var dayChangeObserver: NSObjectProtocol?
    private var consecutiveTransientFailures: Int = 0
    private var activeGoogleScrapers: [UUID: HeadlessGoogleCalendarScraper] = [:]
    private var googleEventsByAccountID: [UUID: [NotchCalendarEvent]] = [:]
    private var macOSEvents: [NotchCalendarEvent] = []
    private var alertedEventIDs: Set<String> = []
    private var testAlertDismissTask: Task<Void, Never>?
    private var isMonitoring = false

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private override init() {
        super.init()
    }

    // MARK: - Ciclo de Vida

    public func startMonitoringIfNeeded() {
        let prefs = NotchPreferences.shared
        guard prefs.isEnabled && prefs.calendarEnabled else {
            stopMonitoring()
            return
        }
        guard !isMonitoring else {
            _ = handleCalendarDayChangeIfNeeded(triggerSyncIfChanged: false)
            refreshNow(force: false)
            return
        }
        isMonitoring = true
        currentDayKey = Self.dayKey(for: Date())
        installSystemLifecycleObservers()
        refreshNow(force: true)

        refreshLoopTask?.cancel()
        refreshLoopTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(180))
                guard !Task.isCancelled, let self else { break }
                _ = self.handleCalendarDayChangeIfNeeded(triggerSyncIfChanged: false)
                self.refreshNow(force: false)
            }
        }

        alertTickTask?.cancel()
        alertTickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let self {
                    _ = self.handleCalendarDayChangeIfNeeded(triggerSyncIfChanged: true)
                    self.evaluateImminentMeetingAlert()
                }
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    public func stopMonitoring() {
        isMonitoring = false
        refreshLoopTask?.cancel()
        refreshLoopTask = nil
        alertTickTask?.cancel()
        alertTickTask = nil
        wakeRecoveryTask?.cancel()
        wakeRecoveryTask = nil
        transientRetryTask?.cancel()
        transientRetryTask = nil
        testAlertDismissTask?.cancel()
        testAlertDismissTask = nil
        removeSystemLifecycleObservers()
        for scraper in activeGoogleScrapers.values {
            scraper.teardown()
        }
        activeGoogleScrapers.removeAll()
        isSyncing = false
        activeAlertEvent = nil
    }

    private func installSystemLifecycleObservers() {
        removeSystemLifecycleObservers()
        let workspaceNC = NSWorkspace.shared.notificationCenter
        wakeObserver = workspaceNC.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWake()
            }
        }

        let defaultNC = NotificationCenter.default
        dayChangeObserver = defaultNC.addObserver(
            forName: NSNotification.Name.NSCalendarDayChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                _ = self?.handleCalendarDayChangeIfNeeded(triggerSyncIfChanged: true)
            }
        }
    }

    private func removeSystemLifecycleObservers() {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let dayChangeObserver {
            NotificationCenter.default.removeObserver(dayChangeObserver)
            self.dayChangeObserver = nil
        }
    }

    /// Detecta transición de medianoche / nuevo día calendario, actualiza `currentDayKey` para refrescar el Notch
    /// y dispara una sincronización limpia para el nuevo día.
    @discardableResult
    public func handleCalendarDayChangeIfNeeded(
        now: Date = Date(),
        calendar: Calendar = .current,
        triggerSyncIfChanged: Bool = true
    ) -> Bool {
        let newKey = Self.dayKey(for: now, calendar: calendar)
        guard newKey != currentDayKey else { return false }
        currentDayKey = newKey
        alertedEventIDs.removeAll()
        consecutiveTransientFailures = 0
        if triggerSyncIfChanged && isMonitoring {
            refreshNow(force: true)
        }
        return true
    }

    /// Tras despertar de reposo/hibernación, espera brevemente a que macOS recupere Wi-Fi/DNS y sincroniza automáticamente.
    public func handleSystemWake(retryDelaySeconds: Double = 4.0) {
        guard isMonitoring, NotchPreferences.shared.isEnabled, NotchPreferences.shared.calendarEnabled else { return }
        _ = handleCalendarDayChangeIfNeeded(triggerSyncIfChanged: false)
        consecutiveTransientFailures = 0
        wakeRecoveryTask?.cancel()
        wakeRecoveryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0.1, retryDelaySeconds)))
            guard !Task.isCancelled, let self, self.isMonitoring else { return }
            self.refreshNow(force: true)
        }
    }

    // MARK: - Consultas de Eventos Filtrados (Diario / Semanal)

    /// Devuelve los eventos visibles según el rango elegido (`Diario` o `Semanal`) y el filtro de «todo el día».
    public var visibleEvents: [NotchCalendarEvent] {
        let prefs = NotchPreferences.shared
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: Date())
        let daysSpan = (prefs.calendarRangeMode == .daily) ? 1 : 7
        let endHorizon = cal.date(byAdding: .day, value: daysSpan, to: startOfToday) ?? startOfToday.addingTimeInterval(86400)

        return events
            .filter { ev in
                if prefs.calendarHideAllDayEvents && ev.isAllDay {
                    return false
                }
                return ev.endDate >= Date().addingTimeInterval(-300) && ev.startDate < endHorizon
            }
            .sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay {
                    return !lhs.isAllDay
                }
                return lhs.startDate < rhs.startDate
            }
    }

    /// Próximo evento no finalizado (ideal para la cuenta regresiva en el Notch colapsado).
    public var nextUpcomingEvent: NotchCalendarEvent? {
        let now = Date()
        return visibleEvents.first { !$0.isAllDay && $0.endDate > now }
    }

    // MARK: - Sincronización en Vivo

    public func refreshNow(force: Bool = false) {
        let prefs = NotchPreferences.shared
        guard prefs.calendarEnabled else { return }

        _ = handleCalendarDayChangeIfNeeded(triggerSyncIfChanged: false)

        if !force {
            // Si ya hay un scraper en vuelo para no interrumpirlo ni reiniciar el reloj al abrir el panel
            if !activeGoogleScrapers.isEmpty {
                return
            }
            // Si ya sincronizamos hoy hace menos de 25 s y sin errores pendientes, evitar recargar innecesariamente
            if let lastSyncedAt,
               Self.dayKey(for: lastSyncedAt) == currentDayKey,
               lastSyncStatusMessage == nil,
               !lastSyncNeedsAuth,
               !events.isEmpty,
               Date().timeIntervalSince(lastSyncedAt) < 25 {
                return
            }
        }

        if force {
            transientRetryTask?.cancel()
            transientRetryTask = nil
        }

        isSyncing = true
        let source = prefs.calendarSource

        if source == .googleCalendar || source == .both {
            syncGoogleCalendarsFromLoggedInAccounts(force: force)
        } else {
            googleEventsByAccountID.removeAll()
            lastSyncNeedsAuth = false
            lastSyncStatusMessage = nil
        }

        if source == .macOSCalendar || source == .both {
            syncMacOSEventKitCalendars()
        } else {
            macOSEvents.removeAll()
        }

        rebuildMergedEvents()
    }

    /// Abre Google Calendar dentro de una pestaña nativa de MacFileExplorer para iniciar o renovar la sesión de sincronización.
    public func openInAppCalendarLogin() {
        let manager = GoogleAccountsManager.shared
        NSApplication.shared.activate(ignoringOtherApps: true)
        let preferredID = UUID(uuidString: NotchPreferences.shared.calendarSelectedGoogleAccountID)
        let targetAccount = manager.accounts.first(where: { $0.id == preferredID })
            ?? manager.accounts.first(where: { $0.isAuthenticated })
            ?? manager.accounts.first
        if let account = targetAccount,
           let url = URL(string: "https://calendar.google.com/calendar/u/0/r") {
            _ = manager.openURLInAccountTab(url, for: account.id, service: .calendar)
        } else {
            manager.startAddGoogleAccount()
        }
    }

    /// Solicita permiso de Calendario de macOS (`EventKit`) si el usuario eligió macOS Calendar o Ambos.
    public func requestMacOSCalendarPermission() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let granted: Bool
                if #available(macOS 14.0, *) {
                    granted = try await self.eventStore.requestFullAccessToEvents()
                } else {
                    granted = try await self.eventStore.requestAccess(to: .event)
                }
                self.eventKitAuthorized = granted
                if granted {
                    self.syncMacOSEventKitCalendars()
                    self.rebuildMergedEvents()
                }
            } catch {
                self.eventKitAuthorized = false
            }
        }
    }

    private func syncMacOSEventKitCalendars() {
        let auth = EKEventStore.authorizationStatus(for: .event)
        let isAuthorized = (auth == .fullAccess)
        eventKitAuthorized = isAuthorized
        guard isAuthorized else {
            macOSEvents = []
            return
        }

        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: 8, to: start) ?? start.addingTimeInterval(8 * 86400)
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ekEvents = eventStore.events(matching: predicate)

        macOSEvents = ekEvents.map { ev in
            let cgColor = ev.calendar.cgColor
            let nsColor = cgColor.flatMap(NSColor.init(cgColor:)) ?? NSColor.systemBlue
            let meetURL = NotchCalendarEvent.extractMeetingURL(from: [ev.url?.absoluteString, ev.location, ev.notes])
            let isGoogleBacked = ev.calendar.source.title.localizedCaseInsensitiveContains("google")
                || ev.calendar.source.title.localizedCaseInsensitiveContains("gmail")

            return NotchCalendarEvent(
                id: "ek::\(ev.eventIdentifier ?? UUID().uuidString)::\(Int(ev.startDate.timeIntervalSince1970))",
                title: ev.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? ev.title : "(Sin título)",
                startDate: ev.startDate,
                endDate: ev.endDate,
                isAllDay: ev.isAllDay,
                isGoogleCalendar: isGoogleBacked,
                accountEmail: isGoogleBacked ? ev.calendar.source.title : nil,
                calendarName: ev.calendar.title,
                color: NotchRGBColor(nsColor: nsColor),
                eventURL: isGoogleBacked ? URL(string: "https://calendar.google.com/calendar/u/0/r") : ev.url,
                meetingURL: meetURL,
                location: ev.location
            )
        }
    }

    private func syncGoogleCalendarsFromLoggedInAccounts(force: Bool = false) {
        let prefs = NotchPreferences.shared
        let allAuthenticated = GoogleAccountsManager.shared.accounts.filter { $0.isAuthenticated }
        let selectedID = prefs.calendarSelectedGoogleAccountID

        let targets: [GoogleAccount]
        if !selectedID.isEmpty, let match = allAuthenticated.first(where: { $0.id.uuidString == selectedID }) {
            targets = [match]
        } else {
            targets = allAuthenticated
        }

        guard !targets.isEmpty else {
            for scraper in activeGoogleScrapers.values {
                scraper.teardown()
            }
            activeGoogleScrapers.removeAll()
            googleEventsByAccountID.removeAll()
            lastSyncNeedsAuth = true
            lastSyncStatusMessage = LocalizationManager.shared.text(
                es: "Iniciá sesión en tu cuenta de Google dentro de MacFileExplorer para sincronizar el calendario.",
                en: "Sign in to your Google account inside MacFileExplorer to sync Calendar."
            )
            isSyncing = false
            return
        }

        // Limpiar cuentas que ya no están seleccionadas
        let targetIDs = Set(targets.map(\.id))
        for key in Array(googleEventsByAccountID.keys) where !targetIDs.contains(key) {
            googleEventsByAccountID.removeValue(forKey: key)
        }
        for key in Array(activeGoogleScrapers.keys) where !targetIDs.contains(key) {
            activeGoogleScrapers.removeValue(forKey: key)?.teardown()
        }

        for account in targets {
            if !force && activeGoogleScrapers[account.id] != nil {
                continue
            }
            activeGoogleScrapers[account.id]?.teardown()
            let scraper = HeadlessGoogleCalendarScraper(account: account) { [weak self] accountID, parsedEvents, errorMsg, needsAuth in
                Task { @MainActor in
                    guard let self else { return }
                    self.activeGoogleScrapers.removeValue(forKey: accountID)
                    self.applyGoogleSyncOutcome(
                        accountID: accountID,
                        parsedEvents: parsedEvents,
                        errorMessage: errorMsg,
                        needsAuth: needsAuth
                    )
                }
            }
            activeGoogleScrapers[account.id] = scraper
            scraper.start()
        }
    }

    /// Aplica el resultado de sincronización preservando eventos vigentes ante fallos transitorios y programando reintento automático.
    public func applyGoogleSyncOutcome(
        accountID: UUID,
        parsedEvents: [NotchCalendarEvent]?,
        errorMessage: String?,
        needsAuth: Bool,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        if let parsedEvents {
            googleEventsByAccountID[accountID] = parsedEvents
            lastSyncStatusMessage = nil
            lastSyncNeedsAuth = false
            consecutiveTransientFailures = 0
            transientRetryTask?.cancel()
            transientRetryTask = nil
        } else {
            // Preservar eventos de hoy/futuros si ya existían; podar únicamente días pasados
            let startOfToday = calendar.startOfDay(for: now)
            if let existing = googleEventsByAccountID[accountID] {
                googleEventsByAccountID[accountID] = existing.filter { $0.endDate >= startOfToday }
            }
            lastSyncNeedsAuth = needsAuth
            if let errorMessage, !errorMessage.isEmpty {
                lastSyncStatusMessage = errorMessage
            } else {
                lastSyncStatusMessage = LocalizationManager.shared.text(
                    es: "No se pudo sincronizar Google Calendar todavía. Reintentando automáticamente…",
                    en: "Couldn't sync Google Calendar yet. Retrying automatically…"
                )
            }
            if !needsAuth {
                scheduleTransientRetryIfNeeded()
            }
        }
        rebuildMergedEvents()
    }

    private func scheduleTransientRetryIfNeeded() {
        guard isMonitoring, consecutiveTransientFailures < 2 else { return }
        consecutiveTransientFailures += 1
        let delaySeconds = (consecutiveTransientFailures == 1) ? 8.0 : 20.0
        transientRetryTask?.cancel()
        transientRetryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delaySeconds))
            guard !Task.isCancelled, let self, self.isMonitoring else { return }
            self.refreshNow(force: true)
        }
    }

    /// Acceso de pruebas para validar parsing de items DOM de Google Calendar en cualquier fecha/idioma.
    public static func parseGoogleCalendarItemsForTesting(
        _ items: [[String: Any]],
        account: GoogleAccount = GoogleAccount(id: UUID(), email: "test@example.com", displayName: "Test", isAuthenticated: true, colorIndex: 0),
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [NotchCalendarEvent] {
        HeadlessGoogleCalendarScraper.parseExtractedItems(items, account: account, now: now, calendar: calendar)
    }

    private func rebuildMergedEvents() {
        var combined: [NotchCalendarEvent] = []
        for list in googleEventsByAccountID.values {
            combined.append(contentsOf: list)
        }

        // Deduplicar eventos macOS que ya vinieron de Google Calendar (mismo título + hora de inicio ±2 min)
        for macEv in macOSEvents {
            let duplicate = combined.contains { gEv in
                gEv.title.caseInsensitiveCompare(macEv.title) == .orderedSame
                    && abs(gEv.startDate.timeIntervalSince(macEv.startDate)) < 120
            }
            if !duplicate {
                combined.append(macEv)
            }
        }

        events = combined.sorted { $0.startDate < $1.startDate }
        if activeGoogleScrapers.isEmpty {
            if lastSyncStatusMessage == nil && !lastSyncNeedsAuth {
                lastSyncedAt = Date()
            }
            isSyncing = false
        }
        evaluateImminentMeetingAlert()
    }

    // MARK: - Detección de Meet Inminente, Sonido y Animación en el Notch

    public func evaluateImminentMeetingAlert() {
        let prefs = NotchPreferences.shared
        guard prefs.isEnabled && prefs.calendarEnabled else {
            activeAlertEvent = nil
            return
        }

        // Si hay una alerta de prueba activa, no pisarla
        if let active = activeAlertEvent, active.id.hasPrefix("demo-meet::") {
            return
        }

        let now = Date()
        let leadSeconds = TimeInterval(prefs.calendarAlertLeadMinutes * 60)

        let candidate = visibleEvents.first { ev in
            guard !ev.isAllDay else { return false }
            let untilStart = ev.startDate.timeIntervalSince(now)
            let untilEnd = ev.endDate.timeIntervalSince(now)
            // Activo desde `leadMinutes` antes hasta 2 minutos después de iniciada (o mientras tenga Meet y esté por arrancar)
            return untilStart <= leadSeconds && untilStart >= -120 && untilEnd > 0
        }

        activeAlertEvent = candidate

        if let candidate, !alertedEventIDs.contains(candidate.id) {
            alertedEventIDs.insert(candidate.id)
            fireMeetingNotification(for: candidate)
        }
    }

    /// Dispara una alerta real de prueba (15 s) con sonido y botón «Unirse a Meet» para previsualizar en el Notch.
    public func triggerTestMeetingAlert() {
        let loc = LocalizationManager.shared
        let now = Date()
        let demoEvent = NotchCalendarEvent(
            id: "demo-meet::\(UUID().uuidString)",
            title: loc.text(es: "Daily Sync · Equipo Producto", en: "Daily Sync · Product Team"),
            startDate: now.addingTimeInterval(180),
            endDate: now.addingTimeInterval(2100),
            isAllDay: false,
            isGoogleCalendar: true,
            accountEmail: GoogleAccountsManager.shared.accounts.first?.email,
            calendarName: "Google Calendar",
            color: NotchRGBColor(r: 0.20, g: 0.66, b: 0.33),
            eventURL: URL(string: "https://calendar.google.com/calendar/u/0/r"),
            meetingURL: URL(string: "https://meet.google.com/new"),
            location: "Google Meet"
        )
        activeAlertEvent = demoEvent
        fireMeetingNotification(for: demoEvent)

        testAlertDismissTask?.cancel()
        testAlertDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled else { return }
            if self?.activeAlertEvent?.id == demoEvent.id {
                self?.activeAlertEvent = nil
            }
        }
    }

    public func dismissActiveAlert() {
        testAlertDismissTask?.cancel()
        activeAlertEvent = nil
    }

    private func fireMeetingNotification(for event: NotchCalendarEvent) {
        let prefs = NotchPreferences.shared
        if prefs.calendarAlertSoundEnabled {
            playAlertSound(prefs.calendarAlertSound)
        }
        NotchManager.shared.triggerCalendarMeetingAlert(for: event)
    }

    public func playAlertSound(_ sound: NotchCalendarAlertSound) {
        if let nsSound = NSSound(named: NSSound.Name(sound.rawValue)) {
            nsSound.play()
        } else {
            NSSound.beep()
        }
    }

    // MARK: - Apertura en Google Chrome / MacFileExplorer / Calendar.app

    /// Abre Google Calendar (en Chrome si es de Google, según preferencia del usuario) o Calendar.app si es nativo.
    public func openCalendar(for event: NotchCalendarEvent? = nil) {
        let prefs = NotchPreferences.shared
        let isGoogle = event?.isGoogleCalendar ?? (prefs.calendarSource != .macOSCalendar)

        if !isGoogle {
            if let url = URL(string: "ical://") {
                NSWorkspace.shared.open(url)
            }
            return
        }

        let baseURL = event?.eventURL ?? {
            let viewPath = (prefs.calendarRangeMode == .weekly) ? "week" : "day"
            return URL(string: "https://calendar.google.com/calendar/u/0/r/\(viewPath)")!
        }()
        let email = event?.accountEmail ?? resolvePreferredGoogleEmail()
        let finalURL = GoogleDriveUploadService.urlWithAuthUser(baseURL, email: email)

        openGoogleURL(finalURL, accountEmail: email)
    }

    /// Abre el enlace directo de Google Meet / Zoom en Google Chrome (1 clic desde «Unirse a Meet», nunca abre Calendar).
    public func joinMeeting(for event: NotchCalendarEvent) {
        let email = event.accountEmail ?? resolvePreferredGoogleEmail()

        // 1. Si el evento ya tiene el link directo de Meet/Zoom/Teams, abrirlo al instante
        if let meetURL = event.meetingURL {
            let finalURL = meetURL.host?.lowercased().contains("google.com") == true
                ? GoogleDriveUploadService.urlWithAuthUser(meetURL, email: email)
                : meetURL
            openGoogleURL(finalURL, accountEmail: email)
            return
        }

        // 2. Buscar en EventKit / eventos cargados si alguno con el mismo título/horario ya trajo la URL de Meet
        if let matchingMeet = findMatchingMeetingURL(for: event) {
            let finalURL = matchingMeet.host?.lowercased().contains("google.com") == true
                ? GoogleDriveUploadService.urlWithAuthUser(matchingMeet, email: email)
                : matchingMeet
            openGoogleURL(finalURL, accountEmail: email)
            return
        }

        // 3. Fallback directo a Google Meet (NUNCA abre Google Calendar desde el botón "Join Meet")
        let fallbackMeetURL = URL(string: "https://meet.google.com/landing")!
        let finalURL = GoogleDriveUploadService.urlWithAuthUser(fallbackMeetURL, email: email)
        openGoogleURL(finalURL, accountEmail: email)
    }

    private func findMatchingMeetingURL(for event: NotchCalendarEvent) -> URL? {
        if let matched = events.first(where: { candidate in
            candidate.meetingURL != nil
                && candidate.title.caseInsensitiveCompare(event.title) == .orderedSame
                && abs(candidate.startDate.timeIntervalSince(event.startDate)) < 300
        })?.meetingURL {
            return matched
        }

        let auth = EKEventStore.authorizationStatus(for: .event)
        if auth == .fullAccess {
            let pred = eventStore.predicateForEvents(
                withStart: event.startDate.addingTimeInterval(-300),
                end: event.endDate.addingTimeInterval(300),
                calendars: nil
            )
            for ekEvent in eventStore.events(matching: pred) {
                if ekEvent.title?.caseInsensitiveCompare(event.title) == .orderedSame,
                   let meet = NotchCalendarEvent.extractMeetingURL(from: [ekEvent.url?.absoluteString, ekEvent.location, ekEvent.notes]) {
                    return meet
                }
            }
        }
        return nil
    }

    private func openGoogleURL(_ url: URL, accountEmail: String?) {
        let prefs = NotchPreferences.shared
        switch prefs.calendarOpenTarget {
        case .googleChrome:
            if let chromeURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
                let cfg = NSWorkspace.OpenConfiguration()
                cfg.activates = true
                NSWorkspace.shared.open([url], withApplicationAt: chromeURL, configuration: cfg) { _, error in
                    if error != nil {
                        Task { @MainActor in
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            } else {
                NSWorkspace.shared.open(url)
            }
        case .macFileExplorerTab:
            let manager = GoogleAccountsManager.shared
            let account = manager.accounts.first {
                if let accountEmail, !accountEmail.isEmpty {
                    return $0.email.caseInsensitiveCompare(accountEmail) == .orderedSame
                }
                return $0.isAuthenticated
            } ?? manager.accounts.first
            if let account {
                NSApplication.shared.activate(ignoringOtherApps: true)
                _ = manager.openURLInAccountTab(url, for: account.id, service: .calendar)
            } else {
                NSWorkspace.shared.open(url)
            }
        case .defaultBrowser:
            NSWorkspace.shared.open(url)
        }
    }

    private func resolvePreferredGoogleEmail() -> String? {
        let selectedID = NotchPreferences.shared.calendarSelectedGoogleAccountID
        let accounts = GoogleAccountsManager.shared.accounts
        if !selectedID.isEmpty, let matched = accounts.first(where: { $0.id.uuidString == selectedID }) {
            return matched.email
        }
        return accounts.first(where: { $0.isAuthenticated })?.email ?? accounts.first?.email
    }
}

// MARK: - Extractor Headless de Google Calendar (Usa la Sesión Gmail Ya Logueada en MacFileExplorer)

@MainActor
private final class HeadlessGoogleCalendarScraper: NSObject, WKNavigationDelegate {
    private let account: GoogleAccount
    private let onComplete: (UUID, [NotchCalendarEvent]?, String?, Bool) -> Void
    private var webView: WKWebView?
    private var timeoutTask: Task<Void, Never>?
    private var extractionTask: Task<Void, Never>?
    private var finished = false

    init(account: GoogleAccount, onComplete: @escaping (UUID, [NotchCalendarEvent]?, String?, Bool) -> Void) {
        self.account = account
        self.onComplete = onComplete
        super.init()
    }

    func start() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.id)
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 768), configuration: config)
        wv.navigationDelegate = self
        wv.customUserAgent = GoogleAccountsManager.chromeMacUserAgent
        self.webView = wv

        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        if let url = URL(string: "https://calendar.google.com/calendar/u/0/r/agenda/\(y)/\(m)/\(d)") {
            wv.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 24))
        } else {
            finish(events: nil, error: nil, needsAuth: false)
            return
        }

        timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(28))
            guard let self, !self.finished else { return }
            self.finish(
                events: nil,
                error: LocalizationManager.shared.text(
                    es: "Google Calendar tardó demasiado en responder. Reintentando automáticamente…",
                    en: "Google Calendar took too long to respond. Retrying automatically…"
                ),
                needsAuth: false
            )
        }
    }

    func teardown() {
        finished = true
        timeoutTask?.cancel()
        timeoutTask = nil
        extractionTask?.cancel()
        extractionTask = nil
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView = nil
    }

    private func authRequiredMessage() -> String {
        LocalizationManager.shared.text(
            es: "Iniciá sesión en tu cuenta de Google (\(account.displayLabel)) dentro de MacFileExplorer para sincronizar el calendario.",
            en: "Sign in to your Google account (\(account.displayLabel)) inside MacFileExplorer to sync Calendar."
        )
    }

    private func isAuthRedirectURL(_ url: URL?) -> Bool {
        guard let url else { return false }
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()
        if host.contains("accounts.google.com") {
            return true
        }
        if host.contains("workspace.google.com") && path.contains("calendar") {
            return true
        }
        return false
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    private func handleNavigationError(_ error: Error) {
        guard !finished else { return }
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        finish(
            events: nil,
            error: LocalizationManager.shared.text(
                es: "Sin conexión temporal al sincronizar Google Calendar (\(error.localizedDescription)).",
                en: "Temporary network error syncing Google Calendar (\(error.localizedDescription))."
            ),
            needsAuth: false
        )
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !finished else { return }
        if isAuthRedirectURL(webView.url) {
            finish(events: nil, error: authRequiredMessage(), needsAuth: true)
            return
        }

        extractionTask?.cancel()
        extractionTask = Task { @MainActor [weak self] in
            // Esperar breve hidratación inicial; el propio script hace polling activo hasta que aparezcan eventos o el DOM quede estable
            try? await Task.sleep(for: .seconds(0.9))
            guard let self, !self.finished, !Task.isCancelled, let wv = self.webView else { return }
            if self.isAuthRedirectURL(wv.url) {
                self.finish(events: nil, error: self.authRequiredMessage(), needsAuth: true)
                return
            }
            self.extractEventsFromDOM(in: wv)
        }
    }

    private func extractEventsFromDOM(in webView: WKWebView) {
        let js = """
        (async function() {
            const delay = ms => new Promise(r => setTimeout(r, ms));
            const meetRegex = /(?:https?:\\/\\/)?(?:meet\\.google\\.com\\/[a-zA-Z0-9\\-?=&_]+|[a-z0-9.-]*zoom\\.us\\/j\\/[0-9a-zA-Z?=&_\\-]+|teams\\.microsoft\\.com\\/l\\/meetup-join\\/[^\\s"'<>]+)/i;
            const unwrapMeetUrl = (raw) => {
                if (!raw) return null;
                let url = raw;
                if (url.includes('google.com/url?')) {
                    try {
                        const parsed = new URL(url);
                        const q = parsed.searchParams.get('q') || parsed.searchParams.get('url');
                        if (q) url = q;
                    } catch (_) {}
                }
                const m = url.match(meetRegex);
                if (!m) return null;
                return m[0].toLowerCase().startsWith('http') ? m[0] : ('https://' + m[0]);
            };

            const findMeetInRoot = (root) => {
                if (!root) return null;
                const links = root.querySelectorAll ? root.querySelectorAll('a[href], [data-href], [data-url]') : [];
                for (const node of links) {
                    const candidate = node.href || node.getAttribute('href') || node.getAttribute('data-href') || node.getAttribute('data-url') || '';
                    const resolved = unwrapMeetUrl(candidate);
                    if (resolved) return resolved;
                }
                const txt = ((root.innerText || '') + ' ' + (root.getAttribute ? (root.getAttribute('aria-label') || '') : '') + ' ' + (root.innerHTML || ''));
                return unwrapMeetUrl(txt);
            };

            // Polling activo hasta que Google Calendar termine de hidratar eventos (hasta ~7s)
            const findCandidates = () => {
                let c = Array.from(document.querySelectorAll('[data-eventid]'));
                if (c.length === 0) {
                    c = Array.from(document.querySelectorAll('[data-eventchip], [role="button"][data-draggable-id], [role="listitem"]'));
                }
                return c;
            };

            let stableEmptyTicks = 0;
            for (let poll = 0; poll < 20; poll++) {
                const host = (location.host || '').toLowerCase();
                if (host.includes('accounts.google.com') || (host.includes('workspace.google.com') && (location.pathname || '').toLowerCase().includes('calendar'))) {
                    return JSON.stringify({ authRequired: true, items: [] });
                }
                const loginLink = document.querySelector('a[href*="accounts.google.com/ServiceLogin"], a[href*="accounts.google.com/v3/signin"]');
                const hasCalendarShell = Boolean(document.querySelector('[data-datekey], [data-date], [data-viewkey]'));
                if (loginLink && !hasCalendarShell && findCandidates().length === 0) {
                    return JSON.stringify({ authRequired: true, items: [] });
                }

                const cands = findCandidates();
                if (cands.length > 0) break;

                const hasSpinner = Boolean(document.querySelector('[role="progressbar"]'));
                const hasMain = Boolean(document.querySelector('[role="main"]'));
                if (hasMain && !hasSpinner) {
                    stableEmptyTicks++;
                    if (stableEmptyTicks >= 6) break;
                } else {
                    stableEmptyTicks = 0;
                }
                await delay(350);
            }

            const results = [];
            const seenEventIds = new Set();
            const seenTextKeys = new Set();
            const elementsForPopupEnrichment = [];

            let candidates = findCandidates();

            candidates.forEach((el) => {
                if (el.querySelector && el.querySelector('[data-eventid]')) return;

                const eventId = (el.getAttribute('data-eventid') || '').trim();
                const aria = (el.getAttribute('aria-label') || '').trim();
                const rawText = (el.innerText || aria || '').trim();
                if (!rawText || rawText.length < 2 || rawText.length > 420) return;

                const lines = rawText.split(/\\n+/).map(s => s.trim()).filter(Boolean);
                if (lines.length === 0) return;

                let colorRGB = null;
                const colorNodes = [el, el.querySelector('[style*="background"], [style*="border-color"]')].filter(Boolean);
                for (const node of colorNodes) {
                    const style = window.getComputedStyle(node);
                    const bg = style.backgroundColor || style.borderLeftColor || style.borderColor || '';
                    const mColor = bg.match(/rgba?\\((\\d+),\\s*(\\d+),\\s*(\\d+)/);
                    if (mColor) {
                        const r = parseInt(mColor[1], 10), g = parseInt(mColor[2], 10), b = parseInt(mColor[3], 10);
                        if (!(r === 0 && g === 0 && b === 0) && !(r > 245 && g > 245 && b > 245)) {
                            colorRGB = [r / 255, g / 255, b / 255];
                            break;
                        }
                    }
                }

                const meetUrl = findMeetInRoot(el);

                let dateKey = el.closest ? (el.closest('[data-datekey]')?.getAttribute('data-datekey')?.trim() || null) : null;
                let dataDate = el.closest ? (el.closest('[data-date]')?.getAttribute('data-date')?.trim() || null) : null;
                let dayHeaderText = null;
                let parent = el;
                for (let depth = 0; depth < 24 && parent; depth++) {
                    if (!dateKey && parent.getAttribute) {
                        const dk = parent.getAttribute('data-datekey');
                        if (dk) dateKey = dk.trim();
                    }
                    if (!dataDate && parent.getAttribute) {
                        const dd = parent.getAttribute('data-date');
                        if (dd) dataDate = dd.trim();
                    }
                    if (!dayHeaderText && parent.querySelector) {
                        const heading = parent.querySelector('h2, [role="heading"]');
                        if (heading && heading.innerText && heading.innerText.trim().length <= 64) {
                            dayHeaderText = heading.innerText.trim();
                        }
                    }
                    if (!dayHeaderText && parent.previousElementSibling) {
                        const prev = parent.previousElementSibling;
                        const prevHeading = (prev.matches && prev.matches('h2, [role="heading"]'))
                            ? prev
                            : (prev.querySelector ? prev.querySelector('h2, [role="heading"]') : null);
                        if (prevHeading && prevHeading.innerText && prevHeading.innerText.trim().length <= 64) {
                            dayHeaderText = prevHeading.innerText.trim();
                        }
                    }
                    if ((dateKey || dataDate) && dayHeaderText) break;
                    parent = parent.parentElement;
                }

                const dedupEventKey = eventId ? (eventId + '|' + (dateKey || dataDate || '')) : null;
                if (dedupEventKey) {
                    if (seenEventIds.has(dedupEventKey)) return;
                    seenEventIds.add(dedupEventKey);
                }

                const textKey = lines.join('|').toLowerCase() + '|' + (dateKey || dataDate || '');
                if (seenTextKeys.has(textKey)) return;
                seenTextKeys.add(textKey);

                const record = {
                    eventId: eventId,
                    text: rawText,
                    aria: aria,
                    lines: lines,
                    color: colorRGB,
                    meetUrl: meetUrl,
                    dateKey: dateKey,
                    dataDate: dataDate,
                    dayHeaderText: dayHeaderText
                };
                results.push(record);
                if (!meetUrl) {
                    elementsForPopupEnrichment.push({ el, record });
                }
            });

            // Priorizar eventos de HOY y próximos días (acotado a máx. 6 para nunca exceder el timeout)
            const nowD = new Date();
            const todayDateKey = ((nowD.getFullYear() - 1970) << 9) | ((nowD.getMonth() + 1) << 5) | nowD.getDate();
            const todayYYYYMMDD = nowD.getFullYear() * 10000 + (nowD.getMonth() + 1) * 100 + nowD.getDate();
            const maxFutureDateKey = (() => {
                const f = new Date(nowD.getTime() + 48 * 3600 * 1000);
                return ((f.getFullYear() - 1970) << 9) | ((f.getMonth() + 1) << 5) | f.getDate();
            })();
            const maxFutureYYYYMMDD = (() => {
                const f = new Date(nowD.getTime() + 48 * 3600 * 1000);
                return f.getFullYear() * 10000 + (f.getMonth() + 1) * 100 + f.getDate();
            })();
            const isNearToday = (rec) => {
                if (rec.dateKey && /^\\d+$/.test(rec.dateKey)) {
                    const v = parseInt(rec.dateKey, 10);
                    return v >= todayDateKey && v <= maxFutureDateKey;
                }
                if (rec.dataDate && /^\\d{8}$/.test(rec.dataDate)) {
                    const v = parseInt(rec.dataDate, 10);
                    return v >= todayYYYYMMDD && v <= maxFutureYYYYMMDD;
                }
                return true;
            };
            const prioritized = elementsForPopupEnrichment
                .filter(e => isNearToday(e.record))
                .slice(0, 6);

            // Enriquecer en vivo eventos próximos abriendo su tarjeta emergente en segundo plano (presupuesto acotado <= 2.5s)
            for (const entry of prioritized) {
                try {
                    if (entry.el.tagName && entry.el.tagName.toLowerCase() === 'a') continue;
                    entry.el.click();
                    let found = null;
                    for (let attempt = 0; attempt < 4; attempt++) {
                        await delay(65);
                        const dialog = document.querySelector('[role="dialog"], [data-details-dialog], .pdqVLc, .RDlrG');
                        if (dialog) {
                            found = findMeetInRoot(dialog);
                        }
                        if (!found) {
                            const directLinks = document.querySelectorAll('a[href*="meet.google.com/"], a[href*="zoom.us/j/"], a[href*="teams.microsoft.com/l/meetup-join/"]');
                            for (const a of directLinks) {
                                const resolved = unwrapMeetUrl(a.href || a.getAttribute('href') || '');
                                if (resolved && !resolved.toLowerCase().includes('/home') && !resolved.toLowerCase().includes('/landing')) {
                                    found = resolved;
                                    break;
                                }
                            }
                        }
                        if (found) break;
                    }
                    if (found) entry.record.meetUrl = found;
                    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', keyCode: 27, bubbles: true }));
                    const closeBtn = document.querySelector('[role="dialog"] button[aria-label*="Close"], [role="dialog"] button[aria-label*="Cerrar"]');
                    if (closeBtn) closeBtn.click();
                    await delay(35);
                } catch (_) {}
            }

            return JSON.stringify({ authRequired: false, items: results.slice(0, 80) });
        })();
        """

        webView.callAsyncJavaScript(js.replacingOccurrences(of: "(async function() {", with: "").replacingOccurrences(of: "})();", with: ""), arguments: [:], in: nil, in: .page) { [weak self] result in
            Task { @MainActor in
                guard let self, !self.finished else { return }
                let value: Any? = switch result {
                case .success(let val): val
                case .failure: nil
                }
                guard let jsonStr = value as? String,
                      let data = jsonStr.data(using: .utf8),
                      let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    self.finish(events: nil, error: nil, needsAuth: false)
                    return
                }
                if (payload["authRequired"] as? Bool) == true {
                    self.finish(events: nil, error: self.authRequiredMessage(), needsAuth: true)
                    return
                }
                let rawItems = payload["items"] as? [[String: Any]] ?? []
                let parsed = Self.parseExtractedItems(rawItems, account: self.account)
                self.finish(events: parsed, error: nil, needsAuth: false)
            }
        }
    }

    private struct ParsedClockToken {
        var hour: Int
        let minute: Int
        let explicitMeridiem: String? // "am" | "pm" | nil
    }

    /// Decodifica el atributo `data-datekey` (entero bit-packed de Google Calendar: `((year - 1970) << 9) | (month << 5) | day`)
    /// o `data-date` (`YYYYMMDD`), garantizando cero confusión entre mes y día.
    private static func decodeGoogleDateKey(_ raw: String?, calendar cal: Calendar) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Formato YYYYMMDD (8 dígitos)
        if trimmed.count == 8, trimmed.allSatisfy(\.isNumber),
           let y = Int(trimmed.prefix(4)),
           let mo = Int(trimmed.dropFirst(4).prefix(2)),
           let d = Int(trimmed.dropFirst(6).prefix(2)),
           (2000...2100).contains(y), (1...12).contains(mo), (1...31).contains(d),
           let parsed = cal.date(from: DateComponents(year: y, month: mo, day: d)) {
            return cal.startOfDay(for: parsed)
        }

        // Formato bit-packed de Google Calendar (ej. 29051 -> 2026-11-27)
        if let packed = Int(trimmed), packed > 0, trimmed.count <= 6 {
            let day = packed & 0x1F
            let month = (packed >> 5) & 0x0F
            let year = (packed >> 9) + 1970
            if (2000...2100).contains(year), (1...12).contains(month), (1...31).contains(day),
               let parsed = cal.date(from: DateComponents(year: year, month: month, day: day)) {
                return cal.startOfDay(for: parsed)
            }
        }

        return nil
    }

    /// Extrae una fecha inequívoca con nombre de mes (ES/EN, nunca `MM/DD` numérico ambiguo) desde `aria-label` o encabezado de día.
    private static func parseExplicitMonthNameDate(from text: String, referenceDate now: Date, calendar cal: Calendar) -> Date? {
        let lower = text.lowercased()
        let monthMap: [(String, Int)] = [
            ("january", 1), ("enero", 1), ("jan", 1), ("ene", 1),
            ("february", 2), ("febrero", 2), ("feb", 2),
            ("march", 3), ("marzo", 3), ("mar", 3),
            ("april", 4), ("abril", 4), ("apr", 4), ("abr", 4),
            ("may", 5), ("mayo", 5),
            ("june", 6), ("junio", 6), ("jun", 6),
            ("july", 7), ("julio", 7), ("jul", 7),
            ("august", 8), ("agosto", 8), ("aug", 8), ("ago", 8),
            ("september", 9), ("septiembre", 9), ("setiembre", 9), ("sep", 9), ("sept", 9),
            ("october", 10), ("octubre", 10), ("oct", 10),
            ("november", 11), ("noviembre", 11), ("nov", 11),
            ("december", 12), ("diciembre", 12), ("dec", 12), ("dic", 12)
        ]

        let defaultYear = cal.component(.year, from: now)

        // Patrón ES / D-M: "27 de noviembre de 2026", "27 nov", "4 dic 2026"
        if let regexDM = try? NSRegularExpression(
            pattern: #"\b(\d{1,2})\s*(?:de\s+)?([a-záéíóú]{3,11})\.?(?:\s*(?:de\s+|,\s*)?(\d{4}))?\b"#,
            options: [.caseInsensitive]
        ) {
            let range = NSRange(lower.startIndex..<lower.endIndex, in: lower)
            for match in regexDM.matches(in: lower, range: range) {
                guard let dRange = Range(match.range(at: 1), in: lower),
                      let mRange = Range(match.range(at: 2), in: lower),
                      let day = Int(lower[dRange]), (1...31).contains(day) else { continue }
                let mToken = String(lower[mRange])
                guard let month = monthMap.first(where: { $0.0 == mToken })?.1 else { continue }
                let year: Int = {
                    if let yRange = Range(match.range(at: 3), in: lower), let y = Int(lower[yRange]) {
                        return y
                    }
                    return defaultYear
                }()
                if let parsed = cal.date(from: DateComponents(year: year, month: month, day: day)) {
                    return cal.startOfDay(for: parsed)
                }
            }
        }

        // Patrón EN / M-D (incluyendo posible día de semana en medio, ej. "DIC, MAR 2" o "December 4, 2026")
        if let regexMD = try? NSRegularExpression(
            pattern: #"\b([a-záéíóú]{3,11})\.?(?:[,\s·]+(?:lun|mar|mié|mie|jue|vie|sáb|sab|dom|mon|tue|wed|thu|fri|sat|sun)[a-záéíóú]*\.?)?[,\s]+(\d{1,2})(?:,?\s+(\d{4}))?\b"#,
            options: [.caseInsensitive]
        ) {
            let range = NSRange(lower.startIndex..<lower.endIndex, in: lower)
            for match in regexMD.matches(in: lower, range: range) {
                guard let mRange = Range(match.range(at: 1), in: lower),
                      let dRange = Range(match.range(at: 2), in: lower),
                      let day = Int(lower[dRange]), (1...31).contains(day) else { continue }
                let mToken = String(lower[mRange])
                guard let month = monthMap.first(where: { $0.0 == mToken })?.1 else { continue }
                let year: Int = {
                    if let yRange = Range(match.range(at: 3), in: lower), let y = Int(lower[yRange]) {
                        return y
                    }
                    return defaultYear
                }()
                if let parsed = cal.date(from: DateComponents(year: year, month: month, day: day)) {
                    return cal.startOfDay(for: parsed)
                }
            }
        }

        return nil
    }

    /// Parsea un rango horario (ej. `"2:30 – 3:00pm"`, `"2:30 to 3pm"`, `"14:30 – 15:00"`) aplicando herencia correcta de AM/PM
    /// y sin leer números incrustados en el título del evento.
    private static func parseTimeRange(from timeSegment: String) -> [(hour: Int, minute: Int)] {
        guard let regex = try? NSRegularExpression(
            pattern: #"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.?\s*m\.?|p\.?\s*m\.?)?\b"#,
            options: [.caseInsensitive]
        ) else {
            return []
        }

        let range = NSRange(timeSegment.startIndex..<timeSegment.endIndex, in: timeSegment)
        var tokens: [ParsedClockToken] = []
        for match in regex.matches(in: timeSegment, range: range) {
            guard let hRange = Range(match.range(at: 1), in: timeSegment),
                  let h = Int(timeSegment[hRange]) else { continue }
            let hasColonMinutes = (match.range(at: 2).location != NSNotFound)
            let m: Int = {
                if let mRange = Range(match.range(at: 2), in: timeSegment), let parsedM = Int(timeSegment[mRange]) {
                    return parsedM
                }
                return 0
            }()
            let meridiem: String? = {
                guard let apRange = Range(match.range(at: 3), in: timeSegment) else { return nil }
                let ap = timeSegment[apRange].lowercased()
                if ap.contains("p") { return "pm" }
                if ap.contains("a") { return "am" }
                return nil
            }()

            // Ignorar números sueltos sin `:MM` ni `am/pm` salvo que sea un rango explícito (ej. "2 – 3pm")
            let isLikelyTime = hasColonMinutes || meridiem != nil || timeSegment.contains("–") || timeSegment.contains("-") || timeSegment.lowercased().contains(" to ") || timeSegment.lowercased().contains(" a ")
            guard isLikelyTime, h >= 0, h <= 23, m >= 0, m <= 59 else { continue }
            tokens.append(ParsedClockToken(hour: h, minute: m, explicitMeridiem: meridiem))
            if tokens.count >= 2 { break }
        }

        guard !tokens.isEmpty else { return [] }

        // Herencia de AM/PM estilo Google Calendar: "2:30 – 3:00pm" -> ambos son PM (14:30 – 15:00)
        if tokens.count >= 2 {
            if tokens[0].explicitMeridiem == nil, let endMeridiem = tokens[1].explicitMeridiem {
                let startH = tokens[0].hour
                let endH = tokens[1].hour
                if endMeridiem == "pm" {
                    let end24 = (endH < 12) ? (endH + 12) : endH
                    if startH >= 1 && startH <= 11 && (startH + 12) <= end24 {
                        tokens[0].hour = startH + 12
                    }
                } else if endMeridiem == "am" && startH == 12 {
                    tokens[0].hour = 0
                }
            } else if let startMeridiem = tokens[0].explicitMeridiem, tokens[1].explicitMeridiem == nil {
                if startMeridiem == "pm" && tokens[1].hour >= 1 && tokens[1].hour <= 11 {
                    let start24 = (tokens[0].hour < 12) ? (tokens[0].hour + 12) : tokens[0].hour
                    if (tokens[1].hour + 12) >= start24 {
                        tokens[1].hour += 12
                    }
                }
            }
        }

        // Aplicar meridiem explícito en cada token
        var resolved: [(hour: Int, minute: Int)] = []
        for token in tokens {
            var h = token.hour
            if token.explicitMeridiem == "pm" && h < 12 {
                h += 12
            } else if token.explicitMeridiem == "am" && h == 12 {
                h = 0
            }
            if h >= 0 && h < 24 {
                resolved.append((h, token.minute))
            }
        }
        return resolved
    }

    static func parseExtractedItems(
        _ items: [[String: Any]],
        account: GoogleAccount,
        now: Date = Date(),
        calendar cal: Calendar = .current
    ) -> [NotchCalendarEvent] {

        var output: [NotchCalendarEvent] = []
        var dedupKeys = Set<String>()

        for (idx, item) in items.enumerated() {
            let lines = item["lines"] as? [String] ?? []
            let ariaText = (item["aria"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawText = (item["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let fullText = !ariaText.isEmpty ? ariaText : rawText
            guard !fullText.isEmpty else { continue }

            // 1. Resolver fecha del evento de forma inequívoca (NUNCA asumir "hoy" si no se conoce la fecha real)
            let dayHeaderText = (item["dayHeaderText"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedDay: Date? =
                decodeGoogleDateKey(item["dataDate"] as? String, calendar: cal)
                ?? decodeGoogleDateKey(item["dateKey"] as? String, calendar: cal)
                ?? parseExplicitMonthNameDate(from: ariaText, referenceDate: now, calendar: cal)
                ?? parseExplicitMonthNameDate(from: dayHeaderText, referenceDate: now, calendar: cal)
                ?? {
                    let lower = (ariaText + " " + dayHeaderText).lowercased()
                    if lower.contains("today") || lower.contains("hoy") {
                        return cal.startOfDay(for: now)
                    }
                    return nil
                }()

            guard let baseDay = resolvedDay else {
                // Sin fecha confirmada: evitar mostrar eventos de otros días/meses como si fueran de hoy
                continue
            }

            // 2. Extraer horario SOLO desde la línea de horario o el primer segmento de aria-label (nunca desde el título)
            let timeLine = lines.first { line in
                let stripped = line.replacingOccurrences(of: #"[\d:\s–\-apmAPMa\.m\.p\.m\.to]+"#, with: "", options: .regularExpression)
                return stripped.count <= 2 && line.rangeOfCharacter(from: .decimalDigits) != nil
            }
            let ariaLeadingTimeSegment = ariaText.components(separatedBy: ",").first ?? ""
            let times: [(hour: Int, minute: Int)] = {
                if let timeLine {
                    let parsed = parseTimeRange(from: timeLine)
                    if !parsed.isEmpty { return parsed }
                }
                if !ariaLeadingTimeSegment.isEmpty {
                    let parsed = parseTimeRange(from: ariaLeadingTimeSegment)
                    if !parsed.isEmpty { return parsed }
                }
                return []
            }()

            // 3. Elegir el título más limpio (línea que no sea únicamente un rango horario)
            let titleCandidate = lines.first { line in
                let stripped = line.replacingOccurrences(of: #"[\d:\s–\-apmAPMa\.m\.p\.m\.]+"#, with: "", options: .regularExpression)
                return stripped.count >= 2
            } ?? {
                let parts = ariaText.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                return parts.count >= 2 ? parts[1] : (lines.first ?? "")
            }()
            let cleanTitle = titleCandidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard cleanTitle.count >= 2 else { continue }

            let isAllDay = times.isEmpty
            let startDate: Date
            let endDate: Date
            if let first = times.first {
                startDate = cal.date(bySettingHour: first.hour, minute: first.minute, second: 0, of: baseDay) ?? baseDay
                if times.count >= 2 {
                    let second = times[1]
                    var candidateEnd = cal.date(bySettingHour: second.hour, minute: second.minute, second: 0, of: baseDay) ?? startDate.addingTimeInterval(1800)
                    if candidateEnd <= startDate {
                        if second.hour == 0 && second.minute == 0 {
                            candidateEnd = cal.date(byAdding: .day, value: 1, to: baseDay) ?? startDate.addingTimeInterval(1800)
                        } else {
                            candidateEnd = startDate.addingTimeInterval(1800)
                        }
                    }
                    endDate = candidateEnd
                } else {
                    endDate = startDate.addingTimeInterval(1800)
                }
            } else {
                startDate = baseDay
                endDate = cal.date(byAdding: .day, value: 1, to: baseDay) ?? baseDay.addingTimeInterval(86400)
            }

            // 4. Deduplicar por título normalizado + día + hora de inicio (evita filas duplicadas)
            let dayStamp = Int(baseDay.timeIntervalSince1970)
            let dedupKey = "\(cleanTitle.lowercased())::\(dayStamp)::\(Int(startDate.timeIntervalSince1970))"
            guard !dedupKeys.contains(dedupKey) else { continue }
            dedupKeys.insert(dedupKey)

            var rgb = NotchRGBColor(r: 0.26, g: 0.52, b: 0.96)
            if let arr = item["color"] as? [Double], arr.count == 3 {
                rgb = NotchRGBColor(r: arr[0], g: arr[1], b: arr[2])
            }

            let rawMeet = item["meetUrl"] as? String
            let meetURL = rawMeet.flatMap(URL.init(string:)) ?? NotchCalendarEvent.extractMeetingURL(from: [fullText])

            let dayComps = cal.dateComponents([.year, .month, .day], from: baseDay)
            let eventDayURL = URL(
                string: "https://calendar.google.com/calendar/u/0/r/day/\(dayComps.year ?? 2026)/\(dayComps.month ?? 1)/\(dayComps.day ?? 1)"
            ) ?? URL(string: "https://calendar.google.com/calendar/u/0/r")

            output.append(
                NotchCalendarEvent(
                    id: "gcal::\(account.id.uuidString)::\(idx)::\(cleanTitle.lowercased())::\(Int(startDate.timeIntervalSince1970))",
                    title: cleanTitle,
                    startDate: startDate,
                    endDate: endDate,
                    isAllDay: isAllDay,
                    isGoogleCalendar: true,
                    accountEmail: account.email,
                    calendarName: account.displayLabel,
                    color: rgb,
                    eventURL: eventDayURL,
                    meetingURL: meetURL,
                    location: meetURL != nil ? "Google Meet" : nil
                )
            )
        }
        return output
    }

    private func finish(events: [NotchCalendarEvent]?, error: String?, needsAuth: Bool) {
        guard !finished else { return }
        finished = true
        timeoutTask?.cancel()
        timeoutTask = nil
        extractionTask?.cancel()
        extractionTask = nil
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView = nil
        onComplete(account.id, events, error, needsAuth)
    }
}
