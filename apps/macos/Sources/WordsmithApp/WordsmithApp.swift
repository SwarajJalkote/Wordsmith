import SwiftUI
import WordsmithUI

@main
struct WordsmithApp: App {
    @StateObject private var coordinator: AppCoordinator
    private let daemon: LiveDaemonController

    init() {
        let transport = NativeWtwFFITransport()
        let ffiService = WtwFFIService(transport: transport)
        let instance = AppCoordinator(
            engineService: ffiService,
            configStore: ffiService,
            dictionaryStore: ffiService,
            telemetryStore: ffiService,
            permissionService: MacOSPermissionService(),
            localAIService: MacosLocalAIService()
        )
        instance.bootstrap()
        let liveDaemon = LiveDaemonController(coordinator: instance, ffiService: ffiService)
        liveDaemon.start()

        _coordinator = StateObject(wrappedValue: instance)
        self.daemon = liveDaemon
    }

    var body: some Scene {
        Window("Wordsmith Settings", id: "settings") {
            SettingsShellView(coordinator: coordinator)
        }
        .defaultSize(width: 1080, height: 720)

        Window("Wordsmith — Writing Overlay Preview", id: "writing-overlay") {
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

        MenuBarExtra("Wordsmith", systemImage: "text.badge.checkmark") {
            MenuBarPopoverView(coordinator: coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}
