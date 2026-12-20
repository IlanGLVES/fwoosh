import FwooshCore
import SwiftUI

struct AppsView: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    @State private var byDate = false
    @State private var target: InstalledApp?

    private var shown: [InstalledApp] {
        let list = search.isEmpty ? model.apps : model.apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
        return byDate ? list.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) } : list
    }
    private var hasContent: Bool { model.scanned.contains(.apps) && !model.scanning.contains(.apps) && !model.apps.isEmpty }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                PageHeader(page: .apps) {
                    if hasContent {
                        sortButton(tr("Heaviest", "Les plus lourdes"), active: !byDate) { byDate = false }
                        sortButton(tr("Least used", "Les moins utilisées"), active: byDate) { byDate = true }
                    }
                }
                if hasContent {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                        TextField(tr("Search apps", "Chercher une app"), text: $search).textFieldStyle(.plain).font(.system(size: 14))
                    }
                    .padding(.horizontal, 16).frame(height: 40).background(Theme.surface, in: Capsule())
                    if shown.isEmpty {
                        Text(tr("No app is called “\(search)”.", "Aucune app ne s'appelle « \(search) ».")).foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity).padding(40)
                    } else {
                        let largest = model.apps.map(\.size).max() ?? 1
                        LazyVStack(spacing: 2) { ForEach(shown) { app in AppRow(app: app, largest: largest) { target = app } } }
                            .padding(6).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                } else { PageState(page: .apps) }
            }
            .padding(.top, 44).padding([.horizontal, .bottom], 24)
        }
        .sheet(item: $target) { UninstallSheet(app: $0) }
    }

    private func sortButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButton(fill: active ? Theme.ink : Theme.ink.opacity(0.12), text: active ? .white : Theme.ink))
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct AppRow: View {
    @EnvironmentObject var model: AppModel
    let app: InstalledApp
    let largest: Int64
    let uninstall: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                Group {
                    if let date = app.lastUsed { Text(tr("Opened \(date.formatted(.relative(presentation: .named)))", "Ouverte \(date.formatted(.relative(presentation: .named)))")) }
                    else { Text(tr("Last opened: unknown", "Dernière ouverture inconnue")) }
                }.font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 12)
            SizeMeter(size: app.size, max: largest, tint: Page.apps.color)
            RevealButton(url: app.url)
            Button(tr("Uninstall", "Désinstaller"), action: uninstall)
                .buttonStyle(PillButton(fill: hover ? Page.apps.color : Theme.track, text: hover ? Theme.ink : .primary))
                .disabled(model.isTrashing)
                .accessibilityLabel(tr("Uninstall \(app.name)", "Désinstaller \(app.name)"))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(hover ? Theme.track.opacity(0.45) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { hover = $0 }
        .help(app.version.isEmpty ? app.bundleID : "Version \(app.version)")
    }
}

struct UninstallSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let app: InstalledApp
    @State private var leftovers: [FoundItem]?
    @State private var chosen: Set<String> = []

    var body: some View {
        let picked = (leftovers ?? []).filter { chosen.contains($0.id) }
        let running = model.isRunning(app)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Uninstall \(app.name)", "Désinstaller \(app.name)")).font(.system(size: 20, weight: .bold)).lineLimit(2)
                    Text(tr("Choose which files to remove along with the app.", "Choisis les fichiers à retirer avec l'app.")).font(.system(size: 13)).opacity(0.75)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink).padding(22).background(Page.apps.color)

            VStack(alignment: .leading, spacing: 16) {
                if let leftovers {
                    if leftovers.isEmpty {
                        Text(tr("This app left no other files.", "Cette app n'a laissé aucun autre fichier.")).foregroundStyle(Theme.secondary)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) { ForEach(leftovers) { row($0) } }
                        }.frame(maxHeight: 270).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    HStack(spacing: 10) { ProgressView().controlSize(.small); Text(tr("Looking for related files…", "Recherche des fichiers associés…")) }
                }
                if running {
                    Text(tr("\(app.name) is open. Quit it before uninstalling it.", "\(app.name) est ouverte. Quitte-la avant de la désinstaller."))
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.alert)
                }
                HStack(spacing: 10) {
                    Text(formatSize(app.size + picked.reduce(0) { $0 + $1.size })).font(Theme.display(18))
                    Spacer()
                    Button(tr("Cancel", "Annuler")) { dismiss() }.buttonStyle(PillButton(fill: Theme.track, text: .primary)).keyboardShortcut(.cancelAction)
                    EraseButton(onDark: false) { model.uninstall(app, leftovers: picked, by: .erase); dismiss() }
                        .disabled(leftovers == nil || running)
                    Button(tr("Move to Trash", "Mettre à la corbeille")) { model.uninstall(app, leftovers: picked, by: .trash); dismiss() }
                        .buttonStyle(PillButton(fill: Page.apps.color, text: Theme.ink)).disabled(leftovers == nil || running)
                }
            }.padding(22)
        }
        .frame(width: 620).background(Theme.surface)
        .task {
            let found = await model.leftovers(of: app)
            leftovers = found
            chosen = Set(found.filter(\.recommended).map(\.id))
        }
    }

    private func row(_ item: FoundItem) -> some View {
        let on = chosen.contains(item.id)
        return Toggle(isOn: Binding(get: { on }, set: { if $0 { chosen.insert(item.id) } else { chosen.remove(item.id) } })) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.system(size: 13, weight: .medium))
                    Text(item.detail).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1).truncationMode(.middle)
                    if let note = item.note { Text(note).font(.system(size: 12)).foregroundStyle(Theme.alert) }
                }
                Spacer()
                Text(formatSize(item.size)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
            }
        }
        .toggleStyle(CheckStyle(tint: Page.apps.color))
        .padding(10)
        .background(on ? Page.apps.color.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
