import SwiftUI
import TrapApp

/// LIGOWSKY. The whole app lives in the TrapApp package (ADR-017); this target only starts it.
@main
struct LIGOWSKYApp: App {
    var body: some Scene {
        WindowGroup {
            TrapAppRoot()
        }
    }
}
