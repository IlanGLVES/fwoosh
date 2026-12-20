import FwooshCore
import SwiftUI

@main
struct FwooshApp: App {
    @StateObject private var model = AppModel()
    @AppStorage(Sounds.setting) private var sounds = true

    var body: some Scene {
        Window("Fwoosh", id: "main") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 940, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 740)
        .commands {
            CommandMenu(tr("Scan", "Analyse")) {
                Button(tr("Scan everything", "Tout analyser")) { model.page = .overview; model.scanAll() }.keyboardShortcut("r")
                Button(tr("Open Trash", "Ouvrir la corbeille")) { model.openTrash() }.keyboardShortcut("t", modifiers: [.command, .shift])
                Toggle(tr("Sound effects", "Bruitages"), isOn: $sounds)
                Divider()
                ForEach(Array(Page.allCases.enumerated()), id: \.element) { index, page in
                    Button(page.title) { model.page = page }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
        }
    }
}
