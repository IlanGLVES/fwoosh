import Foundation

public struct SafetyError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Dernier contrôle avant chaque déplacement vers la corbeille.
/// Principe : tout est refusé sauf ce qui correspond exactement à une règle.
public struct SafetyGuard: Sendable {
    public let home: URL
    public let applicationFolders: [URL]
    /// Caches temporaires de l'utilisateur (/private/var/folders/…/C).
    public let userCacheFolder: URL?

    /// Emplacements réels de ce Mac.
    public init() {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let found = confstr(_CS_DARWIN_USER_CACHE_DIR, &buffer, buffer.count) > 0
        self.init(home: FileManager.default.homeDirectoryForCurrentUser,
                  userCacheFolder: found ? URL(fileURLWithPath: String(cString: buffer)) : nil)
    }

    public init(home: URL, applicationFolders: [URL]? = nil, userCacheFolder: URL? = nil) {
        self.userCacheFolder = userCacheFolder.flatMap(Self.real)
        let realHome = Self.real(home) ?? home
        self.home = realHome
        self.applicationFolders = applicationFolders
            ?? [URL(fileURLWithPath: "/Applications"), realHome.appendingPathComponent("Applications")]
    }

    /// Dossiers synchronisés : y supprimer un fichier le supprimerait aussi du cloud.
    public static func isCloudFolder(_ name: String) -> Bool {
        let n = name.lowercased()
        return ["mega", "dropbox", "creative cloud files", "onedrive", "google drive", "googledrive",
                "mon drive", "my drive", "nextcloud", "pcloud", "icloud drive", "box sync", "kdrive"]
            .contains { n.hasPrefix($0) }
    }

    /// Caches gérés par macOS : on n'y touche pas.
    public static func isSystemCache(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.hasPrefix("com.apple.") || n.hasPrefix(".") || [
            "geoservices", "passkit", "cloudkit", "familycircle", "familycircled", "askpermission",
            "gamekit", "animoji", "metadata", "apple", "sharedimagecache", "mobilesync", "knowledge",
        ].contains(n)
    }

    public static let libraryPackages: Set<String> = [
        "photoslibrary", "photolibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle",
        "theater", "aplibrary", "logicx", "band", "sparsebundle",
    ]

    /// Caches développeur acceptés, relatifs au dossier de départ.
    public static let developerCaches: [(path: String, title: String, recommended: Bool, note: String?)] = [
        (".npm/_cacache", tr("npm cache", "Cache npm"), true, nil),
        (".bun/install/cache", tr("Bun cache", "Cache Bun"), true, nil),
        (".gradle/caches", tr("Gradle cache", "Cache Gradle"), false, tr("Downloaded again on the next build", "Sera retéléchargé au prochain build")),
        (".cargo/registry/cache", tr("Cargo cache", "Cache Cargo"), false, tr("Downloaded again on the next build", "Sera retéléchargé au prochain build")),
        (".npm/_npx", tr("Temporary npx tools", "Outils npx temporaires"), true, nil),
        (".npm/_logs", tr("npm logs", "Journaux npm"), true, nil),
        ("Library/pnpm/store", tr("pnpm packages", "Paquets pnpm"), false, tr("Downloaded again on the next pnpm install", "Seront retéléchargés au prochain pnpm install")),
        (".pnpm-store", tr("pnpm packages (old)", "Paquets pnpm (ancien)"), false, tr("Downloaded again on the next pnpm install", "Seront retéléchargés au prochain pnpm install")),
        (".yarn/berry/cache", tr("Yarn cache", "Cache Yarn"), true, nil),
        (".cargo/registry/src", tr("Cargo sources", "Sources Cargo"), false, tr("Downloaded again on the next build", "Seront retéléchargées au prochain build")),
        (".m2/repository", tr("Maven packages", "Paquets Maven"), false, tr("Downloaded again on the next build", "Seront retéléchargés au prochain build")),
        ("Library/Developer/Xcode/DerivedData", tr("Xcode: build files", "Xcode : fichiers de compilation"), true, nil),
        ("Library/Developer/Xcode/iOS DeviceSupport", tr("Xcode: iPhone support files", "Xcode : support des iPhone"), false, tr("Recreated when you reconnect the iPhone", "Recréé en rebranchant l'iPhone")),
        ("Library/Developer/CoreSimulator/Caches", tr("iOS Simulator caches", "Caches du simulateur iOS"), true, nil),
    ]

    public static let leftoverFolders: [(path: String, title: String, personalData: Bool)] = [
        ("Library/Caches", "Cache", false),
        ("Library/Logs", tr("Logs", "Journaux"), false),
        ("Library/Preferences", tr("Preferences", "Préférences"), false),
        ("Library/Saved Application State", tr("Window state", "État des fenêtres"), false),
        ("Library/HTTPStorages", tr("Network data", "Données réseau"), false),
        ("Library/WebKit", tr("Web data", "Données web"), false),
        ("Library/LaunchAgents", tr("Launch at login", "Lancement automatique"), false),
        ("Library/Application Support", tr("App data", "Données de l'app"), true),
        ("Library/Containers", tr("App data", "Données de l'app"), true),
    ]

    /// Correspondance exacte uniquement : « com.google.Chrome » ne doit jamais emporter « com.google.Chrome.canary ».
    public static func leftoverNames(bundleID: String, appName: String) -> Set<String> {
        var names: Set<String> = []
        // Un identifiant sans point est trop générique pour être sûr.
        if bundleID.contains("."), !bundleID.lowercased().hasPrefix("com.apple.") {
            for suffix in ["", ".plist", ".savedState", ".binarycookies", ".ShipIt"] { names.insert(bundleID + suffix) }
        }
        if appName.count >= 3 { names.insert(appName) }
        return names
    }

    public func validate(_ url: URL, scope: TrashScope) throws {
        let path = url.path
        guard path.hasPrefix("/"), !url.pathComponents.contains("..") else { throw SafetyError(tr("Invalid path", "Chemin invalide")) }

        var info = stat()
        guard lstat(path, &info) == 0 else { throw SafetyError(tr("The item no longer exists", "L'élément n'existe plus")) }
        let type = info.st_mode & S_IFMT
        if scope == .trashed {
            guard Self.real(url.deletingLastPathComponent())?.path == home.appendingPathComponent(".Trash").path else {
                throw SafetyError(tr("This item is not in the Trash", "Cet élément n'est pas dans la corbeille"))
            }
            return
        }
        guard type != S_IFLNK else { throw SafetyError(tr("Symbolic link skipped for safety", "Lien symbolique ignoré par sécurité")) }
        let isDirectory = type == S_IFDIR
        let isFile = type == S_IFREG

        // Le dossier parent est résolu pour qu'un lien ne puisse pas faire sortir de la zone autorisée.
        guard let parent = Self.real(url.deletingLastPathComponent()) else { throw SafetyError(tr("Folder not found", "Dossier introuvable")) }
        let name = url.lastPathComponent
        let real = parent.appendingPathComponent(name)

        switch scope {
        case .cache:
            if let rel = relative(real, to: home),
               Self.developerCaches.contains(where: { $0.path == rel.joined(separator: "/") }) { return }
            let roots = ["Library/Caches", "Library/Logs"].map { home.appendingPathComponent($0).path }
            let allowed = !Self.isSystemCache(name) || Self.rebuildableAppleCaches.contains(name)
            guard roots.contains(parent.path) || parent.path == home.appendingPathComponent(".cache").path, allowed else {
                throw SafetyError(tr("Outside the allowed cache folders", "Hors des dossiers de cache autorisés"))
            }

        case .userFile:
            guard isFile else { throw SafetyError(tr("Not a regular file", "Ce n'est pas un fichier simple")) }
            try validateUserLocation(real)

        case .userItem:
            guard isFile || isDirectory else { throw SafetyError(tr("Unsupported file type", "Type de fichier non pris en charge")) }
            try validateUserItemLocation(real)
            if isDirectory { try validateFolderContents(real) }

        case .appCaches, .orphan, .trashed:
            throw SafetyError(tr("Unexpected check", "Contrôle inattendu")) // passe par targets(of:) ou plus haut

        case .nodeModules:
            guard isDirectory, name == "node_modules",
                  FileManager.default.fileExists(atPath: parent.appendingPathComponent("package.json").path) else {
                throw SafetyError(tr("Not a project's node_modules folder", "Ce n'est pas un dossier node_modules de projet"))
            }
            try validateUserLocation(real)

        case .application:
            guard isDirectory, real.pathExtension == "app" else { throw SafetyError(tr("Not an application", "Ce n'est pas une application")) }
            guard applicationFolders.contains(where: {
                guard let rel = relative(real, to: Self.real($0) ?? $0) else { return false }
                return rel.count == 1 || (rel.count == 2 && !rel[0].hasSuffix(".app"))
            }) else { throw SafetyError(tr("App outside the Applications folder", "Application hors du dossier Applications")) }
            guard let bundleID = Bundle(url: real)?.bundleIdentifier else { throw SafetyError(tr("App cannot be identified", "Application non identifiable")) }
            guard !bundleID.lowercased().hasPrefix("com.apple.") else { throw SafetyError(tr("Protected Apple app", "Application Apple protégée")) }

        case let .leftover(bundleID, appName):
            let roots = Self.leftoverFolders.map { home.appendingPathComponent($0.path).path }
            guard roots.contains(parent.path), !Self.isSystemCache(name),
                  Self.leftoverNames(bundleID: bundleID, appName: appName).contains(name) else {
                throw SafetyError(tr("Does not match this app", "Ne correspond pas à cette application"))
            }
        }
    }

    static let standardFolders: Set<String> = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public", "Sites"]

    /// Contrôle rapide du seul emplacement, pour savoir si l'explorateur peut proposer une case à cocher.
    public func canSelect(_ url: URL) -> Bool { (try? validateUserItemLocation(url)) != nil }

    private func validateUserItemLocation(_ url: URL) throws {
        try validateUserLocation(url)
        let rel = relative(url, to: home) ?? []
        guard rel.count > 1 || !(Self.standardFolders.union(["Library", "Applications"]).contains(rel[0])) else {
            throw SafetyError(tr("Protected main folder", "Dossier principal protégé"))
        }
        guard !rel.contains(where: Self.isCloudFolder) else { throw SafetyError(tr("Folder synced with a cloud service", "Dossier synchronisé avec un cloud")) }
    }

    /// Un dossier qui contient une photothèque ou un dossier cloud ne peut pas partir en bloc.
    private func validateFolderContents(_ url: URL) throws {
        guard let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsPackageDescendants]) else { return }
        while let child = autoreleasepool(invoking: { items.nextObject() as? URL }) {
            let name = child.lastPathComponent
            if Self.libraryPackages.contains(child.pathExtension.lowercased()) { throw SafetyError(tr("Contains a photo or media library: \(name)", "Contient une photothèque ou une bibliothèque : \(name)")) }
            if items.level <= 2, Self.isCloudFolder(name), FileInfo(child)?.isDirectory == true { throw SafetyError(tr("Contains a cloud folder: \(name)", "Contient un dossier cloud : \(name)")) }
        }
    }

    private func validateUserLocation(_ url: URL) throws {
        guard let rel = relative(url, to: home), let first = rel.first else {
            throw SafetyError(tr("Outside your home folder", "Hors de ton dossier personnel"))
        }
        guard rel.count == 1 || !["Library", "Applications"].contains(first) else { throw SafetyError(tr("Protected system folder", "Dossier système protégé")) }
        guard !rel.contains(where: { $0.hasPrefix(".") }) else { throw SafetyError(tr("Protected hidden file", "Fichier caché protégé")) }
        guard !rel.dropLast().contains(where: Self.isCloudFolder) else { throw SafetyError(tr("Folder synced with a cloud service", "Dossier synchronisé avec un cloud")) }
        guard !rel.contains(where: { Self.libraryPackages.contains(($0 as NSString).pathExtension.lowercased()) }) else {
            throw SafetyError(tr("Protected photo or media library", "Photothèque ou bibliothèque protégée"))
        }
    }

    func relative(_ url: URL, to root: URL) -> [String]? {
        let a = url.pathComponents, b = root.pathComponents
        guard a.count > b.count, Array(a.prefix(b.count)) == b else { return nil }
        return Array(a.dropFirst(b.count))
    }

    static func real(_ url: URL) -> URL? {
        guard let p = realpath(url.path, nil) else { return nil }
        defer { free(p) }
        return URL(fileURLWithPath: String(cString: p))
    }
}
