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
                .environment(\.interfaceLanguage, store.widgetSettings.language)
                .environment(\.layoutDirection, store.widgetSettings.language.isArabic ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: store.widgetSettings.language.rawValue))
        }
    }
}

@MainActor
final class WordStore: ObservableObject {
    @Published private(set) var collection = WordCollection()
    @Published private(set) var widgetSettings = WidgetSettings()
    @Published private(set) var learning = LearningState()
    @Published var error: String?
    // Set when the last question is finished, to celebrate once.
    @Published var finishedQuiz: UUID?

    private var widgetNeedsRefresh = false
    private var pendingWidgetRefresh: Task<Void, Never>?

    private var isUITesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--ui-testing")
        #else
        false
        #endif
    }
    init() {
        if isUITesting { collection = WordCollection(words: [.preview]); return }
        reload()
    }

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
        guard !isUITesting else { return }
        do {
            collection = try WordStorage.load()
            widgetSettings = try WidgetSettings.load()
            var progress = try LearningState.load()
            progress.reconcile(words: collection.words)
            learning = progress
        }
        catch { self.error = error.localizedDescription }
    }

    func updateWidgetSettings(_ settings: WidgetSettings) {
        if isUITesting { widgetSettings = settings; return }
        do {
            try settings.save()
            widgetSettings = settings
            requestWidgetRefresh()
        } catch { self.error = error.localizedDescription }
    }

    private func updateLearning(_ change: (inout LearningState) -> Void) {
        var updated = learning
        change(&updated)
        do { try updated.save(); learning = updated }
        catch { self.error = error.localizedDescription }
    }

    func setQuizCount(_ count: Int) { updateLearning { $0.quizCount = min(50, max(1, count)) } }
    func startQuiz(allowEarlyPractice: Bool = false) { updateLearning { $0.start(words: collection.words, allowEarlyPractice: allowEarlyPractice) } }
    func showQuizHint() { updateLearning { $0.session?.showHint() } }
    func chooseQuizAnswer(_ choice: String, word: Word) { updateLearning { $0.session?.choose(choice, word: word) } }
    func finishQuizQuestion(word: Word) {
        updateLearning { $0.finishQuestion(word: word, words: collection.words) }
        if let session = learning.session, session.isComplete { finishedQuiz = session.id }
    }

    func save(_ word: Word) throws {
        var updated = collection
        try updated.upsert(word)
        try WordStorage.save(updated)
        collection = updated
        // The edited word may be the current question.
        if learning.session != nil { updateLearning { $0.reconcile(words: updated.words) } }
        requestWidgetRefresh()
    }

    func delete(ids: Set<UUID>) {
        var updated = collection
        updated.remove(ids: ids)
        do {
            try WordStorage.save(updated)
            collection = updated
            updateLearning { $0.reconcile(words: updated.words) }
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
