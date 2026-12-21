import SwiftUI
import WhatsTheWordUI

@main
struct WhatsTheWordApp: App {
    @StateObject private var coordinator: AppCoordinator

    init() {
        let instance = AppCoordinator.makeStub()
        instance.bootstrap()
        _coordinator = StateObject(wrappedValue: instance)
    }

    var body: some Scene {
        MenuBarExtra("What'sTheWord", systemImage: "text.badge.checkmark") {
            MenuBarPopoverView(coordinator: coordinator)
        }
        .menuBarExtraStyle(.window)

        Window("What'sTheWord Settings", id: "settings") {
            SettingsShellView(coordinator: coordinator)
        }
    }
}
