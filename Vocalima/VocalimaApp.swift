import SwiftUI
import WidgetKit

@main
struct VocalimaApp: App {
    @StateObject private var store = WordStore()

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(store)
        }
    }
}

@MainActor
final class WordStore: ObservableObject {
    @Published private(set) var collection = WordCollection()
    @Published private(set) var widgetSettings = WidgetSettings()
    @Published var error: String?

    init() { reload() }

    func reload() {
        do {
            collection = try WordStorage.load()
            widgetSettings = try WidgetSettings.load()
        }
        catch { self.error = error.localizedDescription }
    }

    func updateWidgetSettings(_ settings: WidgetSettings) {
        do {
            try settings.save()
            widgetSettings = settings
            WidgetCenter.shared.reloadTimelines(ofKind: WordStorage.widgetKind)
        } catch { self.error = error.localizedDescription }
    }

    func save(_ word: Word) throws {
        var updated = collection
        try updated.upsert(word)
        try WordStorage.save(updated)
        collection = updated
        WidgetCenter.shared.reloadTimelines(ofKind: WordStorage.widgetKind)
    }

    func delete(ids: Set<UUID>) {
        var updated = collection
        updated.remove(ids: ids)
        do {
            try WordStorage.save(updated)
            collection = updated
            WidgetCenter.shared.reloadTimelines(ofKind: WordStorage.widgetKind)
        } catch { self.error = error.localizedDescription }
    }
}
