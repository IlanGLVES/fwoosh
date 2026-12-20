import FwooshCore
import SwiftUI

struct OverviewView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("\(formatSize(model.disk.free)) free", "\(formatSize(model.disk.free)) libres")).font(Theme.display(38))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(tr("of \(formatSize(model.disk.total)). \(advice)", "sur \(formatSize(model.disk.total)). \(advice)")).font(.system(size: 14)).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 16)
                Button(tr("Explore disk", "Explorer le disque")) { model.page = .explorer; if !model.scanned.contains(.explorer) { model.scan(.explorer) } }
                    .buttonStyle(PillButton(fill: Page.explorer.color, text: Theme.ink))
                Button(model.scanning.isEmpty ? (model.scanned.isEmpty ? tr("Scan my Mac", "Analyser mon Mac") : tr("Scan again", "Relancer l'analyse")) : tr("Scanning…", "Analyse en cours…")) {
                    model.scanAll()
                }
                .buttonStyle(PillButton(fill: .primary, text: Theme.canvas))
                .disabled(!model.scanning.isEmpty || model.isTrashing)
            }
            DiskBar(disk: model.disk, height: 12).accessibilityHidden(true)
            DiskMap()
        }
        .padding(.top, 44).padding([.horizontal, .bottom], 24)
    }

    private var advice: String {
        if !model.scanning.isEmpty { return tr("Finding out where the space goes.", "Je regarde où part la place.") }
        if model.scanned.isEmpty { return tr("Run a scan to see where the space goes.", "Lance l'analyse pour voir où part la place.") }
        return tr("The bigger the tile, the more space it takes.", "Plus une tuile est grande, plus elle pèse.")
    }
}

/// Carte du disque : la surface de chaque tuile suit la place trouvée.
struct DiskMap: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var weights: [(Page, Double)] {
        // Racine carrée et minimum : les petites catégories restent lisibles.
        let raw = Page.scannable.map { ($0, model.scanned.contains($0) ? Double(model.total($0)).squareRoot() : 0) }
        let top = raw.map(\.1).max() ?? 0
        guard top > 0 else { return Page.scannable.map { ($0, 1) } }
        return raw.map { ($0.0, max($0.1, top * 0.3)) }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        GeometryReader { geo in
            let frames = Self.layout(weights, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Page.scannable) { page in
                    let f = (frames[page] ?? .zero).insetBy(dx: 5, dy: 5)
                    MapTile(page: page, size: f.size)
                        .frame(width: max(f.width, 1), height: max(f.height, 1))
                        .offset(x: f.minX, y: f.minY)
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.15), value: frames)
        }
        .padding(-5)
    }

    /// Coupe la liste en deux moitiés de poids proches, le long du plus grand côté, puis recommence.
    static func layout(_ items: [(Page, Double)], in rect: CGRect) -> [Page: CGRect] {
        guard items.count > 1 else { return items.first.map { [$0.0: rect] } ?? [:] }
        let total = items.reduce(0) { $0 + $1.1 }
        var best = 1, bestGap = Double.infinity, sum = 0.0
        for i in 1..<items.count {
            sum += items[i - 1].1
            if abs(sum - total / 2) < bestGap { bestGap = abs(sum - total / 2); best = i }
        }
        let share = items[..<best].reduce(0) { $0 + $1.1 } / total
        let (a, b) = rect.width > rect.height * 1.1
            ? rect.divided(atDistance: rect.width * share, from: .minXEdge)
            : rect.divided(atDistance: rect.height * share, from: .minYEdge)
        return layout(Array(items[..<best]), in: a).merging(layout(Array(items[best...]), in: b)) { x, _ in x }
    }
}

struct MapTile: View {
    @EnvironmentObject var model: AppModel
    let page: Page
    let size: CGSize
    @State private var hover = false

    var body: some View {
        let done = model.scanned.contains(page), busy = model.scanning.contains(page)
        Button { model.page = page } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(page.title).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 6)
                    if busy { ProgressView().controlSize(.small).environment(\.colorScheme, .light) }
                    else { Image(systemName: page.icon).font(.system(size: 15, weight: .semibold)) }
                }
                if done && !busy { content.padding(.top, 14) }
                Spacer(minLength: 0)
                if busy {
                    Text(model.progress[page] ?? "").font(.system(size: 13)).lineLimit(1)
                } else if done {
                    Text(formatSize(model.total(page)))
                        .font(Theme.display(min(48, max(20, size.width / 8.5))))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(model.countLabel(page)).font(.system(size: 13)).opacity(0.75)
                } else {
                    Text(page.summary).font(.system(size: 13)).opacity(0.75).lineLimit(3)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(page.color)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .brightness(hover ? 0.03 : 0)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain).onHover { hover = $0 }
    }

    /// Un avant-goût du contenu, seulement quand la tuile est assez grande.
    @ViewBuilder private var content: some View {
        if size.height > 210 && size.width > 230 {
            switch page {
            case .apps:
                let side: CGFloat = 52
                let columns = max(1, Int((size.width - 36 + 10) / (side + 10)))
                let rows = max(1, min(3, Int((size.height - 150) / (side + 10))))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 10), count: columns),
                          alignment: .leading, spacing: 10) {
                    ForEach(model.apps.prefix(columns * rows)) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: $0.url.path)).resizable().frame(width: side, height: side)
                    }
                }
            case .screenshots:
                HStack(spacing: 8) {
                    ForEach(model.screenshots.suffix(3)) { item in
                        Color.clear.frame(height: 64).overlay { Preview(url: item.url, fill: true) }
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            case .large:
                VStack(spacing: 6) { ForEach(model.large.prefix(3)) { line($0.name, $0.size) } }
            case .cleanup:
                VStack(spacing: 6) { ForEach(model.categories.prefix(3)) { line($0.title, $0.size) } }
            default: EmptyView()
            }
        }
    }

    private func line(_ name: String, _ bytes: Int64) -> some View {
        HStack {
            Text(name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 12)
            Text(formatSize(bytes)).monospacedDigit().fixedSize()
        }
        .font(.system(size: 13)).opacity(0.8)
    }
}
