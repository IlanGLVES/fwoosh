import Foundation

public enum Disposal: Sendable {
    /// Récupérable tant que la corbeille n'est pas vidée.
    case trash
    /// Définitif. L'interface exige Touch ID ou le mot de passe avant de l'utiliser.
    case erase
}

public struct TrashReport: Sendable {
    public struct Moved: Sendable { 
        /// Élément de la liste auquel appartient ce fichier.
        public let itemID: String
        public let original: URL
        /// nil si l'élément a été supprimé définitivement.
        public let trashed: URL?
        public let size: Int64
    }
    public struct Failure: Identifiable, Sendable {
        public var id: String { path }
        public let itemID: String
        public let path: String
        public let reason: String
    }
    public var moved: [Moved] = []
    public var failures: [Failure] = []
    /// Vrai si les éléments déplacés peuvent être remis à leur place.
    public var canRestore: Bool { moved.contains { $0.trashed != nil } }
    /// Éléments entièrement retirés.
    public var completedItems: Set<String> { Set(moved.map(\.itemID)).subtracting(failures.map(\.itemID)) }
    public var size: Int64 { moved.reduce(0) { $0 + $1.size } }
    public init() {}
}

/// Seul endroit du logiciel qui modifie le disque.
public struct TrashService: Sendable {
    let safety: SafetyGuard
    let mover: @Sendable (URL) throws -> URL

    public init(safety: SafetyGuard, mover: (@Sendable (URL) throws -> URL)? = nil) {
        self.safety = safety
        self.mover = mover ?? { url in
            var result: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &result)
            guard let trashed = result as URL? else { throw SafetyError(tr("Unknown location in the Trash", "Emplacement dans la corbeille inconnu")) }
            return trashed
        }
    }

    public func trash(_ items: [FoundItem], by disposal: Disposal = .trash) -> TrashReport {
        var report = TrashReport()
        for item in items {
            let targets: [URL]
            do {
                guard disposal == .erase || item.scope != .trashed else { throw SafetyError(tr("Already in the Trash", "Déjà dans la corbeille")) }
                targets = try safety.targets(of: item)
            } catch {
                report.failures.append(.init(itemID: item.id, path: item.url.path, reason: error.localizedDescription))
                continue
            }
            for target in targets {
                let size = targets.count == 1 ? item.size : Scanner.size(of: target)
                do {
                    let trashed: URL?
                    switch disposal {
                    case .trash: trashed = try mover(target)
                    case .erase: try Self.erase(target); trashed = nil
                    }
                    report.moved.append(.init(itemID: item.id, original: target, trashed: trashed, size: size))
                } catch {
                    report.failures.append(.init(itemID: item.id, path: target.path, reason: error.localizedDescription))
                }
            }
        }
        return report
    }

    /// L'élément est d'abord sorti de son dossier d'un seul coup : si macOS refuse, il reste entier à sa place.
    /// On évite ainsi une app ou un dossier à moitié supprimé.
    static func erase(_ url: URL) throws {
        let fm = FileManager.default
        let staging = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { rmdir(staging.path) } // ne retire le dossier que s'il est vide
        let staged = staging.appendingPathComponent(url.lastPathComponent)
        try fm.moveItem(at: url, to: staged)
        do {
            try fm.removeItem(at: staged)
        } catch {
            do { try fm.trashItem(at: staged, resultingItemURL: nil) } catch {
                throw SafetyError(tr("Incomplete deletion, the rest is in \(staged.path)", "Suppression incomplète, le reste est dans \(staged.path)"))
            }
            throw SafetyError(tr("Incomplete deletion, the rest is in the Trash", "Suppression incomplète, le reste est dans la corbeille"))
        }
    }

    /// Garde toujours une copie intacte : le contenu est comparé à nouveau juste avant le déplacement.
    public func trashDuplicates(_ groups: [DuplicateGroup], selected: Set<String>, by disposal: Disposal = .trash) -> TrashReport {
        var report = TrashReport()
        for group in groups {
            let chosen = group.items.filter { selected.contains($0.id) }
            guard !chosen.isEmpty else { continue }
            let kept = group.items.first { !selected.contains($0.id) && Scanner.hash($0.url) == group.id }
            guard kept != nil else {
                report.failures += chosen.map { .init(itemID: $0.id, path: $0.url.path, reason: tr("No other intact copy: file kept", "Aucune autre copie intacte : fichier conservé")) }
                continue
            }
            let unchanged = chosen.filter { Scanner.hash($0.url) == group.id }
            report.failures += chosen.filter { item in !unchanged.contains(item) }
                .map { .init(itemID: $0.id, path: $0.url.path, reason: tr("Changed since the scan: file kept", "Modifié depuis l'analyse : fichier conservé")) }
            let partial = trash(unchanged, by: disposal)
            report.moved += partial.moved
            report.failures += partial.failures
        }
        return report
    }

    /// L'app d'abord. Si elle ne peut pas être retirée, ses données restent en place.
    public func uninstall(_ app: InstalledApp, leftovers: [FoundItem], by disposal: Disposal = .trash) -> TrashReport {
        var report = trash([FoundItem(url: app.url, size: app.size, scope: .application)], by: disposal)
        guard report.failures.isEmpty else { return report }
        let rest = trash(leftovers, by: disposal)
        report.moved += rest.moved
        report.failures += rest.failures
        return report
    }

    /// Remet les éléments à leur place, sans jamais écraser un fichier existant.
    public func restore(_ report: TrashReport) -> [TrashReport.Failure] {
        report.moved.reversed().compactMap { item in
            guard let trashed = item.trashed else { return nil }
            do {
                try FileManager.default.moveItem(at: trashed, to: item.original)
                return nil
            } catch {
                return .init(itemID: item.itemID, path: item.original.path, reason: error.localizedDescription)
            }
        }
    }
}
