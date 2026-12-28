import SwiftUI

@main
struct MotoApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
                .statusBarHidden(true)
                .ignoresSafeArea()
                .preferredColorScheme(.dark)
        }
    }
}
