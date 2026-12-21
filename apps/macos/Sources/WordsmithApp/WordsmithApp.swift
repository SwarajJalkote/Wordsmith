import SwiftUI
import WordsmithUI

@main
struct WordsmithApp: App {
    @StateObject private var coordinator: AppCoordinator

    init() {
        let instance = AppCoordinator.makeStub()
        instance.bootstrap()
        _coordinator = StateObject(wrappedValue: instance)
    }

    var body: some Scene {
        MenuBarExtra("Wordsmith", systemImage: "text.badge.checkmark") {
            MenuBarPopoverView(coordinator: coordinator)
        }
        .menuBarExtraStyle(.window)

        Window("Wordsmith Settings", id: "settings") {
            SettingsShellView(coordinator: coordinator)
        }
    }
}
