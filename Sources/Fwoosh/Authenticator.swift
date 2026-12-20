import FwooshCore
import LocalAuthentication

/// Touch ID, Apple Watch ou mot de passe du Mac, via la fenêtre de macOS : l'app ne voit jamais le mot de passe.
enum Authenticator {
    enum Outcome { case confirmed, cancelled, unavailable(String) }

    /// macOS affiche « Fwoosh essaie de <action> ». Chaque appel redemande une confirmation.
    static func confirm(_ action: String) async -> Outcome {
        let context = LAContext()
        var problem: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            return .unavailable(problem?.localizedDescription ?? tr("Touch ID and password are unavailable.", "Touch ID et mot de passe indisponibles."))
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: action) ? .confirmed : .cancelled
        } catch let error as LAError where [.userCancel, .systemCancel, .appCancel].contains(error.code) {
            return .cancelled
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }
}
