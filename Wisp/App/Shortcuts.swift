import AppIntents
import Foundation

/// "Open in Wisp" for the Shortcuts app. Put it in a shortcut that shows in the Share menu, and any link can be sent here.
struct OpenInWisp: AppIntent {
    static let title: LocalizedStringResource = "Open in Wisp"
    static let description = IntentDescription("Opens a link in Wisp.")
    static let openAppWhenRun = true
    @Parameter(title: "Link") var link: URL
    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$link) in Wisp") }
    @MainActor func perform() async throws -> some IntentResult { Browser.shared.arrive(link); return .result() }
}

struct SearchWisp: AppIntent {
    static let title: LocalizedStringResource = "Search in Wisp"
    static let description = IntentDescription("Searches the web in Wisp.")
    static let openAppWhenRun = true
    @Parameter(title: "Words") var words: String
    static var parameterSummary: some ParameterSummary { Summary("Search for \(\.$words) in Wisp") }
    @MainActor func perform() async throws -> some IntentResult { Browser.shared.arrive(Address.parse(words) ?? Style.shared.engine.url(words)); return .result() }
}

struct WispShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenInWisp(), phrases: ["Open a link in \(.applicationName)"], shortTitle: "Open a Link", systemImageName: "link")
        AppShortcut(intent: SearchWisp(), phrases: ["Search in \(.applicationName)"], shortTitle: "Search", systemImageName: "magnifyingglass")
    }
}
