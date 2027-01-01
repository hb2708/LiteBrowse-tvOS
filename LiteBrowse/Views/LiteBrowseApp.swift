import SwiftUI

@main
struct LiteBrowseApp: App {
    @StateObject private var store = BrowserStore()
    @StateObject private var phoneServer = PhoneRemoteServer()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(phoneServer)
                .preferredColorScheme(.dark)
                .onAppear {
                    phoneServer.attach(store: store)
                }
        }
    }
}
