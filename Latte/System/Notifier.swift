import UserNotifications

/// Notificaciones locales (fin de sesión, pausa por batería…).
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    /// Se conecta al centro de notificaciones la primera vez que hace falta, no al arrancar.
    private lazy var center: UNUserNotificationCenter = {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let keepAwake = UNNotificationAction(
            identifier: Self.keepAwakeAction,
            title: String(localized: "Keep awake"),
            options: []
        )
        let claude = UNNotificationCategory(
            identifier: Self.claudeCategory, actions: [keepAwake], intentIdentifiers: []
        )
        center.setNotificationCategories([claude])
        return center
    }()

    nonisolated private static let claudeCategory = "claude"
    nonisolated private static let claudeRequest = "claude-working"
    nonisolated private static let keepAwakeAction = "keep-awake"
    nonisolated private static let questionKey = "question"

    /// Se pulsó «Mantener despierto» en el aviso de Claude (con el identificador de su pregunta).
    var onKeepAwakeForClaude: ((UUID) -> Void)?
    /// Se pulsó el cuerpo del aviso de Claude.
    var onOpenClaudeQuestion: (() -> Void)?

    /// Pregunta si mantener despierto el Mac mientras Claude trabaja.
    func askAboutClaude(_ question: UUID) {
        let content = UNMutableNotificationContent()
        content.userInfo = [Self.questionKey: question.uuidString]
        content.title = String(localized: "Claude is working")
        content.body = String(localized: "Keep your Mac awake until it finishes, plus \(ClaudePolicy.graceMinutes) minutes?")
        content.categoryIdentifier = Self.claudeCategory
        content.sound = .default
        openQuestion = question
        // Puede que el usuario aún esté respondiendo al permiso (acaba de activar la detección).
        deliver(UNNotificationRequest(identifier: Self.claudeRequest, content: content, trigger: nil)) { [weak self] in
            self?.openQuestion == question
        }
    }

    /// La pregunta cuyo aviso está puesto o a la espera del permiso.
    private var openQuestion: UUID?

    func withdrawClaudeQuestion() {
        guard openQuestion != nil else { return }
        openQuestion = nil
        center.removeDeliveredNotifications(withIdentifiers: [Self.claudeRequest])
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        deliver(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Pide permiso la primera vez: la pausa por batería baja viene activada de fábrica, así
    /// que puede ser el primer aviso de Latte y sin permiso macOS lo descarta en silencio.
    /// `isStillValid` se mira al obtenerlo, por si el aviso ya sobra.
    private func deliver(_ request: UNNotificationRequest, if isStillValid: @escaping () -> Bool = { true }) {
        Task {
            guard await requestAuthorization(), isStillValid() else { return }
            try? await center.add(request)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let content = response.notification.request.content
        guard content.categoryIdentifier == Self.claudeCategory else { return }
        let action = response.actionIdentifier
        let question = (content.userInfo[Self.questionKey] as? String).flatMap(UUID.init(uuidString:))
        await MainActor.run {
            switch action {
            case Self.keepAwakeAction: if let question { onKeepAwakeForClaude?(question) }
            case UNNotificationDefaultActionIdentifier: onOpenClaudeQuestion?()
            default: break
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
