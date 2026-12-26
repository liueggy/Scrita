import SwiftUI

@main
struct ScritaApp: App {
    @State private var store = ScritaStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .preferredColorScheme(store.preferredColorScheme)
        }
    }
}
