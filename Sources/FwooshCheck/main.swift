// Vérifications du moteur dans un faux dossier personnel. Aucune donnée réelle n'est touchée.
// `FwooshCheck scan` lance en plus une analyse en lecture seule du vrai Mac.
import Foundation
import FwooshCore

setvbuf(stdout, nil, _IOLBF, 0)
let fm = FileManager.default

if CommandLine.arguments.dropFirst().first == "scan" {
    let scanner = Scanner(safety: SafetyGuard())
    func timed<T>(_ name: String, _ body: () -> T) -> T {
        let start = Date(); let r = body()
        print(String(format: "\n== %@ (%.1f s)", name, Date().timeIntervalSince(start))); return r
    }
    let access = Scanner.hasFullDiskAccess()
    print("Accès complet au disque : \(access ? "oui" : "non")")
    let volume = try URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
    let used = Int64(volume.volumeTotalCapacity! - volume.volumeAvailableCapacity!)
    let explorer = DiskExplorer(home: scanner.home, fullAccess: access, progress: { _ in })
    if let tree = timed("Explorateur", { explorer.scan(used: used) }) {
        let measured = tree.children.filter { $0.kind != .rest }.reduce(Int64(0)) { $0 + $1.size }
        print("\(measured <= used ? "ok    " : "ÉCHEC ") mesuré \(formatSize(measured)) sur \(formatSize(used)) occupés ; copies APFS écartées : \(formatSize(explorer.sharedBytes))")
        for n in tree.children { print("   \(formatSize(n.size))  \(n.name)") }
        print("\(formatSize(tree.size)), \(tree.fileCount) fichiers")
        for n in (tree.children.first { $0.path == scanner.home.path }?.children ?? []).prefix(8) { print("   \(formatSize(n.size))  \(n.path)") }
    }
    for c in timed("Nettoyage", { scanner.cleanup(runningApps: [], fullAccess: access, progress: { _ in }) }) {
        print("\(c.title) : \(formatSize(c.size)), \(c.items.count) élément(s)")
        c.items.prefix(6).forEach { print("   \($0.recommended ? "[x]" : "[ ]") \(formatSize($0.size))  \($0.url.path)") }
    }
    let shots = timed("Captures") { scanner.screenshots(progress: { _ in }) }
    print("\(shots.count) captures, \(formatSize(shots.reduce(0) { $0 + $1.size }))")
    let large = timed("Gros fichiers") { scanner.largeFiles(progress: { _ in }) }
    print("\(large.count) fichiers, \(formatSize(large.reduce(0) { $0 + $1.size }))")
    large.prefix(12).forEach { print("   \(formatSize($0.size))  \($0.url.path)") }
    let dups = timed("Doublons") { scanner.duplicates(progress: { _ in }) }
    print("\(dups.count) groupes, \(formatSize(dups.reduce(0) { $0 + $1.reclaimable })) en trop")
    dups.prefix(5).forEach { g in print("   \(formatSize(g.reclaimable))"); g.items.forEach { print("      \($0.url.path)") } }
    let apps = timed("Applications") { scanner.applications(progress: { _ in }) }
    print("\(apps.count) apps, \(formatSize(apps.reduce(0) { $0 + $1.size }))")
    apps.prefix(8).forEach { print("   \(formatSize($0.size))  \($0.name)") }
    exit(0)
}

let home = fm.temporaryDirectory.appendingPathComponent("fwoosh-check-\(UUID().uuidString)")
let outside = fm.temporaryDirectory.appendingPathComponent("fwoosh-outside-\(UUID().uuidString)")
try fm.createDirectory(at: home, withIntermediateDirectories: true)
try fm.createDirectory(at: outside, withIntermediateDirectories: true)

var failed = 0, passed = 0
func check(_ label: String, _ ok: @autoclosure () throws -> Bool) rethrows {
    let ok = try ok()
    if ok { passed += 1 } else { failed += 1 }
    print("\(ok ? "ok    " : "ÉCHEC ") \(label)")
}
@discardableResult
func file(_ path: String, _ bytes: Int = 10, fill: UInt8 = 1, base: URL = home) throws -> URL {
    let url = base.appendingPathComponent(path)
    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(repeating: fill, count: bytes).write(to: url)
    return url
}
func app(_ path: String, id: String) throws {
    let info = home.appendingPathComponent(path + "/Contents/Info.plist")
    try fm.createDirectory(at: info.deletingLastPathComponent(), withIntermediateDirectories: true)
    try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id, "CFBundlePackageType": "APPL"],
                                       format: .xml, options: 0).write(to: info)
}
let safety = SafetyGuard(home: home, applicationFolders: [home.appendingPathComponent("Applications")])
func allows(_ path: String, _ scope: TrashScope) -> Bool {
    (try? safety.validate(path.hasPrefix("/") ? URL(fileURLWithPath: path) : home.appendingPathComponent(path), scope: scope)) != nil
}
func exists(_ path: String) -> Bool { fm.fileExists(atPath: home.appendingPathComponent(path).path) }

do {
    // Garde-fou
    for p in ["Library/Caches/com.demo.app/a", "Library/Caches/com.apple.Safari/a", "Library/Keychains/login.keychain-db",
              "Library/Mail/m", "Documents/lettre.txt", ".ssh/id_ed25519", ".env", "MEGA/photo.jpg", "Dropbox/x.txt",
              "Pictures/Photos.photoslibrary/originals/1.heic", "code/package.json", "code/node_modules/a/index.js",
              "vide/node_modules/a.js", "Library/Logs/Demo/a.log", ".npm/_cacache/x", ".npm/autre/x"] { try file(p) }
    try file("secret.txt", base: outside)
    try fm.createSymbolicLink(at: home.appendingPathComponent("Documents/lien"), withDestinationURL: outside)
    try fm.createSymbolicLink(at: home.appendingPathComponent("Library/Caches/lien"), withDestinationURL: outside)

    check("accepte un cache d'app", allows("Library/Caches/com.demo.app", .cache))
    check("accepte le cache npm", allows(".npm/_cacache", .cache))
    check("accepte un fichier personnel", allows("Documents/lettre.txt", .userFile))
    check("accepte node_modules d'un projet", allows("code/node_modules", .nodeModules))
    check("refuse un cache Apple", !allows("Library/Caches/com.apple.Safari", .cache))
    check("refuse ~/Library/Caches lui-même", !allows("Library/Caches", .cache))
    check("refuse un autre dossier npm", !allows(".npm/autre", .cache))
    check("refuse le dossier personnel", !allows("", .cache) && !allows("", .userFile) && !allows("", .nodeModules))
    check("refuse un dossier entier comme fichier", !allows("Documents", .userFile))
    check("refuse le trousseau", !allows("Library/Keychains/login.keychain-db", .userFile))
    check("refuse Mail", !allows("Library/Mail/m", .userFile) && !allows("Library/Mail", .cache))
    check("refuse les fichiers cachés", !allows(".ssh/id_ed25519", .userFile) && !allows(".env", .userFile))
    check("refuse la photothèque", !allows("Pictures/Photos.photoslibrary/originals/1.heic", .userFile))
    check("refuse les dossiers cloud", !allows("MEGA/photo.jpg", .userFile) && !allows("Dropbox/x.txt", .userFile))
    check("refuse un lien symbolique", !allows("Library/Caches/lien", .cache))
    check("refuse de sortir par un lien", !allows("Documents/lien/secret.txt", .userFile))
    check("refuse les chemins avec ..", !allows(home.path + "/Documents/../Library/Mail/m", .userFile))
    check("refuse les fichiers système", !allows("/etc/hosts", .userFile) && !allows("/System", .cache))
    check("refuse node_modules sans projet", !allows("vide/node_modules", .nodeModules))

    // Applications
    try app("Applications/Demo.app", id: "com.demo.app")
    try app("Applications/Pomme.app", id: "com.apple.demo")
    for p in ["Library/Preferences/com.demo.app.plist", "Library/Preferences/com.demo.app.canary.plist",
              "Library/Application Support/Demo/data", "Library/Application Support/Demon/data"] { try file(p) }
    let scanner = Scanner(safety: safety)
    let apps = scanner.applications(progress: { _ in })
    check("liste l'app tierce, pas l'app Apple", apps.map(\.name) == ["Demo"])
    let rest = scanner.leftovers(of: apps[0])
    let names = Set(rest.map { $0.url.lastPathComponent })
    check("trouve seulement les restes exacts", names == ["com.demo.app", "com.demo.app.plist", "Demo"])
    check("ne coche pas les données personnelles", rest.first { $0.url.path.hasSuffix("Application Support/Demo") }?.recommended == false)

    // Captures
    check("reconnaît les captures", Scanner.isScreenshot("Capture d’écran 2026-01-01 à 10.00.00.png")
          && Scanner.isScreenshot("Capture d'e\u{301}cran.png") && Scanner.isScreenshot("Screenshot 1.png"))
    check("ignore les autres images", !Scanner.isScreenshot("vacances.png") && !Scanner.isScreenshot("Capture d'écran.txt"))

    // Doublons
    let a = try file("Documents/a.bin", 300_000, fill: 7), b = try file("Downloads/b.bin", 300_000, fill: 7)
    try file("Downloads/c.bin", 300_000, fill: 8)
    var almost = Data(repeating: 7, count: 300_000); almost[299_999] = 9
    try almost.write(to: home.appendingPathComponent("Downloads/presque.bin"))
    try file("Documents/projet/package.json"); try file("Documents/projet/copie.bin", 300_000, fill: 7)
    try file("Documents/site/index.html"); try file("Documents/site/img/copie.bin", 300_000, fill: 7)
    try file("Documents/Adobe/copie.bin", 300_000, fill: 7)
    try fm.linkItem(at: a, to: home.appendingPathComponent("Documents/lien-physique.bin"))
    var groups = scanner.duplicates(progress: { _ in })
    check("un seul groupe, de deux copies", groups.count == 1 && groups.first?.items.count == 2)
    check("ignore un fichier presque identique", !groups.flatMap(\.items).contains { $0.name == "presque.bin" })
    check("ignore projets, sites web et médias Adobe", !groups.flatMap(\.items).contains { $0.name == "copie.bin" })

    let bin = home.appendingPathComponent(".Trash")
    try fm.createDirectory(at: bin, withIntermediateDirectories: true)
    let service = TrashService(safety: safety) { url in
        let t = bin.appendingPathComponent(UUID().uuidString); try fm.moveItem(at: url, to: t); return t
    }
    var r = service.trashDuplicates(groups, selected: Set(groups.flatMap(\.items).map(\.id)))
    check("refuse de jeter toutes les copies", r.moved.isEmpty && exists("Documents/a.bin") && exists("Downloads/b.bin"))
    let pick = groups[0].items.first { $0.name == "b.bin" }!
    r = service.trashDuplicates(groups, selected: [pick.id])
    check("jette une copie et garde l'autre", r.moved.count == 1 && !exists("Downloads/b.bin") && groups[0].items.count == 2)
    check("annuler remet le fichier", service.restore(r).isEmpty && exists("Downloads/b.bin"))
    groups = scanner.duplicates(progress: { _ in })
    let other = groups[0].items.first { $0.name != "b.bin" }!
    try Data(repeating: 1, count: 5).write(to: other.url)
    r = service.trashDuplicates(groups, selected: [pick.id])
    check("garde le fichier si l'autre copie a changé", r.moved.isEmpty && exists("Downloads/b.bin"))
    _ = b

    // Suppression définitive
    let gone = try file("Downloads/a-effacer.bin"), locked = try file("Downloads/verrouille.bin")
    try file("Library/Caches/com.efface.app/sous/dossier/x")
    func item(_ url: URL, _ scope: TrashScope = .userFile) -> FoundItem { FoundItem(url: url, size: 10, scope: scope) }
    let binBefore = try fm.contentsOfDirectory(atPath: bin.path).count
    r = service.trash([item(gone), item(home.appendingPathComponent("Library/Caches/com.efface.app"), .cache)], by: .erase)
    check("efface un fichier et un dossier entier", r.failures.isEmpty && !exists("Downloads/a-effacer.bin") && !exists("Library/Caches/com.efface.app"))
    try check("sans passer par la corbeille ni annulation possible", try fm.contentsOfDirectory(atPath: bin.path).count == binBefore
          && !r.canRestore && service.restore(r).isEmpty)
    r = service.trash([item(home.appendingPathComponent("Library/Keychains/login.keychain-db")), item(home.appendingPathComponent("MEGA/photo.jpg")),
                       item(home.appendingPathComponent("Documents/lien/secret.txt"))], by: .erase)
    check("le garde-fou s'applique aussi à l'effacement", r.moved.isEmpty && r.failures.count == 3
          && exists("Library/Keychains/login.keychain-db") && exists("MEGA/photo.jpg"))
    chflags(locked.path, UInt32(UF_IMMUTABLE))
    r = service.trash([item(locked)], by: .erase)
    check("un fichier verrouillé reste entier", r.moved.isEmpty && r.failures.count == 1 && exists("Downloads/verrouille.bin"))
    chflags(locked.path, 0)
    let d1 = try file("Documents/d1.bin", 200_000, fill: 3); try file("Downloads/d2.bin", 200_000, fill: 3)
    let pair = scanner.duplicates(progress: { _ in }).filter { $0.items.contains { $0.name == "d1.bin" } }
    r = service.trashDuplicates(pair, selected: Set(pair.flatMap(\.items).map(\.id)), by: .erase)
    check("refuse d'effacer toutes les copies", pair.count == 1 && r.moved.isEmpty && exists("Documents/d1.bin") && exists("Downloads/d2.bin"))
    r = service.trashDuplicates(pair, selected: [pair[0].items.first { $0.name == "d1.bin" }!.id], by: .erase)
    check("efface une copie et garde l'autre", r.moved.count == 1 && !exists("Documents/d1.bin") && exists("Downloads/d2.bin"))
    _ = d1

    // Désinstallation et annulation
    r = service.uninstall(apps[0], leftovers: rest.filter(\.recommended))
    check("désinstalle l'app et les restes cochés", r.failures.isEmpty && !exists("Applications/Demo.app")
          && !exists("Library/Preferences/com.demo.app.plist"))
    check("garde les données et l'app voisine", exists("Library/Application Support/Demo/data")
          && exists("Library/Preferences/com.demo.app.canary.plist"))
    try file("Library/Preferences/com.demo.app.plist", 3)
    let restoreFailures = service.restore(r)
    let recreated = try Data(contentsOf: home.appendingPathComponent("Library/Preferences/com.demo.app.plist"))
    check("annuler n'écrase jamais un fichier recréé", restoreFailures.count == 1 && exists("Applications/Demo.app")
          && recreated.count == 3)
    let broken = TrashService(safety: safety) { _ in throw SafetyError("refusé") }
    r = broken.uninstall(apps[0], leftovers: rest)
    check("si l'app résiste, ses données restent", r.moved.isEmpty && r.failures.count == 1)

    // Analyse en profondeur
    let support = "Library/Application Support/"
    for p in ["Discorde/Cache/Cache_Data/f1", "Discorde/Code Cache/js/a", "Discorde/Local Storage/session", "Discorde/Cookies",
              "Autre/Cache/mes-donnees.txt", "com.apple.truc/GPUCache/a", "MobileSync/GPUCache/a"] { try file(support + p, 150_000) }
    try file("Library/Containers/com.tiers.app/Data/Library/Caches/a", 150_000); try file("Library/Containers/com.tiers.app/Data/Documents/important.txt")
    try file("Library/Containers/com.apple.Notes/Data/Library/Caches/a", 150_000)
    let cacheDir = home.appendingPathComponent("var/C")
    for p in ["clang/a", "com.tiers.app/a", "com.apple.metal/a", "divers/a"] { try file("var/C/" + p, 150_000) }
    let deepSafety = SafetyGuard(home: home, applicationFolders: [home.appendingPathComponent("Applications")], userCacheFolder: cacheDir)
    let deep = TrashService(safety: deepSafety) { url in
        let t = bin.appendingPathComponent(UUID().uuidString); try fm.moveItem(at: url, to: t); return t
    }
    let found = Scanner(safety: deepSafety).cleanup(runningApps: [(bundleID: "com.x.y", name: "Rien")], fullAccess: true, progress: { _ in })
    func folders(in id: String) -> Set<String> { Set((found.first { $0.id == id }?.items ?? []).map { $0.url.lastPathComponent }) }
    check("caches internes : seulement les apps tierces au bon format", folders(in: "internals") == ["Discorde", "com.tiers.app"])
    check("caches temporaires : ni Apple ni dossier inconnu", folders(in: "temporary") == ["clang", "com.tiers.app"])
    let discord = found.first { $0.id == "internals" }!.items.first { $0.name == "Discorde" }!
    r = deep.trash([discord], by: .trash)
    check("vide le cache, garde session et cookies", r.failures.isEmpty && !exists(support + "Discorde/Cache/Cache_Data")
          && exists(support + "Discorde/Cache") && exists(support + "Discorde/Local Storage/session") && exists(support + "Discorde/Cookies"))
    check("annuler remet tout le cache", deep.restore(r).isEmpty && exists(support + "Discorde/Cache/Cache_Data/f1") && exists(support + "Discorde/Code Cache/js/a"))
    func forged(_ path: String) -> TrashReport {
        let u = home.appendingPathComponent(path)
        return deep.trash([FoundItem(url: u, size: 1, scope: .appCaches, parts: [u])], by: .erase)
    }
    check("refuse un faux dossier de cache", ["Documents", support + "Discorde", support + "Discorde/Local Storage", support + "Autre/Cache",
          "Library/Containers/com.tiers.app/Data/Documents", "Library/Containers/com.apple.Notes/Data/Library/Caches", "var/C/com.apple.metal", "var/C"]
          .allSatisfy { forged($0).moved.isEmpty } && exists("Library/Containers/com.tiers.app/Data/Documents/important.txt"))

    // Restes d'apps
    for p in ["org.disparue.outil/d", "com.demo.voisine/d", "PasUnIdentifiant/d", "com.apple.systeme/d"] { try file(support + p, 300_000) }
    try file("Library/Preferences/org.disparue.outil.plist")
    let lost = Scanner(safety: deepSafety).cleanup(runningApps: [], fullAccess: false, progress: { _ in }).first { $0.id == "orphans" }?.items ?? []
    check("restes : app disparue seulement, jamais cochée", lost.map(\.name) == ["org.disparue.outil"] && lost.allSatisfy { !$0.recommended })
    r = deep.trash(lost)
    check("retire tous les emplacements du reste", r.moved.count == 2 && !exists(support + "org.disparue.outil") && !exists("Library/Preferences/org.disparue.outil.plist"))

    // Corbeille
    try file(".Trash/vieux.txt"); try file(".Trash/dossier/b")
    let trashItems = scanner.trashContents()
    check("la corbeille ne peut qu'être vidée", service.trash(trashItems, by: .trash).moved.isEmpty && exists(".Trash/vieux.txt"))
    r = service.trash(trashItems + [item(home.appendingPathComponent("Documents/lettre.txt"), .trashed)], by: .erase)
    check("vide la corbeille et rien d'autre", !exists(".Trash/vieux.txt") && !exists(".Trash/dossier") && exists("Documents/lettre.txt") && r.failures.count == 1)

    // Explorateur
    try file("Documents/vacances/film.bin", 3_000_000); try file("Documents/vacances/note.txt")
    try file("Pictures/tout/Photos.photoslibrary/x"); try file("Documents/sync/Dropbox/x")
    check("explorateur : accepte un dossier personnel", allows("Documents/vacances", .userItem) && allows("Documents/lettre.txt", .userItem))
    check("explorateur : refuse les dossiers principaux", ["Documents", "Desktop", "Library", "Applications", "", ".ssh", "Library/Mail", "MEGA"]
          .allSatisfy { !allows($0, .userItem) } && !allows("/Applications", .userItem) && !allows("/System", .userItem))
    check("explorateur : refuse un dossier avec photothèque ou cloud", !allows("Pictures/tout", .userItem) && !allows("Documents/sync", .userItem))
    let tree = DiskExplorer(home: safety.home, fullAccess: true, progress: { _ in }).scan(used: nil)!
    let trip = tree.find(safety.home.path + "/Documents/vacances")
    let before = tree.size
    check("explorateur : taille juste", trip.map { $0.size == Scanner.size(of: $0.url) && $0.children.map(\.name) == ["film.bin"] } ?? false)
    trip?.detach()
    check("explorateur : retirer met à jour le total", tree.size == before - (trip?.size ?? 0) && tree.find(safety.home.path + "/Documents/vacances") == nil)

    // Copies APFS : la place partagée ne compte qu'une fois
    try file("Documents/clones/original.bin", 4_000_000)
    let source = home.appendingPathComponent("Documents/clones/original.bin")
    let one = DiskExplorer(home: safety.home, fullAccess: true, progress: { _ in }).scan(used: nil)!.size
    check("explorateur : copie APFS créée", clonefile(source.path, home.appendingPathComponent("Documents/clones/copie.bin").path, 0) == 0)
    let two = DiskExplorer(home: safety.home, fullAccess: true, progress: { _ in }).scan(used: nil)!.size
    check("explorateur : une copie APFS ne compte pas deux fois", one == two)
    try file("Documents/clones/autre.bin", 4_000_000)
    let three = DiskExplorer(home: safety.home, fullAccess: true, progress: { _ in }).scan(used: nil)!.size
    check("explorateur : un vrai deuxième fichier compte", three - two >= 4_000_000)

    // Nettoyage
    let cleanup = scanner.cleanup(runningApps: [(bundleID: "com.demo.app", name: "Demo")], progress: { _ in })
    let caches = cleanup.first { $0.id == "caches" }?.items ?? []
    check("ne coche pas le cache d'une app ouverte", caches.first { $0.name == "com.demo.app" }?.recommended == false)
    check("ne coche pas les journaux d'une app ouverte",
          cleanup.first { $0.id == "logs" }?.items.first { $0.name == "Demo" }?.recommended == false)
    check("ne propose aucun cache Apple", !caches.contains { $0.name.hasPrefix("com.apple") })
    check("ignore un projet récent", !cleanup.contains { $0.id == "modules" })
    check("le fichier extérieur est intact", fm.fileExists(atPath: outside.appendingPathComponent("secret.txt").path))
}
try? fm.removeItem(at: home)
try? fm.removeItem(at: outside)
print("\n\(passed) réussies, \(failed) en échec")
exit(failed == 0 ? 0 : 1)
