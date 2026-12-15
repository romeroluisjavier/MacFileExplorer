import AppKit
import MacFileExplorerCore
import SwiftUI

@main
struct MacSlidesApp: App {
    @NSApplicationDelegateAdaptor(StandaloneOfficeAppDelegate.self) private var appDelegate
    @ViewState private var session: StandaloneOfficeAppSession

    init() {
        InternalErrorLogger.shared.install()
        StandaloneOfficeAppDelegate.sharedKind = .macSlides
        let s = StandaloneOfficeAppSession(kind: .macSlides)
        StandaloneOfficeAppDelegate.activeSession = s
        _session = ViewState(initialValue: s)
    }

    var body: some Scene {
        Window(session.activeDocumentURL?.lastPathComponent ?? "MacSlides", id: "main") {
            StandaloneOfficeRootView(session: session)
                .frame(minWidth: 1020, minHeight: 680)
        }
        .handlesExternalEvents(matching: [])
        .commands {
            StandaloneOfficeCommands(session: session)
        }
    }
}
