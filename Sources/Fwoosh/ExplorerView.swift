import FwooshCore
import SwiftUI

/// Tout le disque, dossier par dossier. La surface de chaque tuile est exactement proportionnelle à sa taille.
struct ExplorerView: View {
    @EnvironmentObject var model: AppModel
    @State private var hovered: ObjectIdentifier?

    var body: some View {
        let ready = model.scanned.contains(.explorer) && !model.scanning.contains(.explorer)
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(page: .explorer) { if ready, let node = model.explorerNode { Breadcrumbs(node: node) } }
            if !model.fullAccess { AccessBanner() }
            if ready, let node = model.explorerNode {
                HStack(spacing: 14) {
                    list(node).frame(minWidth: 270, idealWidth: 330, maxWidth: 360)
                    Treemap(node: node, hovered: $hovered)
                }
                .id(node.id)
                .transition(.opacity)
            } else {
                PageState(page: .explorer)
                Spacer(minLength: 0)
            }
        }
        .animation(.easeOut(duration: 0.18), value: model.explorerNode?.id)
        .padding(.top, 44).padding([.horizontal, .bottom], 24)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if ready && !model.selected(.explorer).isEmpty { SelectionBar(page: .explorer).padding([.horizontal, .bottom], 18) }
        }
    }

    private func list(_ node: DiskNode) -> some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(node.children.prefix(300)) { child in
                    ExplorerRow(node: child, share: node.size > 0 ? Double(child.size) / Double(node.size) : 0, hovered: $hovered)
                }
                if node.children.isEmpty {
                    Text(tr("Nothing over 1 MB here.", "Rien de plus de 1 Mo ici.")).foregroundStyle(Theme.secondary).padding(30)
                }
            }.padding(6)
        }
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct Breadcrumbs: View {
    @EnvironmentObject var model: AppModel
    let node: DiskNode
    var body: some View {
        let trail = node.ancestors
        HStack(spacing: 6) {
            Button { if let up = node.parent { model.open(up) } } label: {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).frame(width: 34, height: 34)
                    .background(Theme.ink.opacity(0.12), in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain).disabled(node.parent == nil).opacity(node.parent == nil ? 0.35 : 1)
            .keyboardShortcut(.upArrow, modifiers: .command)
            .help(tr("Parent folder", "Dossier parent")).accessibilityLabel(tr("Parent folder", "Dossier parent"))
            if trail.count > 3 { Text("…").padding(.horizontal, 2) }
            ForEach(trail.suffix(3)) { step in
                Button { model.open(step) } label: {
                    Text(step.name).font(.system(size: 13, weight: step === node ? .bold : .medium))
                        .lineLimit(1).truncationMode(.middle).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if step !== node { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).opacity(0.6) }
            }
        }
    }
}

struct ExplorerRow: View {
    @EnvironmentObject var model: AppModel
    let node: DiskNode
    let share: Double
    @Binding var hovered: ObjectIdentifier?

    var body: some View {
        let picked = model.isPicked(node), opens = !node.children.isEmpty
        HStack(spacing: 10) {
            if model.canPick(node) {
                Button { model.togglePick(node) } label: { CheckMark(on: picked, tint: Page.explorer.color).contentShape(Circle()) }
                    .buttonStyle(.plain).accessibilityLabel(tr("Select \(node.name)", "Cocher \(node.name)")).accessibilityValue(picked ? tr("selected", "coché") : tr("not selected", "non coché"))
            } else {
                Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Theme.secondary.opacity(0.7)).frame(width: 22)
                    .help(tr("Protected: Fwoosh will not delete it", "Protégé : Fwoosh ne le supprimera pas"))
            }
            Button { if opens { model.open(node) } } label: {
                HStack(spacing: 10) {
                    Group {
                        if node.kind == .rest { Image(systemName: "internaldrive").font(.system(size: 16)) }
                        else { Image(nsImage: NSWorkspace.shared.icon(forFile: node.path)).resizable() }
                    }.frame(width: 26, height: 26)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(node.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 0)
                            Text(node.isLocked ? tr("Access denied", "Accès refusé") : formatSize(node.size)).font(.system(size: 12, weight: .semibold))
                                .monospacedDigit().foregroundStyle(node.isLocked ? Theme.secondary : .primary).fixedSize()
                        }
                        GeometryReader { g in
                            Capsule().fill(Theme.track).overlay(alignment: .leading) {
                                Capsule().fill(Page.explorer.color).frame(width: max(3, g.size.width * share))
                            }
                        }.frame(height: 4)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.secondary).opacity(opens ? 1 : 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(picked ? Page.explorer.color.opacity(0.22) : hovered == node.id ? Theme.track.opacity(0.55) : .clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovered = $0 ? node.id : (hovered == node.id ? nil : hovered) }
        .help(node.path)
        .contextMenu { if node.kind != .rest { Button(tr("Show in Finder", "Afficher dans le Finder")) { NSWorkspace.shared.activateFileViewerSelecting([node.url]) } } }
    }
}

struct Treemap: View {
    @EnvironmentObject var model: AppModel
    let node: DiskNode
    @Binding var hovered: ObjectIdentifier?

    var body: some View {
        GeometryReader { geo in
            // Au-delà de 1 % environ, une tuile serait illisible : le reste est regroupé.
            let floor = Double(node.size) * 0.004
            let shown = node.children.prefix(40).filter { Double($0.size) > floor }
            let other = max(0, node.size - shown.reduce(0) { $0 + $1.size })
            let hasOther = Double(other) > floor
            let frames = Self.squarify(shown.map { Double($0.size) } + (hasOther ? [Double(other)] : []), in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, child in
                    let f = frames[index].insetBy(dx: 2, dy: 2)
                    Button { if child.children.isEmpty { pick(child) } else { model.open(child) } } label: {
                        tile(child.name, child.size, f.size,
                             fill: child.kind == .folder ? Page.explorer.color : child.kind == .file ? Color(hex: 0xD3F1EE) : Color(hex: 0xC9CFC8),
                             active: hovered == child.id, picked: model.isPicked(child))
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(f.width, 1), height: max(f.height, 1)).offset(x: f.minX, y: f.minY)
                    .onHover { hovered = $0 ? child.id : (hovered == child.id ? nil : hovered) }
                    .help("\(child.name), \(formatSize(child.size))")
                    .accessibilityLabel("\(child.name), \(formatSize(child.size))")
                }
                if hasOther, let last = frames.last {
                    let f = last.insetBy(dx: 2, dy: 2)
                    tile(tr("Small items", "Petits éléments"), other, f.size, fill: Color(hex: 0xC9CFC8), active: false, picked: false)
                        .frame(width: max(f.width, 1), height: max(f.height, 1)).offset(x: f.minX, y: f.minY)
                }
            }
        }
        .padding(-2)
    }

    private func pick(_ child: DiskNode) { if model.canPick(child) { model.togglePick(child) } }

    private func tile(_ name: String, _ bytes: Int64, _ size: CGSize, fill: Color, active: Bool, picked: Bool) -> some View {
        let roomy = size.width > 62 && size.height > 40
        return VStack(alignment: .leading, spacing: 2) {
            if roomy {
                Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(size.height > 90 && name.contains(" ") ? 2 : 1).truncationMode(.middle)
                if size.height > 130 && size.width > 170 { Spacer(minLength: 0) }
                Text(formatSize(bytes)).font(size.height > 130 && size.width > 170 ? Theme.display(min(30, size.width / 8)) : .system(size: 12))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(roomy ? 10 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: min(14, min(size.width, size.height) / 4), style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: min(14, min(size.width, size.height) / 4), style: .continuous)
                .strokeBorder(picked ? Color.primary : active ? Color.primary.opacity(0.45) : .clear, lineWidth: picked ? 3 : 2)
        }
        .contentShape(Rectangle())
    }

    /// Algorithme « squarified treemap » : des tuiles aussi carrées que possible. `values` est décroissant, sauf le dernier.
    static func squarify(_ values: [Double], in rect: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else { return values.map { _ in .zero } }
        let areas = values.map { $0 / total * rect.width * rect.height }
        var result: [CGRect] = [], free = rect, start = 0
        while start < areas.count {
            let side = max(1, min(free.width, free.height))
            var end = start + 1, sum = areas[start]
            func worst(_ range: Range<Int>, _ sum: Double) -> Double {
                let thick = sum / side
                return range.map { max(thick / (areas[$0] / thick), (areas[$0] / thick) / thick) }.max() ?? .infinity
            }
            while end < areas.count, worst(start..<(end + 1), sum + areas[end]) <= worst(start..<end, sum) { sum += areas[end]; end += 1 }
            let thick = sum / side
            var offset = 0.0
            for i in start..<end {
                let length = areas[i] / thick
                result.append(free.width >= free.height
                    ? CGRect(x: free.minX, y: free.minY + offset, width: thick, height: length)
                    : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thick))
                offset += length
            }
            free = free.width >= free.height
                ? CGRect(x: free.minX + thick, y: free.minY, width: max(0, free.width - thick), height: free.height)
                : CGRect(x: free.minX, y: free.minY + thick, width: free.width, height: max(0, free.height - thick))
            start = end
        }
        return result
    }
}

/// Invite à donner l'accès complet au disque. Seul l'utilisateur peut l'accorder, dans Réglages Système.
struct AccessBanner: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                .frame(width: 34, height: 34).background(Page.screenshots.color, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("macOS is hiding some of your files", "macOS cache une partie de tes fichiers")).font(.system(size: 14, weight: .semibold))
                Text(tr("Turn on Fwoosh in “Full Disk Access”, then reopen it to include the Trash and App Store apps.", "Active Fwoosh dans « Accès complet au disque », puis rouvre l'app pour voir aussi la corbeille et les apps de l'App Store."))
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(tr("Open Settings", "Ouvrir les réglages")) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
            }.buttonStyle(PillButton(fill: Page.screenshots.color, text: Theme.ink))
        }
        .padding(14).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct TrashCard: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSImage(named: NSImage.trashFullName) ?? NSImage()).resizable().scaledToFit().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Trash", "Corbeille")).font(.system(size: 17, weight: .bold))
                Text(plural(model.trashCan.count, "item", "items", "élément", "éléments") + tr(". Emptying it is permanent.", ". La vider est définitif.")).font(.system(size: 13)).foregroundStyle(Theme.secondary)
            }
            Spacer()
            Text(formatSize(model.trashCan.reduce(0) { $0 + $1.size })).font(.system(size: 17, weight: .bold)).monospacedDigit()
            EraseButton(title: tr("Empty", "Vider"), onDark: false) { model.emptyTrash() }
        }
        .padding(16).background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
