import AppKit
import CryptoKit
import Foundation

/// Analyse en lecture seule. Aucune fonction de ce fichier ne modifie le disque.
public struct Scanner: Sendable {
    public let safety: SafetyGuard
    public let home: URL
    public typealias Progress = @Sendable (String) -> Void

    public init(safety: SafetyGuard) {
        self.safety = safety
        self.home = safety.home
    }

    // MARK: Nettoyage

    public func cleanup(runningApps: [(bundleID: String, name: String)], fullAccess: Bool = false, progress: Progress) -> [CleanupCategory] {
        progress(tr("App caches…", "Caches des applications…"))
        let caches = children(of: "Library/Caches").compactMap { url -> FoundItem? in
            let name = url.lastPathComponent
            // Playwright range ses navigateurs ici : ce n'est pas un simple cache.
            let isTool = name.hasPrefix("ms-playwright")
            let running = Self.owner(of: name, in: runningApps)
            let isApple = SafetyGuard.rebuildableAppleCaches.contains(name)
            return cacheItem(url, recommended: running == nil && !isTool && !isApple,
                             note: running.map { tr("\($0) is open: quit it first", "\($0) est ouvert : ferme-le avant") }
                                ?? (isApple ? tr("macOS cache, recreated when needed", "Cache de macOS, recréé au besoin") : nil)
                                ?? (isTool ? tr("Test browsers, downloaded again when needed", "Navigateurs de test à retélécharger") : nil))
        }
        progress(tr("Logs…", "Journaux…"))
        let logs = children(of: "Library/Logs").compactMap { url in
            let running = Self.owner(of: url.lastPathComponent, in: runningApps)
            return cacheItem(url, recommended: running == nil, note: running.map { tr("\($0) is open: quit it first", "\($0) est ouvert : ferme-le avant") })
        }

        progress(tr("Developer caches…", "Caches de développement…"))
        let dev = SafetyGuard.developerCaches.compactMap { entry in
            cacheItem(home.appendingPathComponent(entry.path), name: entry.title,
                      recommended: entry.recommended, note: entry.note)
        } + children(of: ".cache").compactMap {
            cacheItem($0, recommended: false, note: $0.lastPathComponent == "huggingface" ? tr("Models will have to be downloaded again", "Les modèles devront être retéléchargés") : nil)
        }
        let internals = appCaches(running: runningApps, fullAccess: fullAccess, progress: progress)
        progress(tr("Temporary caches…", "Caches temporaires…"))
        let temporary = temporaryCaches(running: runningApps)
        progress(tr("Leftovers from removed apps…", "Restes d'apps désinstallées…"))
        let orphaned = orphans(running: runningApps, fullAccess: fullAccess)

        progress(tr("Installers and projects…", "Installateurs et projets…"))
        var installers: [FoundItem] = []
        for folder in ["Downloads", "Desktop"] {
            walk(home.appendingPathComponent(folder)) { url, info in
                if ["dmg", "pkg", "xip"].contains(url.pathExtension.lowercased()) {
                    add(&installers, FoundItem(url: url, size: info.size, date: info.modified, scope: .userFile))
                }
            }
        }
        let modules = nodeModules(progress: progress)

        return [
            CleanupCategory(id: "caches", title: tr("App caches", "Caches des applications"),
                            explanation: tr("Temporary files that apps recreate on their own.", "Fichiers temporaires que les apps recréent toutes seules."),
                            icon: "shippingbox", items: sorted(caches)),
            CleanupCategory(id: "internals", title: tr("Caches inside apps", "Caches internes des apps"),
                            explanation: tr("Images, pages and updates kept by Discord, Chrome, VS Code and others. Your accounts and settings stay.", "Images, pages et mises à jour gardées par Discord, Chrome, VS Code et les autres. Tes comptes et réglages restent."),
                            icon: "square.stack.3d.up", items: internals),
            CleanupCategory(id: "temporary", title: tr("Temporary caches", "Caches temporaires"),
                            explanation: tr("Graphics and build files that macOS recreates when needed.", "Fichiers graphiques et de compilation que macOS recrée au besoin."),
                            icon: "timer", items: temporary),
            CleanupCategory(id: "orphans", title: tr("Leftovers from removed apps", "Restes d'apps désinstallées"),
                            explanation: tr("Data whose app seems to be gone. Check them one by one.", "Données dont l'app semble avoir disparu. À vérifier une par une."),
                            icon: "questionmark.folder", items: orphaned),
            CleanupCategory(id: "logs", title: tr("Logs", "Journaux"),
                            explanation: tr("Technical history, only useful for troubleshooting.", "Historiques techniques, utiles seulement pour diagnostiquer une panne."),
                            icon: "doc.text", items: sorted(logs)),
            CleanupCategory(id: "dev", title: tr("Developer caches", "Caches de développement"),
                            explanation: tr("Packages and build files, downloaded again when needed.", "Paquets et fichiers de compilation retéléchargés au besoin."),
                            icon: "hammer", items: sorted(dev)),
            CleanupCategory(id: "installers", title: tr("Installers", "Installateurs"),
                            explanation: tr(".dmg and .pkg files, usually useless once the app is installed.", "Fichiers .dmg et .pkg, en général inutiles une fois l'app installée."),
                            icon: "arrow.down.app", items: sorted(installers)),
            CleanupCategory(id: "modules", title: tr("Projects untouched for 60 days", "Projets inactifs depuis 60 jours"),
                            explanation: tr("node_modules folders. Run npm install if you pick the project up again.", "Dossiers node_modules, à réinstaller avec npm install si tu reprends le projet."),
                            icon: "folder.badge.gearshape", items: sorted(modules)),
        ].filter { !$0.items.isEmpty }
    }

    static func owner(of cacheName: String, in apps: [(bundleID: String, name: String)]) -> String? {
        let n = cacheName.lowercased()
        return apps.first { app in
            let id = app.bundleID.lowercased(), parts = id.split(separator: ".").map(String.init)
            return n == id || n.hasPrefix(id + ".") || n == app.name.lowercased()
                || (parts.count >= 3 && n == parts[1])
        }?.name
    }

    private func cacheItem(_ url: URL, name: String? = nil, recommended: Bool, note: String?) -> FoundItem? {
        guard !Task.isCancelled, (try? safety.validate(url, scope: .cache)) != nil else { return nil }
        let size = Self.size(of: url)
        guard size > 0 else { return nil }
        return FoundItem(url: url, name: name, size: size, recommended: recommended, note: note, scope: .cache)
    }

    private func nodeModules(progress: Progress) -> [FoundItem] {
        let limit = Date().addingTimeInterval(-60 * 86_400)
        var result: [FoundItem] = []
        func visit(_ dir: URL, depth: Int) {
            guard depth <= 6, !Task.isCancelled else { return }
            let entries = (try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            let modules = entries.first { $0.lastPathComponent == "node_modules" }
            if let modules, (try? safety.validate(modules, scope: .nodeModules)) != nil {
                // Date du fichier le plus récent à la racine du projet, hors node_modules.
                let latest = entries.filter { $0 != modules }.compactMap { FileInfo($0)?.modified }.max() ?? .now
                if latest < limit {
                    progress(tr("Project \(dir.lastPathComponent)…", "Projet \(dir.lastPathComponent)…"))
                    add(&result, FoundItem(url: modules, name: dir.lastPathComponent, size: Self.size(of: modules),
                                           date: latest, scope: .nodeModules))
                }
            }
            for entry in entries where !Self.skippedFolders.contains(entry.lastPathComponent)
                && entry.pathExtension.isEmpty && FileInfo(entry)?.isDirectory == true {
                visit(entry, depth: depth + 1)
            }
        }
        for root in personalRoots { visit(root, depth: 1) }
        return result
    }

    // MARK: Captures d'écran

    public static func isScreenshot(_ name: String) -> Bool {
        // macOS écrit tantôt « ' », tantôt « ’ » selon les versions.
        let n = name.precomposedStringWithCanonicalMapping.replacingOccurrences(of: "’", with: "'").lowercased()
        let prefixes = ["screenshot", "screen shot", "screen recording", "capture d'écran", "enregistrement de l'écran",
                        "bildschirmfoto", "bildschirmaufnahme", "captura de pantalla", "grabación de pantalla", "schermata",
                        "registrazione schermo", "captura de tela", "captura de ecrã", "gravação de tela", "schermafbeelding", "schermopname"]
        let types = ["png", "jpg", "jpeg", "heic", "tiff", "pdf", "mov", "mp4"]
        return prefixes.contains { n.hasPrefix($0) } && types.contains((n as NSString).pathExtension)
    }

    public func screenshots(progress: Progress) -> [FoundItem] {
        var result: [FoundItem] = []
        for folder in ["Desktop", "Downloads", "Pictures", "Documents"] {
            progress(tr("Screenshots in \(folder)…", "Captures dans \(folder)…"))
            walk(home.appendingPathComponent(folder), skipProjects: true) { url, info in
                guard Self.isScreenshot(url.lastPathComponent) else { return }
                add(&result, FoundItem(url: url, size: info.size, date: info.created, scope: .userFile))
            }
        }
        return result.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
    }

    // MARK: Gros fichiers

    public func largeFiles(minimum: Int64 = 50_000_000, progress: Progress) -> [FoundItem] {
        var result: [FoundItem] = []
        for root in personalRoots {
            progress("\(root.lastPathComponent)…")
            walk(root) { url, info in
                guard info.size >= minimum else { return }
                add(&result, FoundItem(url: url, size: info.size, date: max(info.accessed, info.modified), scope: .userFile))
            }
        }
        return sorted(result)
    }

    // MARK: Doublons

    public func duplicates(minimum: Int64 = 100_000, progress: Progress) -> [DuplicateGroup] {
        var bySize: [Int64: [(URL, FileInfo)]] = [:]
        var seen: Set<String> = []
        for folder in ["Desktop", "Documents", "Downloads", "Movies", "Pictures"] {
            progress(tr("Reading \(folder)…", "Lecture de \(folder)…"))
            // Dans un projet, deux fichiers identiques sont souvent nécessaires : on les laisse.
            walk(home.appendingPathComponent(folder), skipProjects: true) { url, info in
                // Deux liens physiques vers le même fichier n'occupent la place qu'une fois.
                guard info.length >= minimum, seen.insert(info.identity).inserted else { return }
                bySize[info.length, default: []].append((url, info))
            }
        }
        let candidates = bySize.values.filter { $0.count > 1 }
        var groups: [DuplicateGroup] = []
        for (index, files) in candidates.enumerated() {
            if Task.isCancelled { return [] }
            progress(tr("Comparing \(index + 1) of \(candidates.count)…", "Comparaison \(index + 1) sur \(candidates.count)…"))
            // Tri rapide sur le début du fichier, puis comparaison du contenu entier.
            let byHead = Dictionary(grouping: files) { Self.hash($0.0, limit: 65_536) ?? "" }
            for (head, sameHead) in byHead where !head.isEmpty && sameHead.count > 1 {
                let byHash = Dictionary(grouping: sameHead) { Self.hash($0.0) ?? "" }
                for (hash, same) in byHash where !hash.isEmpty && same.count > 1 {
                    let items = same.sorted { $0.1.created < $1.1.created }.map {
                        FoundItem(url: $0.0, size: $0.1.size, date: $0.1.created, scope: .userFile)
                    }.filter { (try? safety.validate($0.url, scope: .userFile)) != nil }
                    if items.count > 1 { groups.append(DuplicateGroup(id: hash, items: items)) }
                }
            }
        }
        return groups.sorted { $0.reclaimable > $1.reclaimable }
    }

    static func hash(_ url: URL, limit: Int? = nil) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        do {
            if let limit {
                hasher.update(data: try handle.read(upToCount: limit) ?? Data())
            } else {
                var more = true
                while more {
                    if Task.isCancelled { return nil }
                    try autoreleasepool {
                        let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
                        hasher.update(data: chunk)
                        more = !chunk.isEmpty
                    }
                }
            }
        } catch { return nil }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Applications

    public func applications(progress: Progress) -> [InstalledApp] {
        var bundles: [URL] = []
        for folder in safety.applicationFolders {
            for url in list(folder) {
                if url.pathExtension == "app" { bundles.append(url) }
                else if FileInfo(url)?.isDirectory == true { bundles += list(url).filter { $0.pathExtension == "app" } }
            }
        }
        var result: [InstalledApp] = []
        for url in bundles {
            if Task.isCancelled { return [] }
            guard (try? safety.validate(url, scope: .application)) != nil, let bundle = Bundle(url: url),
                  let bundleID = bundle.bundleIdentifier, bundleID != Bundle.main.bundleIdentifier else { continue }
            let name = url.deletingPathExtension().lastPathComponent
            progress("\(name)…")
            let lastUsed = MDItemCreate(nil, url.path as CFString)
                .flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date }
            result.append(InstalledApp(url: url, name: name, bundleID: bundleID,
                                       version: bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
                                       size: Self.size(of: url), lastUsed: lastUsed))
        }
        return result.sorted { $0.size > $1.size }
    }

    public func leftovers(of app: InstalledApp) -> [FoundItem] {
        let scope = TrashScope.leftover(bundleID: app.bundleID, appName: app.name)
        return SafetyGuard.leftoverFolders.flatMap { folder in
            SafetyGuard.leftoverNames(bundleID: app.bundleID, appName: app.name).sorted().compactMap { name -> FoundItem? in
                let url = home.appendingPathComponent(folder.path).appendingPathComponent(name)
                guard (try? safety.validate(url, scope: scope)) != nil else { return nil }
                return FoundItem(url: url, name: folder.title, detail: (url.path as NSString).abbreviatingWithTildeInPath,
                                 size: Self.size(of: url), recommended: !folder.personalData,
                                 note: folder.personalData ? tr("May contain your documents or settings", "Peut contenir tes documents ou réglages") : nil, scope: scope)
            }
        }
    }

    // MARK: Parcours

    static let skippedFolders: Set<String> = ["node_modules", "venv", ".venv", "__pycache__", "Pods"]
    static let projectMarkers = [".git", "package.json", "wp-config.php", "Package.swift", "Cargo.toml",
                                 "pyproject.toml", "composer.json", "pubspec.yaml", "build.gradle",
                                 "requirements.txt", "Makefile", "index.html", "index.php"]
    /// Espaces de travail d'apps dont les fichiers sont liés à un projet ou à un montage.
    static let workspaceFolders: Set<String> = ["Adobe", "Codex"]

    /// Dossiers visibles du dossier de départ, hors système, musique et clouds.
    var personalRoots: [URL] {
        let excluded: Set<String> = ["Library", "Applications", "Music", "Public"]
        return list(home).filter {
            let n = $0.lastPathComponent
            return !excluded.contains(n) && !Self.skippedFolders.contains(n) && !SafetyGuard.isCloudFolder(n)
                && FileInfo($0)?.isDirectory == true
        }
    }

    private func walk(_ root: URL, skipProjects: Bool = false, visit: (URL, FileInfo) -> Void) {
        guard let items = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true }) else { return }
        while let url = autoreleasepool(invoking: { items.nextObject() as? URL }) {
            if Task.isCancelled { return }
            guard let info = FileInfo(url) else { continue }
            if info.isDirectory {
                let name = url.lastPathComponent
                if Self.skippedFolders.contains(name) || SafetyGuard.isCloudFolder(name)
                    || SafetyGuard.libraryPackages.contains(url.pathExtension.lowercased())
                    || (skipProjects && (Self.workspaceFolders.contains(name) || Self.projectMarkers.contains {
                        FileManager.default.fileExists(atPath: url.appendingPathComponent($0).path)
                    })) {
                    items.skipDescendants()
                }
            } else if info.isFile, !info.isCloudOnly {
                visit(url, info)
            }
        }
    }

    private func add(_ list: inout [FoundItem], _ item: FoundItem) {
        if (try? safety.validate(item.url, scope: item.scope)) != nil { list.append(item) }
    }

    func children(of path: String) -> [URL] { list(home.appendingPathComponent(path)) }

    func list(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil,
                                                      options: [.skipsHiddenFiles])) ?? []
    }

    private func sorted(_ items: [FoundItem]) -> [FoundItem] { items.sorted { $0.size > $1.size } }

    /// Place réellement occupée sur le disque.
    public static func size(of url: URL) -> Int64 {
        guard let info = FileInfo(url) else { return 0 }
        guard info.isDirectory else { return info.size }
        guard let items = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: nil, options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        var linked: Set<String> = []
        while let child = autoreleasepool(invoking: { items.nextObject() as? URL }) {
            if Task.isCancelled { return total }
            guard let info = FileInfo(child), info.isFile else { continue }
            if info.links > 1, !linked.insert(info.identity).inserted { continue }
            total += info.size
        }
        return total
    }
}

struct FileInfo {
    private let s: stat
    init?(_ url: URL) {
        var s = stat()
        guard lstat(url.path, &s) == 0 else { return nil }
        self.s = s
    }
    var isDirectory: Bool { s.st_mode & S_IFMT == S_IFDIR }
    var isFile: Bool { s.st_mode & S_IFMT == S_IFREG }
    /// SF_DATALESS : le contenu est dans le cloud, le lire le téléchargerait.
    var isCloudOnly: Bool { s.st_flags & 0x4000_0000 != 0 }
    var length: Int64 { Int64(s.st_size) }
    var size: Int64 { Int64(s.st_blocks) * 512 }
    var links: Int { Int(s.st_nlink) }
    var identity: String { "\(s.st_dev):\(s.st_ino)" }
    var modified: Date { Self.date(s.st_mtimespec) }
    var accessed: Date { Self.date(s.st_atimespec) }
    var created: Date { Self.date(s.st_birthtimespec) }
    private static func date(_ t: timespec) -> Date { Date(timeIntervalSince1970: Double(t.tv_sec)) }
}
