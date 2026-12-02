import SwiftUI

@main
struct SideInstallerApp: App {
    @State private var engine = Engine.shared
    @StateObject private var localizer = Localizer.shared

    var body: some Scene {
        WindowGroup {
            RecoveryView()
                .environment(engine)
                .environmentObject(localizer)
        }
    }
}
