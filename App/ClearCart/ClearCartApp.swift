import SwiftUI

@main
struct ClearCartApp: App {
    @StateObject private var analyzer = Analyzer()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(analyzer)
        }
    }
}
