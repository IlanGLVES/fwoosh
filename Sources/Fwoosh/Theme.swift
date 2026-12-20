import AppKit
import FwooshCore
import QuickLookThumbnailing
import SwiftUI

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) {
            NSColor(hex: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Theme {
    static let ink = Color(hex: 0x15171A)
    static let canvas = Color.adaptive(0xF1F3EF, 0x15171A)
    static let surface = Color.adaptive(0xFFFFFF, 0x202327)
    static let track = Color.adaptive(0xDDE1DA, 0x31363C)
    static let secondary = Color.adaptive(0x5A605A, 0xA6ADB3)
    static let alert = Color.adaptive(0xD9431E, 0xFF7B54)
    /// Barres posées par-dessus le contenu.
    static let bar = Color.adaptive(0x15171A, 0x34393F)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.expanded) }
}


struct PillButton: ButtonStyle {
    var fill: Color = Theme.ink
    var text: Color = .white
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(text)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 16).frame(height: 34)
            .background(fill, in: Capsule())
            .brightness(configuration.isPressed ? -0.08 : hover ? 0.05 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Capsule())
            .onHover { hover = $0 && enabled }
    }
}

/// Suppression sans corbeille. macOS demande Touch ID ou le mot de passe juste après le clic.
struct EraseButton: View {
    @EnvironmentObject var model: AppModel
    var title = tr("Delete", "Supprimer")
    let onDark: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) { Label(title, systemImage: "touchid") }
            .buttonStyle(PillButton(fill: onDark ? .white.opacity(0.14) : Theme.track,
                                    text: onDark ? Color(hex: 0xFFB59C) : Theme.alert))
            .disabled(model.isTrashing)
            .help(tr("Delete permanently, without going through the Trash. Touch ID or your password will be required.", "Supprimer définitivement, sans passer par la corbeille. Touch ID ou ton mot de passe sera demandé."))
            .accessibilityLabel(tr("\(title) permanently", "\(title) définitivement"))
    }
}

/// Rond à cocher ; toute la ligne est cliquable et reste une case à cocher pour VoiceOver.
struct CheckStyle: ToggleStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            CheckMark(on: configuration.isOn, tint: tint)
            configuration.label
        }
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? tr("selected", "coché") : tr("not selected", "non coché"))
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

struct CheckMark: View {
    let on: Bool
    let tint: Color
    var body: some View {
        ZStack {
            Circle().fill(on ? tint : Theme.surface)
            Circle().strokeBorder(on ? Theme.ink.opacity(0.25) : Theme.secondary.opacity(0.6), lineWidth: 1.5)
            if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.ink) }
        }
        .frame(width: 22, height: 22)
    }
}

/// Taille et barre comparée au plus gros élément de la liste.
struct SizeMeter: View {
    let size: Int64
    let max: Int64
    let tint: Color
    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Text(formatSize(size)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
            Capsule().fill(Theme.track).frame(width: 92, height: 5)
                .overlay(alignment: .trailing) {
                    Capsule().fill(tint).frame(width: Swift.max(5, 92 * CGFloat(size) / CGFloat(Swift.max(max, 1))))
                }
        }
        .frame(width: 92, alignment: .trailing)
    }
}

struct RevealButton: View {
    let url: URL
    @State private var hover = false
    var body: some View {
        Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
            Image(systemName: "folder").font(.system(size: 13, weight: .medium))
                .foregroundStyle(hover ? Color.primary : Theme.secondary)
                .frame(width: 30, height: 30)
                .background(hover ? Theme.track : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .help(tr("Show in Finder", "Afficher dans le Finder")).accessibilityLabel(tr("Show in Finder", "Afficher dans le Finder"))
    }
}

/// Aperçu du fichier, ou son icône si aucun aperçu n'existe.
struct Preview: View {
    let url: URL
    var side: CGFloat = 220
    var fill = false
    @Environment(\.displayScale) private var scale
    @State private var image: NSImage?
    private static let cache = NSCache<NSString, NSImage>()

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().scaledToFit()
                    .frame(maxWidth: 48, maxHeight: 48)
            }
        }
        .task(id: url) {
            let key = "\(url.path)#\(Int(side))" as NSString
            if let hit = Self.cache.object(forKey: key) { image = hit; return }
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                       scale: scale, representationTypes: .thumbnail)
            guard let made = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage else { return }
            Self.cache.setObject(made, forKey: key)
            image = made
        }
    }
}

/// Bandeau coloré en haut de chaque page, dans la couleur de sa tuile.
struct PageHeader<Accessory: View>: View {
    @EnvironmentObject var model: AppModel
    let page: Page
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(page.title).font(Theme.display(26))
                    Text(page.summary).font(.system(size: 13)).opacity(0.75)
                }
                Spacer(minLength: 16)
                if model.scanned.contains(page) && !model.scanning.contains(page) {
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(formatSize(model.total(page))).font(Theme.display(26))
                        Text(model.countLabel(page)).font(.system(size: 13)).opacity(0.75)
                    }
                }
            }
            if model.scanned.contains(page) && !model.scanning.contains(page) {
                HStack(spacing: 10) {
                    accessory
                    Spacer(minLength: 0)
                    Button(tr("Scan again", "Relancer l'analyse")) { model.scan(page) }
                        .buttonStyle(PillButton(fill: Theme.ink.opacity(0.12), text: Theme.ink)).disabled(model.isTrashing)
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(page.color, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// États communs aux pages : à analyser, en cours, vide.
struct PageState: View {
    @EnvironmentObject var model: AppModel
    let page: Page

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: model.scanned.contains(page) ? "checkmark" : page.icon)
                .font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.ink)
                .frame(width: 78, height: 78)
                .background(page.color, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            if model.scanning.contains(page) {
                Text(tr("Scanning", "Analyse en cours")).font(Theme.display(18))
                Text(model.progress[page] ?? "").foregroundStyle(Theme.secondary).lineLimit(1)
                ProgressView().progressViewStyle(.linear).tint(page.color).frame(width: 220)
                Button(tr("Stop", "Arrêter")) { model.cancel(page) }
                    .buttonStyle(PillButton(fill: Theme.track, text: .primary))
            } else if model.scanned.contains(page) {
                Text(tr("All tidy here", "Tout est en ordre ici")).font(Theme.display(18))
                Text(tr("The scan found nothing to sort out.", "L'analyse n'a rien trouvé à trier.")).foregroundStyle(Theme.secondary)
            } else {
                Text(tr("Not scanned yet", "Pas encore analysé")).font(Theme.display(18))
                Text(tr("Scanning looks at your files without changing anything.", "L'analyse regarde tes fichiers sans rien modifier.")).foregroundStyle(Theme.secondary)
                Button(tr("Scan", "Analyser")) { model.scan(page) }.buttonStyle(PillButton(fill: page.color, text: Theme.ink))
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 70)
    }
}
