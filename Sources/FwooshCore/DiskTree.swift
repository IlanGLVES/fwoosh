import Foundation

/// Un dossier ou un fichier de l'explorateur. Construit en arrière-plan, puis utilisé seulement par l'interface.
public final class DiskNode: Identifiable, @unchecked Sendable {
    public enum Kind: Sendable { case folder, file, rest }
    public let name: String
    public let kind: Kind
    public fileprivate(set) var size: Int64 = 0
    public fileprivate(set) var fileCount = 0
    /// Du plus gros au plus petit. Les fichiers de moins de 1 Mo sont seulement comptés dans `size`.
    public fileprivate(set) var children: [DiskNode] = []
    /// Vrai si macOS a refusé la lecture.
    public fileprivate(set) var isLocked = false
    public private(set) weak var parent: DiskNode?
    private let base: String?
    public var id: ObjectIdentifier { ObjectIdentifier(self) }
    public var path: String { base ?? ((parent?.path ?? "") + "/" + name) }
    public var url: URL { URL(fileURLWithPath: path) }
    public var ancestors: [DiskNode] { (parent?.ancestors ?? []) + [self] }

    init(_ name: String, _ kind: Kind, base: String? = nil) { self.name = name; self.kind = kind; self.base = base }

    fileprivate func adopt(_ nodes: [DiskNode]) {
        children = nodes.sorted { $0.size > $1.size }
        for child in nodes { child.parent = self; size += child.size; fileCount += child.fileCount }
    }

    public func find(_ target: String) -> DiskNode? {
        if base != nil || parent != nil, path == target { return self }
        for child in children where child.kind != .rest && (target == child.path || target.hasPrefix(child.path + "/")) {
            return child.find(target)
        }
        return nil
    }

    /// Retire l'élément et met à jour la taille des dossiers qui le contiennent.
    public func detach() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        var up: DiskNode? = parent
        while let node = up { node.size -= size; node.fileCount -= fileCount; up = node.parent }
        self.parent = nil
    }
}

/// Mesure tout le disque, en lecture seule.
public final class DiskExplorer: @unchecked Sendable {
    private let home: String
    private let fullAccess: Bool
    private let lock = NSLock()
    private var linked: Set<UInt64> = []
    private var cloned: Set<UInt64> = []
    /// Place comptée une seule fois grâce au repérage des copies APFS.
    public private(set) var sharedBytes: Int64 = 0
    private var bytes: Int64 = 0
    private var lastReport = Date.distantPast
    private var stopped = false
    private let progress: @Sendable (Int64) -> Void

    public init(home: URL, fullAccess: Bool, progress: @escaping @Sendable (Int64) -> Void) {
        self.home = home.path
        self.fullAccess = fullAccess
        self.progress = progress
    }

    public func stop() { lock.withLock { stopped = true } }

    /// `used` : place occupée selon macOS, pour montrer ce qui n'a pas pu être mesuré.
    public func scan(used: Int64?) -> DiskNode? {
        let root = DiskNode(tr("This Mac", "Ce Mac"), .folder, base: "/")
        var tops: [(String, String)] = [(tr("Home folder", "Dossier personnel"), home)]
        if used != nil {
            tops += [(tr("Shared folder", "Dossier partagé"), "/Users/Shared"), ("Applications", "/Applications"), (tr("Shared library", "Bibliothèque commune"), "/Library"), ("macOS", "/System"),
                     (tr("System files", "Fichiers système"), "/private"), (tr("Homebrew and tools", "Homebrew et outils"), "/opt"), (tr("Unix programs", "Programmes Unix"), "/usr")]
        }
        var nodes: [DiskNode] = []
        for (name, path) in tops {
            var info = stat()
            guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { continue }
            let node = DiskNode(name, .folder, base: path)
            read(node, path: path, device: info.st_dev, depth: 0)
            nodes.append(node)
        }
        if lock.withLock({ stopped }) { return nil }
        if let used {
            let rest = DiskNode(fullAccess ? tr("Reserved by macOS (startup, memory, snapshots)", "Réservé à macOS (démarrage, mémoire, instantanés)") : tr("Not measured: needs Full Disk Access", "Non mesuré, faute d'accès complet au disque"), .rest, base: "/")
            rest.size = used - nodes.reduce(0) { $0 + $1.size }
            if rest.size > 100_000_000 { nodes.append(rest) }
        }
        root.adopt(nodes)
        return root
    }

    /// Sans accès complet, ouvrir ces dossiers ferait apparaître des demandes de macOS en série.
    private func isSensitive(_ path: String, _ name: String) -> Bool {
        guard !fullAccess else { return false }
        if SafetyGuard.libraryPackages.contains((name as NSString).pathExtension.lowercased()) { return true }
        guard path.hasPrefix(home + "/") else { return false }
        return ["Music", ".Trash", "Library/Containers", "Library/Group Containers", "Library/Mail", "Library/Messages", "Library/Safari",
                "Library/Calendars", "Library/Reminders", "Library/Mobile Documents", "Library/CloudStorage", "Library/HomeKit",
                "Library/Application Support/AddressBook", "Library/Application Support/MobileSync", "Library/Application Support/CloudDocs"]
            .contains(String(path.dropFirst(home.count + 1)))
    }

    /// Identifiant du contenu si le fichier partage sa place avec une copie APFS (Dupliquer dans le Finder, pnpm…).
    private static func cloneID(_ folder: Int32, _ name: String) -> UInt64? {
        var attributes = attrlist()
        attributes.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        attributes.forkattr = attrgroup_t(ATTR_CMNEXT_CLONEID | ATTR_CMNEXT_EXT_FLAGS)
        // Réponse : longueur (4 octets), identifiant (8), indicateurs (8).
        var reply = [UInt8](repeating: 0, count: 32)
        guard getattrlistat(folder, name, &attributes, &reply, reply.count, UInt(FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED)) == 0 else { return nil }
        return reply.withUnsafeBytes { raw in
            guard raw.loadUnaligned(as: UInt32.self) >= 20 else { return nil }
            let id = raw.loadUnaligned(fromByteOffset: 4, as: UInt64.self)
            let flags = raw.loadUnaligned(fromByteOffset: 12, as: UInt64.self)
            return flags & UInt64(EF_MAY_SHARE_BLOCKS) != 0 && id != 0 ? id : nil
        }
    }

    private func read(_ node: DiskNode, path: String, device: dev_t, depth: Int) {
        guard !isSensitive(path, (path as NSString).lastPathComponent), let dir = opendir(path) else { node.isLocked = true; return }
        var folders: [(DiskNode, String)] = [], files: [DiskNode] = []
        var small: Int64 = 0, count = 0, total: Int64 = 0
        while let entry = readdir(dir) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) }
            }
            if name == "." || name == ".." { continue }
            var s = stat()
            guard fstatat(dirfd(dir), name, &s, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            if s.st_mode & S_IFMT == S_IFDIR {
                // Second chemin vers tout le disque : y entrer compterait chaque fichier deux fois.
                if path == "/System" && name == "Volumes" { continue }
                // Autre volume, ou dossier resté dans le cloud : l'ouvrir le téléchargerait.
                guard s.st_dev == device, s.st_flags & 0x4000_0000 == 0 else { continue }
                folders.append((DiskNode(name, .folder), path == "/" ? "/" + name : path + "/" + name))
            } else {
                if s.st_nlink > 1, !lock.withLock({ linked.insert(UInt64(s.st_ino)).inserted }) { continue }
                let size = Int64(s.st_blocks) * 512
                if size > 0, let id = Self.cloneID(dirfd(dir), name), !lock.withLock({ cloned.insert(id).inserted }) {
                    lock.withLock { sharedBytes += size }
                    continue
                }
                count += 1; total += size
                if size >= 1_000_000 {
                    let file = DiskNode(name, .file)
                    file.size = size; file.fileCount = 1
                    files.append(file)
                    count -= 1
                } else { small += size }
            }
        }
        closedir(dir)
        let halt = lock.withLock { () -> Bool in
            bytes += total
            if Date().timeIntervalSince(lastReport) > 0.15 { lastReport = .now; progress(bytes) }
            return stopped
        }
        if halt { return }
        if depth < 4 && folders.count > 1 {
            DispatchQueue.concurrentPerform(iterations: folders.count) { i in
                read(folders[i].0, path: folders[i].1, device: device, depth: depth + 1)
            }
        } else {
            for (child, childPath) in folders { read(child, path: childPath, device: device, depth: depth + 1) }
        }
        node.size = small
        node.fileCount = count
        node.adopt(folders.map(\.0).filter { $0.size > 0 || $0.isLocked } + files)
        // Le détail des petits dossiers n'apporte rien et prendrait de la mémoire.
        if node.size < 500_000 && depth > 2 { node.children = [] }
    }
}
