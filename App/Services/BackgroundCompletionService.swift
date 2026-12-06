import Foundation
import UserNotifications
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Ermöglicht das Fertigrechnen von Antworten im Hintergrund (~25–30 s per iOS Background Task)
/// und blendet bei Fertigstellung im Hintergrund ein kurzes, stummes Banner ein, das sich selbst wieder löscht.
@MainActor
final class BackgroundCompletionService: NSObject {
    static let shared = BackgroundCompletionService()

    private static let notificationID = "foundationai.reply.ready"

    #if os(iOS)
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    #endif
    private var autoClearTask: Task<Void, Never>?

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: - Hintergrund-Zeitfenster (beginBackgroundTask auf iOS; macOS läuft ohnehin weiter)

    func beginBackgroundProtection(label: String, onExpiring: @escaping @MainActor () -> Void) {
        #if os(iOS)
        endBackgroundProtection()
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: label) { [weak self] in
            Task { @MainActor [weak self] in
                onExpiring()
                self?.endBackgroundProtection()
            }
        }
        #endif
    }

    func endBackgroundProtection() {
        #if os(iOS)
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
        #endif
    }

    // MARK: - Sanfter, stummer & selbst-aufräumender Fertig-Hinweis

    func requestNotificationPermissionIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return true
        #if os(iOS)
        case .ephemeral:
            return true
        #endif
        case .notDetermined:
            do {
                // Nur visuelle Banner (kein Ton, kein rotes Badge!)
                return try await center.requestAuthorization(options: [.alert])
            } catch {
                return false
            }
        default:
            return false
        }
    }

    /// Zeigt NUR dann einen kurzen, stummen Hinweis oben am Bildschirmrand, wenn die App gerade im Hintergrund ist,
    /// und räumt ihn nach wenigen Sekunden selbstständig wieder aus der Mitteilungszentrale auf.
    func notifyReplyReadyIfInBackground(chatTitle: String, replyText: String) async {
        #if os(iOS)
        let isActive = UIApplication.shared.applicationState == .active
        #elseif os(macOS)
        let isActive = NSApp.isActive
        #else
        let isActive = true
        #endif
        guard !isActive else {
            clearDeliveredNotifications()
            return
        }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let isAuthorized: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            isAuthorized = true
        #if os(iOS)
        case .ephemeral:
            isAuthorized = true
        #endif
        default:
            isAuthorized = false
        }
        guard isAuthorized else {
            return
        }

        let plain = ConversationMarkdownExporter.plainTextForSpeech(replyText)
        let preview: String
        if plain.isEmpty {
            preview = "Deine Antwort ist fertig."
        } else if plain.count <= 110 {
            preview = plain
        } else {
            preview = String(plain.prefix(107)) + "…"
        }

        let content = UNMutableNotificationContent()
        content.title = chatTitle.isEmpty || chatTitle == ChatConversation.defaultTitle ? "Antwort fertig" : chatTitle
        content.body = preview
        content.sound = nil // Komplett lautlos & unaufdringlich
        content.interruptionLevel = .active

        let request = UNNotificationRequest(
            identifier: Self.notificationID,
            content: content,
            trigger: nil
        )

        try? await center.add(request)

        // Räumt den Hinweis nach 8 Sekunden selbstständig wieder aus der Mitteilungszentrale weg
        autoClearTask?.cancel()
        autoClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.clearDeliveredNotifications()
        }
    }

    func clearDeliveredNotifications() {
        autoClearTask?.cancel()
        autoClearTask = nil
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
    }
}

extension BackgroundCompletionService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Wenn die App bereits im Vordergrund offen ist, gar nichts anzeigen.
        []
    }
}
