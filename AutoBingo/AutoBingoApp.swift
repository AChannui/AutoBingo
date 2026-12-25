import SwiftUI

@main
struct AutoBingoApp: App {
    @State private var store = DemoLaunch.pastGames == nil ? GameStore() : GameStore.preview

    var body: some Scene {
        WindowGroup {
                        HomeView()
                .environment(store)
        }
    }
}
