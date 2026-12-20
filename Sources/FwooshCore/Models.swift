import Foundation

/// Ce que l'élément est censé être. Le garde-fou vérifie que le chemin correspond avant tout déplacement.
public enum TrashScope: Hashable, Sendable {
    /// Enfant direct de ~/Library/Caches ou ~/Library/Logs, ou dossier de cache développeur connu.
    case cache
    /// Fichier personnel (gros fichier, doublon, capture, installateur).
    case userFile
    /// Dossier node_modules d'un projet.
    case nodeModules
    /// Application dans /Applications ou ~/Applications.
    case application
    /// Reste d'une application dans ~/Library.
    case leftover(bundleID: String, appName: String)
    /// Caches internes d'une app : seul le contenu des dossiers `parts` est retiré.
    case appCaches
    /// Données d'une app qui n'est plus installée, réparties dans `parts`.
    case orphan(bundleID: String)
    /// Fichier ou dossier personnel choisi dans l'explorateur.
    case userItem
    /// Élément déjà dans la corbeille : il ne peut qu'être supprimé définitivement.
    case trashed
}

public struct FoundItem: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let detail: String
    public let size: Int64
    public let date: Date?
    /// Présélectionné dans l'interface.
    public let recommended: Bool
    public let note: String?
    public let scope: TrashScope
    public let parts: [URL]

    public init(url: URL, name: String? = nil, detail: String? = nil, size: Int64, date: Date? = nil,
                recommended: Bool = false, note: String? = nil, scope: TrashScope, parts: [URL] = []) {
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.detail = detail ?? (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        self.size = size
        self.date = date
        self.recommended = recommended
        self.note = note
        self.scope = scope
        self.parts = parts
    }
}

public struct CleanupCategory: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let explanation: String
    public let icon: String
    public let items: [FoundItem]
    public init(id: String, title: String, explanation: String, icon: String, items: [FoundItem]) {
        self.id = id
        self.title = title
        self.explanation = explanation
        self.icon = icon
        self.items = items
    }
    public var size: Int64 { items.reduce(0) { $0 + $1.size } }
}

public struct DuplicateGroup: Identifiable, Sendable {
    /// Empreinte SHA-256 du contenu.
    public let id: String
    /// Triés du plus ancien au plus récent.
    public let items: [FoundItem]
    public init(id: String, items: [FoundItem]) { self.id = id; self.items = items }
    public var reclaimable: Int64 { (items.first?.size ?? 0) * Int64(max(0, items.count - 1)) }
}

public struct InstalledApp: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let bundleID: String
    public let version: String
    public let size: Int64
    public let lastUsed: Date?
}

public func formatSize(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
