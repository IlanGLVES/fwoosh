import AppKit
import Foundation

/// Règles et analyse des caches rangés à l'intérieur des applications.
extension SafetyGuard {
    /// Caches de macOS sans risque, recréés à la demande. Tous les autres « com.apple.* » restent refusés.
    public static let rebuildableAppleCaches: Set<String> = [
        "com.apple.helpd", "com.apple.python", "com.apple.Music", "com.apple.TV", "com.apple.podcasts",
        "com.apple.AppleMediaServices", "com.apple.appstoreagent", "com.apple.amsengagementd",
        "com.apple.AMPDevicesAgent", "com.apple.parsecd", "com.apple.storekitagent", "com.apple.iTunes",
    ]

    /// Dossiers de cache créés par Chromium, Electron, VS Code et Adobe. Aucun ne contient de session ni de réglage.
    static let internalCacheNames: Set<String> = [
        "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache", "GrShaderCache", "ShaderCache",
        "GraphiteDawnCache", "CachedData", "CachedExtensionVSIXs", "crx_cache", "extensions_crx_cache",
        "component_crx_cache", "gecko_cache", "Media Cache", "Media Cache Files",
    ]
    static let protectedSupport: Set<String> = [
        "addressbook", "mobilesync", "clouddocs", "icloud", "knowledge", "fileprovider", "callhistorydb",
        "callhistorytransactions", "crashreporter", "dock", "syncservices",
    ]

    static func isProtectedSupport(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.hasPrefix("com.apple.") || n.hasPrefix(".") || protectedSupport.contains(n)
    }

    static func isInternalCache(_ url: URL) -> Bool {
        let name = url.lastPathComponent.replacingOccurrences(of: ".noindex", with: "")
        let parent = url.deletingLastPathComponent().lastPathComponent
        if internalCacheNames.contains(name) { return true }
        if name == "ScriptCache" { return parent == "Service Worker" }
        if name == "cache" { return parent == "Shared Dictionary" }
        // « Cache » est un nom trop courant : on exige le format de Chromium.
        return name == "Cache" && ["Cache_Data", "data_0", "index-dir"].contains {
            FileManager.default.fileExists(atPath: url.appendingPathComponent($0).path)
        }
    }

    /// Vérifie un dossier dont on ne videra que le contenu, jamais le dossier lui-même.
    func validateCacheFolder(_ url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw SafetyError(tr("The item no longer exists", "L'élément n'existe plus")) }
        guard info.st_mode & S_IFMT == S_IFDIR, !url.pathComponents.contains(".."),
              let real = Self.real(url) else { throw SafetyError(tr("Not a cache folder", "Ce n'est pas un dossier de cache")) }
        let name = real.lastPathComponent
        if let userCacheFolder, real.deletingLastPathComponent().path == userCacheFolder.path {
            guard name == "clang" || (name.contains(".") && !Self.isSystemCache(name)) else {
                throw SafetyError(tr("Cache managed by macOS", "Cache géré par macOS"))
            }
            return
        }
        guard let rel = relative(real, to: home), rel.count >= 4, rel[0] == "Library" else {
            throw SafetyError(tr("Outside the allowed cache folders", "Hors des dossiers de cache autorisés"))
        }
        let id = rel[2]
        switch rel[1] {
        case "Containers" where Array(rel.dropFirst(3)) == ["Data", "Library", "Caches"] && !Self.isProtectedSupport(id): return
        case "Group Containers" where Array(rel.dropFirst(3)) == ["Library", "Caches"] && !id.lowercased().contains("com.apple"): return
        case "Application Support" where rel.count <= 10 && !Self.isProtectedSupport(id) && Self.isInternalCache(real): return
        default: throw SafetyError(tr("Outside the allowed cache folders", "Hors des dossiers de cache autorisés"))
        }
    }

    /// Identifiant d'app contenu dans un nom de fichier : « com.exemple.app.plist » donne « com.exemple.app ».
    static func bundleID(in name: String) -> String? {
        var id = name
        for suffix in [".plist", ".savedState", ".binarycookies"] where id.hasSuffix(suffix) { id.removeLast(suffix.count) }
        let parts = id.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, (2...4).contains(parts[0].count), !parts.contains(""), !id.contains(" "),
              !id.lowercased().contains("apple") else { return nil }
        return id
    }

    static let orphanFolders = ["Library/Application Support", "Library/HTTPStorages", "Library/WebKit",
                                "Library/Saved Application State", "Library/Preferences", "Library/Containers"]

    func validateOrphan(_ url: URL, bundleID: String) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw SafetyError(tr("The item no longer exists", "L'élément n'existe plus")) }
        guard info.st_mode & S_IFMT != S_IFLNK, let parent = Self.real(url.deletingLastPathComponent()),
              Self.orphanFolders.contains(where: { home.appendingPathComponent($0).path == parent.path }),
              Self.bundleID(in: url.lastPathComponent) == bundleID else { throw SafetyError(tr("Does not match an app leftover", "Ne correspond pas à un reste d'app")) }
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) == nil else {
            throw SafetyError(tr("This app is still installed", "Cette app est encore installée"))
        }
    }

    /// Ce qui sera réellement déplacé pour un élément de la liste, après contrôle.
    func targets(of item: FoundItem) throws -> [URL] {
        switch item.scope {
        case .appCaches:
            return try item.parts.flatMap { folder -> [URL] in
                try validateCacheFolder(folder)
                return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            }
        case let .orphan(bundleID):
            try item.parts.forEach { try validateOrphan($0, bundleID: bundleID) }
            return item.parts
        default:
            try validate(item.url, scope: item.scope)
            return [item.url]
        }
    }
}

extension Scanner {
    /// Vrai si l'utilisateur a donné l'accès complet au disque dans Réglages Système.
    public static func hasFullDiskAccess(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let fd = open(home.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db").path, O_RDONLY)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }

    /// Caches internes, regroupés par application.
    func appCaches(running: [(bundleID: String, name: String)], fullAccess: Bool, progress: Progress) -> [FoundItem] {
        var result: [FoundItem] = []
        func add(_ url: URL, _ folders: [URL], name: String? = nil) {
            let valid = folders.filter { (try? safety.validateCacheFolder($0)) != nil }
            let size = valid.reduce(Int64(0)) { $0 + Self.size(of: $1) }
            guard size >= 100_000 else { return }
            let label = name ?? url.lastPathComponent
            let owner = Self.owner(of: label, in: running)
            result.append(FoundItem(url: url, name: label, detail: plural(valid.count, "cache folder", "cache folders", "dossier de cache", "dossiers de cache"),
                                    size: size, recommended: owner == nil,
                                    note: owner.map { tr("\($0) is open: quit it first", "\($0) est ouvert : ferme-le avant") }, scope: .appCaches, parts: valid))
        }
        for app in list(home.appendingPathComponent("Library/Application Support"))
        where FileInfo(app)?.isDirectory == true && !SafetyGuard.isProtectedSupport(app.lastPathComponent) {
            if Task.isCancelled { return [] }
            progress(tr("\(app.lastPathComponent) caches…", "Caches de \(app.lastPathComponent)…"))
            var folders: [URL] = []
            func visit(_ dir: URL, depth: Int) {
                for child in list(dir) where FileInfo(child)?.isDirectory == true {
                    if SafetyGuard.isInternalCache(child) { folders.append(child) }
                    else if depth < 6 && child.lastPathComponent != "node_modules" { visit(child, depth: depth + 1) }
                }
            }
            visit(app, depth: 1)
            if !folders.isEmpty { add(app, folders) }
        }
        // Sans accès complet, lire ces dossiers ferait apparaître une demande de macOS pour chaque app.
        if fullAccess {
            progress(tr("App Store app caches…", "Caches des apps de l'App Store…"))
            for app in list(home.appendingPathComponent("Library/Containers")) {
                add(app, [app.appendingPathComponent("Data/Library/Caches")])
            }
            for app in list(home.appendingPathComponent("Library/Group Containers")) {
                add(app, [app.appendingPathComponent("Library/Caches")])
            }
        }
        return result.sorted { $0.size > $1.size }
    }

    /// Caches graphiques et de compilation, dans le dossier temporaire de macOS.
    func temporaryCaches(running: [(bundleID: String, name: String)]) -> [FoundItem] {
        guard let root = safety.userCacheFolder else { return [] }
        return list(root).compactMap { url -> FoundItem? in
            guard (try? safety.validateCacheFolder(url)) != nil else { return nil }
            let size = Self.size(of: url), name = url.lastPathComponent
            guard size >= 100_000 else { return nil }
            let owner = Self.owner(of: name, in: running) ?? running.first { name.hasPrefix($0.bundleID + ".") }?.name
            return FoundItem(url: url, name: name == "clang" ? tr("Apple compiler (clang)", "Compilateur Apple (clang)") : name, detail: tr("Temporary cache", "Cache temporaire"), size: size,
                             recommended: owner == nil, note: owner.map { tr("\($0) is open: quit it first", "\($0) est ouvert : ferme-le avant") },
                             scope: .appCaches, parts: [url])
        }.sorted { $0.size > $1.size }
    }

    /// Données d'apps qui ne sont plus installées. Jamais présélectionnées.
    func orphans(running: [(bundleID: String, name: String)], fullAccess: Bool) -> [FoundItem] {
        // Un éditeur dont au moins une app est installée est écarté en entier : ses apps partagent souvent leurs données.
        func vendor(_ id: String) -> String { id.lowercased().split(separator: ".").prefix(2).joined(separator: ".") }
        var vendors = Set(running.map { vendor($0.bundleID) })
        for folder in safety.applicationFolders + [URL(fileURLWithPath: "/Library/PreferencePanes"), URL(fileURLWithPath: "/Library/Input Methods")] {
            for url in list(folder) {
                for bundle in [url] + (FileInfo(url)?.isDirectory == true && url.pathExtension != "app" ? list(url) : []) {
                    if let id = Bundle(url: bundle)?.bundleIdentifier { vendors.insert(vendor(id)) }
                }
            }
        }
        var found: [String: [URL]] = [:]
        for folder in SafetyGuard.orphanFolders where fullAccess || folder != "Library/Containers" {
            for url in children(of: folder) {
                guard let id = SafetyGuard.bundleID(in: url.lastPathComponent), !vendors.contains(vendor(id)),
                      (try? safety.validateOrphan(url, bundleID: id)) != nil else { continue }
                found[id, default: []].append(url)
            }
        }
        return found.compactMap { id, urls -> FoundItem? in
            let size = urls.reduce(Int64(0)) { $0 + Self.size(of: $1) }
            guard size >= 200_000 else { return nil }
            return FoundItem(url: urls[0], name: id, detail: plural(urls.count, "location", "locations", "emplacement", "emplacements"), size: size,
                             note: tr("Make sure you no longer use this app", "Vérifie que tu n'utilises plus cette app"), scope: .orphan(bundleID: id), parts: urls)
        }.sorted { $0.size > $1.size }
    }

    /// Contenu de la corbeille. Vide sans accès complet au disque.
    public func trashContents() -> [FoundItem] {
        list(home.appendingPathComponent(".Trash")).map {
            FoundItem(url: $0, size: Self.size(of: $0), date: FileInfo($0)?.modified, scope: .trashed)
        }.sorted { $0.size > $1.size }
    }
}
