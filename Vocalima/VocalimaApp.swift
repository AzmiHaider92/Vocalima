import SwiftUI
import WidgetKit
import AVFAudio

@main
struct VocalimaApp: App {
    @StateObject private var store = WordStore()
    @StateObject private var pronunciation = PronunciationPlayer()

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(store).environmentObject(pronunciation)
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


@MainActor
final class PronunciationPlayer: ObservableObject {
    // Retain one synthesizer for the entire app; temporary synthesizers stop
    // playing as soon as their owner disappears.
    private let synthesizer = AVSpeechSynthesizer()

    init() {
        // Let iOS manage interruptions and restore other audio after speech.
        synthesizer.usesApplicationAudioSession = false
    }

    func speak(_ word: String) throws {
        let text = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard let voice = AVSpeechSynthesisVoice(language: "en-US")
            ?? AVSpeechSynthesisVoice.speechVoices().first(where: { $0.language.hasPrefix("en-") }) else {
            throw PronunciationError.englishVoiceUnavailable
        }
        // Repeated taps restart the word rather than building a speech queue.
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.85
        synthesizer.speak(utterance)
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}

enum PronunciationError: LocalizedError {
    case englishVoiceUnavailable
    var errorDescription: String? {
        "An English voice is unavailable on this iPhone. Download an English voice in your iPhone’s accessibility speech settings and try again."
    }
}
