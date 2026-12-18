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

    private var widgetNeedsRefresh = false
    private var pendingWidgetRefresh: Task<Void, Never>?

    init() { reload() }

    private func requestWidgetRefresh() {
        widgetNeedsRefresh = true
        pendingWidgetRefresh?.cancel()
        // A custom colour picker emits many values. Reload once it settles.
        pendingWidgetRefresh = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) }
            catch { return }
            guard let self else { return }
            WidgetCenter.shared.reloadTimelines(ofKind: WordStorage.widgetKind)
            self.pendingWidgetRefresh = nil
        }
    }

    func refreshWidgetBeforeLeaving() {
        guard widgetNeedsRefresh else { return }
        pendingWidgetRefresh?.cancel()
        pendingWidgetRefresh = nil
        WidgetCenter.shared.reloadTimelines(ofKind: WordStorage.widgetKind)
        widgetNeedsRefresh = false
    }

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
            requestWidgetRefresh()
        } catch { self.error = error.localizedDescription }
    }

    func save(_ word: Word) throws {
        var updated = collection
        try updated.upsert(word)
        try WordStorage.save(updated)
        collection = updated
        requestWidgetRefresh()
    }

    func delete(ids: Set<UUID>) {
        var updated = collection
        updated.remove(ids: ids)
        do {
            try WordStorage.save(updated)
            collection = updated
            requestWidgetRefresh()
        } catch { self.error = error.localizedDescription }
    }
}
