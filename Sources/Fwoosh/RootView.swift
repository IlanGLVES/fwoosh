import FwooshCore
import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Group {
                switch model.page {
                case .overview: OverviewView()
                case .explorer: ExplorerView()
                case .apps: AppsView()
                default: ItemsPage(page: model.page).id(model.page)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let report = model.report { ReportBar(report: report).padding([.horizontal, .bottom], 18) }
            }
        }
        .background(Theme.canvas)
        .ignoresSafeArea(edges: .top)
        .alert("Fwoosh", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") { model.message = nil }
        } message: { Text(model.message ?? "") }
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(Sounds.setting) private var sounds = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Fwoosh").font(Theme.display(17)).padding(.leading, 10).padding(.bottom, 16)
            ForEach(Page.allCases) { SidebarRow(page: $0) }
            Spacer()
            Button { sounds.toggle(); Sounds.scanDone.play() } label: {
                Label(sounds ? tr("Sounds on", "Bruitages activés") : tr("Sounds off", "Bruitages coupés"), systemImage: sounds ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    .frame(height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 8)
            .help(sounds ? tr("Turn sounds off", "Couper les bruitages") : tr("Turn sounds on", "Activer les bruitages"))
            VStack(alignment: .leading, spacing: 7) {
                Text(tr("\(formatSize(model.disk.free)) free", "\(formatSize(model.disk.free)) libres")).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                DiskBar(disk: model.disk, height: 6)
            }
            .padding(.horizontal, 10)
            .accessibilityElement(children: .combine)
        }
        .padding(.top, 54).padding(.bottom, 22).padding(.horizontal, 12)
        .frame(width: 256)
    }
}

struct SidebarRow: View {
    @EnvironmentObject var model: AppModel
    let page: Page
    @State private var hover = false

    var body: some View {
        let current = model.page == page
        Button { model.page = page } label: {
            HStack(spacing: 10) {
                Image(systemName: page.icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink)
                    .frame(width: 28, height: 28)
                    .background(page.color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(page.title).font(.system(size: 13, weight: current ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 4)
                if model.scanning.contains(page) {
                    ProgressView().controlSize(.mini)
                } else if model.scanned.contains(page) {
                    Text(formatSize(model.total(page))).font(.system(size: 11)).monospacedDigit()
                        .foregroundStyle(Theme.secondary).lineLimit(1).fixedSize()
                }
            }
            .padding(.horizontal, 8).frame(height: 42)
            .background(current ? Theme.surface : hover ? Theme.track.opacity(0.5) : .clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

struct DiskBar: View {
    let disk: Disk
    let height: CGFloat
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Theme.track)
                .overlay(alignment: .leading) {
                    Capsule().fill(disk.fraction > 0.9 ? Theme.alert : .primary).frame(width: g.size.width * disk.fraction)
                }
        }
        .frame(height: height)
    }
}

/// Résultat du dernier déplacement vers la corbeille.
struct ReportBar: View {
    @EnvironmentObject var model: AppModel
    let report: TrashReport
    @State private var showFailures = false

    var body: some View {
        let ok = !report.moved.isEmpty, restorable = report.canRestore
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: ok ? "checkmark" : "exclamationmark").font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.ink).frame(width: 32, height: 32)
                    .background(ok ? Page.cleanup.color : Page.large.color, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(!ok ? tr("Nothing was removed", "Rien n'a été retiré")
                         : restorable ? tr("\(formatSize(report.size)) moved to the Trash", "\(formatSize(report.size)) à la corbeille") : tr("\(formatSize(report.size)) deleted", "\(formatSize(report.size)) supprimés"))
                        .font(.system(size: 14, weight: .semibold))
                    if ok {
                        Text(restorable ? tr("Empty the Trash to free up the space.", "Vide la corbeille pour libérer la place.") : tr("Permanently deleted.", "Suppression définitive terminée.")).font(.system(size: 12)).opacity(0.75)
                    }
                }
                Spacer(minLength: 8)
                if !report.failures.isEmpty {
                    Button(plural(report.failures.count, "not removed", "not removed", "non retiré", "non retirés")) { showFailures.toggle() }
                        .buttonStyle(PillButton(fill: .white.opacity(0.14)))
                }
                if restorable {
                    Button(tr("Undo", "Annuler")) { model.undo() }.buttonStyle(PillButton(fill: .white.opacity(0.14))).disabled(model.isTrashing)
                    Button(tr("Open Trash", "Ouvrir la corbeille")) { model.openTrash() }
                        .buttonStyle(PillButton(fill: Page.cleanup.color, text: Theme.ink))
                }
                Button { model.report = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 28, height: 28).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tr("Close", "Fermer"))
            }
            if showFailures {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(report.failures) { failure in
                            Text(tr("\((failure.path as NSString).abbreviatingWithTildeInPath): \(failure.reason)", "\((failure.path as NSString).abbreviatingWithTildeInPath) : \(failure.reason)"))
                                .font(.system(size: 12)).textSelection(.enabled)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: 110)
            }
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(Theme.bar, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
