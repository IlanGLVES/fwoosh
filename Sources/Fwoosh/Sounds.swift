import AppKit

/// Bruitages joués quand une action se termine. Réglage « sounds », activé par défaut.
@MainActor
enum Sounds: String {
    case scanDone = "analyse", trashed = "corbeille", undone = "annuler", failed = "echec"

    static let setting = "sounds"
    private static var loaded: [Sounds: NSSound] = [:]

    func play() {
        guard UserDefaults.standard.object(forKey: Self.setting) as? Bool ?? true else { return }
        if Self.loaded[self] == nil, let url = Bundle.main.url(forResource: rawValue, withExtension: "wav") {
            Self.loaded[self] = NSSound(contentsOf: url, byReference: false)
        }
        guard let sound = Self.loaded[self] else { return }
        sound.stop()
        sound.volume = 0.5
        sound.play()
    }
}
