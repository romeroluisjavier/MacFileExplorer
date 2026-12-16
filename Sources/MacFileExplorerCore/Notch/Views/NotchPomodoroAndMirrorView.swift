import AppKit
import AVFoundation
import Foundation
import Observation
import SwiftUI

/// Temporizador Pomodoro persistente del Notch (#47).
@MainActor
@Observable
public final class NotchPomodoroService {
    public static let shared = NotchPomodoroService()

    public enum Phase: String, Sendable {
        case focus
        case shortBreak

        @MainActor
        public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
            switch self {
            case .focus: return loc.text(es: "Enfoque", en: "Focus")
            case .shortBreak: return loc.text(es: "Descanso", en: "Break")
            }
        }
    }

    public var phase: Phase = .focus
    public var remainingSeconds: Int = 25 * 60
    public var isRunning: Bool = false
    public var completedSessions: Int = 0

    @ObservationIgnored private var timer: Timer?

    private init() {}

    public func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    public func pause() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    public func reset(focusMinutes: Int = 25) {
        pause()
        phase = .focus
        remainingSeconds = focusMinutes * 60
    }

    public func switchPhase(to newPhase: Phase) {
        pause()
        phase = newPhase
        remainingSeconds = (newPhase == .focus ? 25 : 5) * 60
    }

    private func tick() {
        guard isRunning else { return }
        if remainingSeconds > 0 {
            remainingSeconds -= 1
        } else {
            NSSound.beep()
            if phase == .focus {
                completedSessions += 1
                switchPhase(to: .shortBreak)
            } else {
                switchPhase(to: .focus)
            }
        }
    }

    public var formattedTime: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}

public struct NotchPomodoroOverlayView: View {
    public let accentColor: Color
    public let onBack: () -> Void

    @Bindable private var service = NotchPomodoroService.shared
    @Bindable private var loc = LocalizationManager.shared

    public init(accentColor: Color, onBack: @escaping () -> Void) {
        self.accentColor = accentColor
        self.onBack = onBack
    }

    public var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .foregroundStyle(accentColor)
                    Text("Pomodoro • \(service.phase.localizedTitle(using: loc))")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }

                Text(service.formattedTime)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)

                Text(loc.text(
                    es: "Sesiones completadas: \(service.completedSessions)",
                    en: "Completed sessions: \(service.completedSessions)"
                ))
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.6))
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        service.toggleStartPause()
                    } label: {
                        Label(
                            service.isRunning
                                ? loc.text(es: "Pausar", en: "Pause")
                                : loc.text(es: "Iniciar", en: "Start"),
                            systemImage: service.isRunning ? "pause.fill" : "play.fill"
                        )
                        .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentColor)
                    .controlSize(.small)

                    Button {
                        service.reset()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                HStack(spacing: 6) {
                    Button(loc.text(es: "25m Enfoque", en: "25m Focus")) {
                        service.switchPhase(to: .focus)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button(loc.text(es: "5m Pausa", en: "5m Break")) {
                        service.switchPhase(to: .shortBreak)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button(loc.text(es: "Volver", en: "Back")) {
                        onBack()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

public struct NotchCameraMirrorOverlayView: View {
    public let onBack: () -> Void
    @Bindable private var loc = LocalizationManager.shared

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        HStack(spacing: 12) {
            WebcamPreviewRepresentable()
                .frame(width: 176, height: 98)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                Label(
                    loc.text(es: "Espejo de Cámara", en: "Webcam Mirror"),
                    systemImage: "video.fill"
                )
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)

                Text(loc.text(
                    es: "Vista previa rápida y privada antes de entrar a una reunión. No se graba nada.",
                    en: "Quick private preview before joining a call. Nothing is recorded."
                ))
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(3)

                Spacer(minLength: 0)

                Button(loc.text(es: "Cerrar espejo", en: "Close Mirror")) {
                    onBack()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

private struct WebcamPreviewRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> WebcamContainerNSView {
        WebcamContainerNSView()
    }

    func updateNSView(_ nsView: WebcamContainerNSView, context: Context) {}
}

private final class SendableCaptureSessionBox: @unchecked Sendable {
    let session = AVCaptureSession()
}

private final class WebcamContainerNSView: NSView {
    private let sessionBox = SendableCaptureSessionBox()
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        setupCameraIfAuthorized()
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        let box = sessionBox
        if box.session.isRunning {
            box.session.stopRunning()
        }
    }

    override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }

    private func setupCameraIfAuthorized() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    DispatchQueue.main.async {
                        self?.configureSession()
                    }
                }
            }
        default:
            break
        }
    }

    private func configureSession() {
        let session = sessionBox.session
        guard previewLayer == nil,
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .medium
        session.addInput(input)
        session.commitConfiguration()

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = bounds
        if let conn = preview.connection, conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = true
        }
        layer?.addSublayer(preview)
        previewLayer = preview

        let box = sessionBox
        DispatchQueue.global(qos: .userInitiated).async {
            box.session.startRunning()
        }
    }
}
