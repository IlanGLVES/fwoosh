import AppKit
import FwooshCore
import SwiftUI

enum Page: String, CaseIterable, Identifiable, Hashable {
    case overview, explorer, cleanup, screenshots, large, duplicates, apps
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: tr("Overview", "Vue d'ensemble")
        case .explorer: tr("Explorer", "Explorateur")
        case .cleanup: tr("Cleanup", "Nettoyage")
        case .screenshots: tr("Screenshots", "Captures d'écran")
        case .large: tr("Large files", "Gros fichiers")
        case .duplicates: tr("Duplicates", "Doublons")
        case .apps: "Applications"
        }
    }
    var icon: String {
        switch self {
        case .overview: "rectangle.3.group"
        case .explorer: "scope"
        case .cleanup: "sparkles"
        case .screenshots: "camera.viewfinder"
        case .large: "film.stack"
        case .duplicates: "doc.on.doc"
        case .apps: "square.grid.2x2"
        }
    }
    /// Couleur de la tuile. Le texte posé dessus est toujours Theme.ink.
    var color: Color {
        switch self {
        case .overview: Color(hex: 0xD9DDD6)
        case .explorer: Color(hex: 0x7ED9D6)
        case .cleanup: Color(hex: 0x86DDA8)
        case .screenshots: Color(hex: 0xFFD166)
        case .large: Color(hex: 0xFF9B7A)
        case .duplicates: Color(hex: 0xCDB0FF)
        case .apps: Color(hex: 0x93B8FF)
        }
    }
    var summary: String {
        switch self {
        case .overview: ""
        case .explorer: tr("Your whole disk, folder by folder. Files are shown in a lighter shade.", "Tout ton disque, dossier par dossier. Les fichiers sont en plus clair.")
        case .cleanup: tr("Caches, logs and installers your apps can do without", "Caches, journaux et installateurs dont tes apps peuvent se passer")
        case .screenshots: tr("All your screenshots, sorted by month", "Toutes tes captures, rangées par mois")
        case .large: tr("Your files over 50 MB, heaviest first", "Tes fichiers de plus de 50 Mo, du plus lourd au plus léger")
        case .duplicates: tr("Files with exactly the same content", "Des fichiers au contenu strictement identique")
        case .apps: tr("Uninstall an app along with the files it leaves behind", "Désinstalle une app avec les fichiers qu'elle laisse")
        }
    }
    static var scannable: [Page] { allCases.filter { $0 != .overview && $0 != .explorer } }
}

struct Disk {
    var total: Int64 = 0
    var free: Int64 = 0
    var used: Int64 { total - free }
    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    /// Place réellement occupée, fichiers purgeables compris.
    static func physicallyUsed() -> Int64? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacity else { return nil }
        return Int64(total - free)
    }

    static func read() -> Disk {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys) else { return Disk() }
        return Disk(total: Int64(v.volumeTotalCapacity ?? 0), free: v.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var page: Page = .overview
    @Published var disk = Disk.read()
    @Published var categories: [CleanupCategory] = []
    @Published var screenshots: [FoundItem] = []
    @Published var large: [FoundItem] = []
    @Published var duplicates: [DuplicateGroup] = []
    @Published var apps: [InstalledApp] = []
    @Published var trashCan: [FoundItem] = []
    @Published private(set) var explorerRoot: DiskNode?
    @Published private(set) var explorerNode: DiskNode?
    @Published private(set) var fullAccess = true
    private var picked: [String: FoundItem] = [:]
    @Published var selection: [Page: Set<String>] = [:]
    @Published private(set) var scanning: Set<Page> = []
    @Published private(set) var scanned: Set<Page> = []
    @Published private(set) var progress: [Page: String] = [:]
    @Published private(set) var isTrashing = false
    @Published var report: TrashReport?
    @Published var message: String?

    private let safety: SafetyGuard
    private let isDemo: Bool
    private let scanner: FwooshCore.Scanner
    private let trashService: TrashService
    private var tasks: [Page: Task<Void, Never>] = [:]
    /// Vrai pendant la réanalyse qui suit une annulation : elle a déjà eu son bruitage.
    private var quietScan = false

    init() {
        // FWOOSH_HOME permet d'essayer l'app sur un dossier de démonstration.
        if let demo = ProcessInfo.processInfo.environment["FWOOSH_HOME"] {
            let home = URL(fileURLWithPath: demo)
            let safety = SafetyGuard(home: home, applicationFolders: [home.appendingPathComponent("Applications")])
            let bin = home.appendingPathComponent(".Trash")
            self.safety = safety
            isDemo = true
            scanner = Scanner(safety: safety)
            trashService = TrashService(safety: safety) { url in
                try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
                let target = bin.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
                try FileManager.default.moveItem(at: url, to: target)
                return target
            }
        } else {
            let safety = SafetyGuard()
            self.safety = safety
            isDemo = false
            scanner = Scanner(safety: safety)
            trashService = TrashService(safety: safety)
        }
        refreshAccess()
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAccess() }
        }
    }

    private func refreshAccess() {
        let access = isDemo || Scanner.hasFullDiskAccess()
        if access != fullAccess { fullAccess = access }
    }

    // MARK: Analyse

    func scanAll() { Page.scannable.forEach(scan) }

    func scan(_ page: Page) {
        guard !scanning.contains(page), !isTrashing, page != .overview else { return }
        scanning.insert(page)
        progress[page] = tr("Getting ready…", "Préparation…")
        let scanner = scanner, access = fullAccess, home = safety.home
        let used = isDemo ? nil : Disk.physicallyUsed()
        let running = NSWorkspace.shared.runningApplications.compactMap { app in
            app.bundleIdentifier.map { (bundleID: $0, name: app.localizedName ?? $0) }
        }
        let report: @Sendable (String) -> Void = { text in
            Task { @MainActor [weak self] in
                if self?.scanning.contains(page) == true { self?.progress[page] = text }
            }
        }
        tasks[page] = Task.detached(priority: .userInitiated) { [weak self] in
            let apply: @MainActor @Sendable (AppModel) -> Void
            switch page {
            case .cleanup:
                let r = scanner.cleanup(runningApps: running, fullAccess: access, progress: report)
                let bin = scanner.trashContents()
                apply = { m in
                    m.trashCan = bin
                    m.categories = r
                    m.selection[page] = Set(r.flatMap(\.items).filter(\.recommended).map(\.id))
                }
            case .screenshots:
                let r = scanner.screenshots(progress: report)
                apply = { $0.screenshots = r; $0.selection[page] = [] }
            case .large:
                let r = scanner.largeFiles(progress: report)
                apply = { $0.large = r; $0.selection[page] = [] }
            case .duplicates:
                let r = scanner.duplicates(progress: report)
                apply = { $0.duplicates = r; $0.selection[page] = [] }
            case .apps:
                let r = scanner.applications(progress: report)
                apply = { $0.apps = r }
            case .explorer:
                let explorer = DiskExplorer(home: home, fullAccess: access) { report(tr("\(formatSize($0)) measured", "\(formatSize($0)) mesurés")) }
                let root = await withTaskCancellationHandler { explorer.scan(used: used) } onCancel: { explorer.stop() }
                apply = { m in
                    m.explorerRoot = root
                    m.explorerNode = root
                    m.picked = [:]
                    m.selection[page] = []
                }
            case .overview:
                apply = { _ in }
            }
            let cancelled = Task.isCancelled
            await self?.finish(page, cancelled: cancelled, apply: apply)
        }
    }

    private func finish(_ page: Page, cancelled: Bool, apply: @MainActor (AppModel) -> Void) {
        if !cancelled { apply(self); scanned.insert(page) }
        scanning.remove(page)
        progress[page] = nil
        tasks[page] = nil
        disk = Disk.read()
        // Un seul son quand toutes les analyses lancées sont finies.
        if scanning.isEmpty {
            if !cancelled && !quietScan { Sounds.scanDone.play() }
            quietScan = false
        }
    }

    func cancel(_ page: Page) { tasks[page]?.cancel() }

    // MARK: Contenu et sélection

    func items(_ page: Page) -> [FoundItem] {
        switch page {
        case .cleanup: categories.flatMap(\.items)
        case .screenshots: screenshots
        case .large: large
        case .duplicates: duplicates.flatMap(\.items)
        case .explorer: picked.values.sorted { $0.size > $1.size }
        case .overview, .apps: []
        }
    }

    /// Place concernée, affichée sur la vue d'ensemble.
    func total(_ page: Page) -> Int64 {
        switch page {
        case .duplicates: duplicates.reduce(0) { $0 + $1.reclaimable }
        case .apps: apps.reduce(0) { $0 + $1.size }
        case .explorer: explorerRoot?.size ?? 0
        case .cleanup: (items(page) + trashCan).reduce(0) { $0 + $1.size }
        default: items(page).reduce(0) { $0 + $1.size }
        }
    }

    func countLabel(_ page: Page) -> String {
        switch page {
        case .apps: plural(apps.count, "app", "apps", "application", "applications")
        case .explorer: plural(explorerRoot?.fileCount ?? 0, "file", "files", "fichier", "fichiers")
        default: plural(items(page).count, "item", "items", "élément", "éléments")
        }
    }

    // MARK: Explorateur

    func open(_ node: DiskNode) { explorerNode = node }

    func canPick(_ node: DiskNode) -> Bool { node.kind != .rest && !node.isLocked && safety.canSelect(node.url) }

    /// Coché lui-même, ou contenu dans un dossier coché.
    func isPicked(_ node: DiskNode) -> Bool {
        guard let ids = selection[.explorer], !ids.isEmpty else { return false }
        let path = node.path
        return ids.contains(path) || ids.contains { path.hasPrefix($0 + "/") }
    }

    func togglePick(_ node: DiskNode) {
        let path = node.path
        var ids = selection[.explorer] ?? []
        if ids.remove(path) == nil {
            if let folder = ids.first(where: { path.hasPrefix($0 + "/") }) {
                message = tr("The whole “\((folder as NSString).lastPathComponent)” folder is already selected.", "Le dossier « \((folder as NSString).lastPathComponent) » est déjà coché en entier.")
                return
            }
            ids = ids.filter { !$0.hasPrefix(path + "/") }
            ids.insert(path)
            picked[path] = FoundItem(url: node.url, size: node.size, scope: .userItem)
        }
        picked = picked.filter { ids.contains($0.key) }
        selection[.explorer] = ids
    }

    func selected(_ page: Page) -> [FoundItem] {
        let ids = selection[page] ?? []
        return items(page).filter { ids.contains($0.id) }
    }

    func isSelected(_ item: FoundItem, _ page: Page) -> Bool { selection[page]?.contains(item.id) ?? false }

    func toggle(_ item: FoundItem, _ page: Page) {
        var ids = selection[page] ?? []
        if ids.remove(item.id) == nil {
            // Dans un groupe de doublons, il reste toujours au moins une copie non cochée.
            if page == .duplicates, let group = duplicates.first(where: { $0.items.contains(item) }),
               group.items.filter({ ids.contains($0.id) }).count >= group.items.count - 1 {
                message = tr("At least one copy of this file has to stay.", "Il faut garder au moins une copie de ce fichier.")
                return
            }
            ids.insert(item.id)
        }
        selection[page] = ids
    }

    func set(_ items: [FoundItem], selected: Bool, _ page: Page) {
        let ids = Set(items.map(\.id))
        selection[page] = selected ? (selection[page] ?? []).union(ids) : (selection[page] ?? []).subtracting(ids)
    }

    func keepOldestDuplicates() {
        selection[.duplicates] = Set(duplicates.flatMap { $0.items.dropFirst() }.map(\.id))
    }

    // MARK: Corbeille

    func remove(_ page: Page, by disposal: Disposal) {
        let chosen = selected(page), groups = duplicates, ids = selection[page] ?? [], service = trashService
        guard !chosen.isEmpty else { return }
        perform(disposal, what: describe(chosen.count, chosen.reduce(0) { $0 + $1.size })) {
            page == .duplicates ? service.trashDuplicates(groups, selected: ids, by: disposal) : service.trash(chosen, by: disposal)
        }
    }

    func emptyTrash() {
        let items = trashCan, service = trashService
        guard !items.isEmpty else { return }
        perform(.erase, what: tr("everything in the Trash (\(formatSize(items.reduce(0) { $0 + $1.size })))", "le contenu de la corbeille (\(formatSize(items.reduce(0) { $0 + $1.size })))")) { service.trash(items, by: .erase) }
    }

    func leftovers(of app: InstalledApp) async -> [FoundItem] {
        let scanner = scanner
        return await Task.detached { scanner.leftovers(of: app) }.value
    }

    func isRunning(_ app: InstalledApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
    }

    func uninstall(_ app: InstalledApp, leftovers: [FoundItem], by disposal: Disposal) {
        guard !isRunning(app) else { message = tr("\(app.name) is open. Quit it before uninstalling it.", "\(app.name) est ouvert. Quitte l'app avant de la désinstaller."); return }
        let service = trashService
        let size = leftovers.reduce(app.size) { $0 + $1.size }
        perform(disposal, what: "\(app.name) (\(formatSize(size)))") { service.uninstall(app, leftovers: leftovers, by: disposal) }
    }

    private func describe(_ count: Int, _ size: Int64) -> String {
        "\(plural(count, "item", "items", "élément", "éléments")) (\(formatSize(size)))"
    }

    /// La liste à retirer est figée avant la demande : ce qui est confirmé est exactement ce qui est supprimé.
    private func perform(_ disposal: Disposal, what: String, _ work: @escaping @Sendable () -> TrashReport) {
        guard !isTrashing else { return }
        isTrashing = true
        Task {
            if disposal == .erase {
                switch await Authenticator.confirm(tr("permanently delete \(what)", "supprimer définitivement \(what)")) {
                case .confirmed: break
                case .cancelled: isTrashing = false; return
                case .unavailable(let reason):
                    isTrashing = false
                    message = tr("Nothing was deleted. \(reason)", "Rien n'a été supprimé. \(reason)")
                    return
                }
            }
            let result = await Task.detached(priority: .userInitiated, operation: work).value
            removeFromLists(result.completedItems)
            prune(result.moved.map(\.original.path))
            if disposal == .trash && fullAccess {
                let scanner = scanner
                trashCan = await Task.detached { scanner.trashContents() }.value
            }
            report = result
            isTrashing = false
            (result.moved.isEmpty ? Sounds.failed : .trashed).play()
            disk = Disk.read()
        }
    }

    /// Retire de l'explorateur ce qui vient de partir, sans tout mesurer à nouveau.
    private func prune(_ paths: [String]) {
        guard let root = explorerRoot else { return }
        for path in paths { root.find(path)?.detach() }
        while let node = explorerNode, node !== root, node.ancestors.first !== root { explorerNode = root }
        objectWillChange.send()
    }

    private func removeFromLists(_ ids: Set<String>) {
        categories = categories.map { c in
            CleanupCategory(id: c.id, title: c.title, explanation: c.explanation, icon: c.icon,
                            items: c.items.filter { !ids.contains($0.id) })
        }.filter { !$0.items.isEmpty }
        screenshots.removeAll { ids.contains($0.id) }
        large.removeAll { ids.contains($0.id) }
        duplicates = duplicates.map { g in DuplicateGroup(id: g.id, items: g.items.filter { !ids.contains($0.id) }) }
            .filter { $0.items.count > 1 }
        apps.removeAll { ids.contains($0.id) }
        trashCan.removeAll { ids.contains($0.id) }
        picked = picked.filter { !ids.contains($0.key) }
        for page in selection.keys { selection[page]?.subtract(ids) }
    }

    func undo() {
        guard let last = report, !isTrashing else { return }
        isTrashing = true
        let service = trashService
        Task {
            let failures = await Task.detached { service.restore(last) }.value
            isTrashing = false
            report = nil
            message = failures.isEmpty
                ? tr("Undone: ", "C'est annulé : ") + plural(last.moved.count, "item put back.", "items put back.", "élément remis en place.", "éléments remis en place.")
                : plural(failures.count, "item could not be put back and is still in the Trash.", "items could not be put back and are still in the Trash.",
                         "élément n'a pas pu être remis en place et reste dans la corbeille.", "éléments n'ont pas pu être remis en place et restent dans la corbeille.")
            (failures.isEmpty ? Sounds.undone : .failed).play()
            // L'explorateur est long à mesurer : on ne le relance que s'il est à l'écran.
            if page != .explorer { scanned.remove(.explorer); explorerRoot = nil; explorerNode = nil }
            quietScan = !scanned.isEmpty
            scanned.forEach(scan)
        }
    }

    func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
    }
}
