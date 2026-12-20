import FwooshCore
import SwiftUI

/// Page commune à Nettoyage, Captures, Gros fichiers et Doublons.
struct ItemsPage: View {
    @EnvironmentObject var model: AppModel
    let page: Page
    @State private var expanded: Set<String> = []

    private var hasContent: Bool {
        model.scanned.contains(page) && !model.scanning.contains(page) && !model.items(page).isEmpty
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                PageHeader(page: page) { if hasContent { shortcuts } }
                if page == .cleanup && !model.fullAccess && !model.scanning.contains(page) { AccessBanner() }
                if page == .cleanup && !model.trashCan.isEmpty && !model.scanning.contains(page) { TrashCard() }
                if hasContent { content } else { PageState(page: page) }
            }
            .padding(.top, 44).padding([.horizontal, .bottom], 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasContent && !model.selected(page).isEmpty {
                SelectionBar(page: page).padding([.horizontal, .bottom], 18)
            }
        }
    }

    /// Sélections rapides propres à la page.
    @ViewBuilder private var shortcuts: some View {
        let style = PillButton(fill: Theme.ink, text: .white)
        switch page {
        case .screenshots:
            Button(tr("Select those over 30 days old", "Cocher celles de plus de 30 jours")) {
                let limit = Date().addingTimeInterval(-30 * 86_400)
                model.set(model.screenshots.filter { ($0.date ?? .now) < limit }, selected: true, page)
            }.buttonStyle(style)
        case .duplicates:
            Button(tr("Keep only the oldest", "Garder seulement les plus anciens")) { model.keepOldestDuplicates() }.buttonStyle(style)
        default: EmptyView()
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .cleanup:
            ForEach(model.categories) { category in categoryCard(category) }
        case .screenshots:
            ForEach(months, id: \.0) { month, items in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(month.formatted(.dateTime.month(.wide).year()).capitalized).font(.system(size: 17, weight: .bold))
                        Text(plural(items.count, "screenshot", "screenshots", "capture", "captures")).font(.system(size: 13)).foregroundStyle(Theme.secondary)
                        Spacer()
                        SelectAllButton(items: items, page: page)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 14)], spacing: 14) {
                        ForEach(items) { ScreenshotCell(item: $0) }
                    }
                }.padding(.top, 6)
            }
        case .duplicates:
            ForEach(model.duplicates) { group in
                Card {
                    HStack {
                        Text(tr("\(group.items.count) identical copies", "\(group.items.count) copies identiques")).font(.system(size: 14, weight: .bold))
                        Spacer()
                        Text(tr("\(formatSize(group.reclaimable)) to spare", "\(formatSize(group.reclaimable)) en trop")).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.ink).padding(.horizontal, 10).frame(height: 24)
                            .background(page.color, in: Capsule())
                    }.padding(.horizontal, 12).padding(.vertical, 8)
                    ForEach(group.items) { ItemRow(item: $0, page: page, largest: nil) }
                }
            }
        default:
            let items = model.items(page)
            let largest = items.map(\.size).max() ?? 1
            LazyVStack(spacing: 2) { ForEach(items) { ItemRow(item: $0, page: page, largest: largest) } }
                .padding(6).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func categoryCard(_ category: CleanupCategory) -> some View {
        let open = expanded.contains(category.id)
        let shown = open ? category.items : Array(category.items.prefix(5))
        let largest = category.items.map(\.size).max() ?? 1
        let checked = category.items.filter { model.isSelected($0, page) }.count
        return Card {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(category.title).font(.system(size: 17, weight: .bold))
                    Text(category.explanation).font(.system(size: 13)).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(formatSize(category.size)).font(.system(size: 17, weight: .bold)).monospacedDigit()
                    HStack(spacing: 10) {
                        Text(tr("\(checked) of \(category.items.count)", "\(checked) sur \(category.items.count)")).font(.system(size: 13)).monospacedDigit().foregroundStyle(Theme.secondary)
                        SelectAllButton(items: category.items, page: page)
                    }
                }.fixedSize()
            }.padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
            ForEach(shown) { ItemRow(item: $0, page: page, largest: largest) }
            if category.items.count > 5 {
                Button(open ? tr("Show less", "Réduire la liste") : category.items.count == 6 ? tr("Show 1 more", "Voir le dernier") : tr("Show \(category.items.count - 5) more", "Voir les \(category.items.count - 5) autres")) {
                    if open { expanded.remove(category.id) } else { expanded.insert(category.id) }
                }
                .buttonStyle(PillButton(fill: Theme.track, text: .primary)).padding(12)
            }
        }
    }

    private var months: [(Date, [FoundItem])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: model.screenshots) {
            calendar.dateInterval(of: .month, for: $0.date ?? .distantPast)?.start ?? .distantPast
        }
        return groups.sorted { $0.key > $1.key }.map { ($0.key, $0.value.reversed()) }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 2) { content }
            .padding(6).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct SelectAllButton: View {
    @EnvironmentObject var model: AppModel
    let items: [FoundItem]
    let page: Page
    var body: some View {
        let all = items.allSatisfy { model.isSelected($0, page) }
        Button { model.set(items, selected: !all, page) } label: {
            Text(all ? tr("Deselect all", "Tout décocher") : tr("Select all", "Tout cocher")).font(.system(size: 13, weight: .semibold)).underline().contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Apparaît dès qu'un élément est coché.
struct SelectionBar: View {
    @EnvironmentObject var model: AppModel
    let page: Page
    @State private var confirming = false

    var body: some View {
        let chosen = model.selected(page)
        let size = formatSize(chosen.reduce(0) { $0 + $1.size })
        let amount = plural(chosen.count, "item", "items", "élément", "éléments")
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(size).font(Theme.display(18))
                Text(plural(chosen.count, "item selected", "items selected", "élément coché", "éléments cochés")).font(.system(size: 12)).opacity(0.75)
            }
            Spacer()
            Button(tr("Deselect all", "Tout décocher")) { model.selection[page] = [] }.buttonStyle(PillButton(fill: .white.opacity(0.14)))
            EraseButton(onDark: true) { model.remove(page, by: .erase) }
            Button(model.isTrashing ? tr("Working…", "En cours…") : tr("Move to Trash", "Mettre à la corbeille")) { confirming = true }
                .buttonStyle(PillButton(fill: page.color, text: Theme.ink)).disabled(model.isTrashing)
        }
        .foregroundStyle(.white)
        .padding(.leading, 20).padding(.trailing, 14).padding(.vertical, 12)
        .background(Theme.bar, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .confirmationDialog(tr("Move \(amount) to the Trash?", "Mettre \(amount) à la corbeille ?"), isPresented: $confirming) {
            Button(tr("Move to Trash", "Mettre à la corbeille")) { model.remove(page, by: .trash) }
            Button(tr("Cancel", "Annuler"), role: .cancel) {}
        } message: {
            Text(tr("\(size) in total. You can get them back until the Trash is emptied.", "\(size) au total. Tu pourras les récupérer tant que la corbeille n'est pas vidée."))
        }
    }
}

struct ItemRow: View {
    @EnvironmentObject var model: AppModel
    let item: FoundItem
    let page: Page
    /// Plus gros élément de la liste ; nil pour masquer la barre (doublons de même taille).
    let largest: Int64?
    @State private var hover = false

    var body: some View {
        let selected = model.isSelected(item, page)
        let owner = ownerApp
        HStack(spacing: 10) {
            Toggle(isOn: Binding(get: { selected }, set: { _ in model.toggle(item, page) })) {
                HStack(spacing: 12) {
                    Group {
                        if let owner { Image(nsImage: NSWorkspace.shared.icon(forFile: owner.path)).resizable().scaledToFit() }
                        else if item.scope == .userFile {
                            Preview(url: item.url, side: 80, fill: true).frame(width: 40, height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        } else { Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().scaledToFit() }
                    }.frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(owner?.deletingPathExtension().lastPathComponent ?? item.name)
                            .font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Text(owner == nil || item.scope == .appCaches ? item.detail : item.url.lastPathComponent)
                            .font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1).truncationMode(.middle)
                        if let note = item.note { Text(note).font(.system(size: 12)).foregroundStyle(Theme.alert) }
                    }
                    Spacer(minLength: 12)
                    if let date = item.date {
                        Text(date, format: .dateTime.day().month(.abbreviated).year()).font(.system(size: 12))
                            .foregroundStyle(Theme.secondary).fixedSize()
                            .help(page == .large ? tr("Last used", "Dernière utilisation") : "Date")
                    }
                    if let largest { SizeMeter(size: item.size, max: largest, tint: page.color) }
                    else { Text(formatSize(item.size)).font(.system(size: 13, weight: .semibold)).monospacedDigit() }
                }
            }
            .toggleStyle(CheckStyle(tint: page.color))
            RevealButton(url: item.url)
        }
        .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 9)
        .background(selected ? page.color.opacity(0.2) : hover ? Theme.track.opacity(0.45) : .clear,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { hover = $0 }
    }

    /// « com.openai.chat » devient l'app correspondante, avec son icône, si elle est installée.
    private var ownerApp: URL? {
        guard item.scope == .cache || item.scope == .appCaches else { return nil }
        if item.name.contains(".") {
            let id = item.name.replacingOccurrences(of: ".ShipIt", with: "").replacingOccurrences(of: ".helper", with: "")
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        }
        let app = URL(fileURLWithPath: "/Applications/\(item.name == "Code" ? "Visual Studio Code" : item.name).app")
        return FileManager.default.fileExists(atPath: app.path) ? app : nil
    }
}

struct ScreenshotCell: View {
    @EnvironmentObject var model: AppModel
    let item: FoundItem
    @State private var hover = false

    var body: some View {
        let selected = model.isSelected(item, .screenshots)
        Button { model.toggle(item, .screenshots) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear.frame(height: 124)
                    .overlay { Preview(url: item.url, side: 260, fill: true) }
                    .background(Theme.track)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        CheckMark(on: selected, tint: Page.screenshots.color).opacity(selected || hover ? 1 : 0.75).padding(8)
                    }
                HStack {
                    if let date = item.date { Text(date, format: .dateTime.day().month(.abbreviated).hour().minute()) }
                    Spacer()
                    Text(formatSize(item.size)).fontWeight(.semibold).monospacedDigit()
                }.font(.system(size: 12)).lineLimit(1).padding(.horizontal, 4)
            }
            .padding(6).padding(.bottom, 4)
            .foregroundStyle(selected ? Theme.ink : Color.primary)
            .background(selected ? Page.screenshots.color : Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(item.name)
        .contextMenu {
            Button(tr("Open", "Ouvrir")) { NSWorkspace.shared.open(item.url) }
            Button(tr("Show in Finder", "Afficher dans le Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
        }
    }
}
