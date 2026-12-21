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
        Window("Wordsmith — Writing Overlay", id: "writing-overlay") {
            WritingOverlayView(coordinator: coordinator)
                .onAppear {
                    if coordinator.overlayText.isEmpty {
                        coordinator.loadWritingOverlaySample()
                    }
                }
                .toolbar {
                    ToolbarItemGroup(placement: .automatic) {
                        Button("Toggle Inspector") {
                            coordinator.toggleInspectorDrawer()
                        }
                        Button("Reset Sample") {
                            coordinator.loadWritingOverlaySample()
                        }
                    }
                }
        }
        .defaultSize(width: 1200, height: 760)

        Window("Wordsmith Settings", id: "settings") {
            SettingsShellView(coordinator: coordinator)
        }

        MenuBarExtra("Wordsmith", systemImage: "text.badge.checkmark") {
            MenuBarPopoverView(coordinator: coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}
