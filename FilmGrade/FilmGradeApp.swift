import SwiftUI

@main
struct FilmGradeApp: App {
    @StateObject private var store = ProfileStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}