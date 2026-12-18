import Foundation

struct Word: Codable, Identifiable, Equatable {
    var id = UUID()
    var english: String
    var arabic: String
    var example: String
    var partOfSpeech: String = ""
    var sourceURL: String = ""
    var licenseName: String = ""
    var licenseURL: String = ""
    var exampleIsGenerated: Bool? = nil

    static let preview = Word(
        english: "resilient", arabic: "قادر على التعافي وتجاوز الصعوبات",
        example: "She stayed resilient during a difficult year.", partOfSpeech: "adjective"
    )
}

struct WordCollection: Codable {
    var words: [Word] = []
    var anchor = Date()

    func dayOffset(for date: Date, calendar: Calendar = .current) -> Int {
        max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor),
                                     to: calendar.startOfDay(for: date)).day ?? 0)
    }

    func word(for date: Date, calendar: Calendar = .current) -> Word? {
        guard !words.isEmpty else { return nil }
        return words[dayOffset(for: date, calendar: calendar) % words.count]
    }

    // Rebase the rotation before changing the list, so adding a word does not
    // replace today's word or reorder the words that are already waiting.
    mutating func rebase(at date: Date, calendar: Calendar = .current) {
        if !words.isEmpty {
            let offset = dayOffset(for: date, calendar: calendar) % words.count
            words = Array(words[offset...]) + Array(words[..<offset])
        }
        anchor = calendar.startOfDay(for: date)
    }

    mutating func upsert(_ word: Word, at date: Date = Date()) throws {
        guard !words.contains(where: {
            $0.id != word.id && $0.english.caseInsensitiveCompare(word.english) == .orderedSame
        }) else { throw StorageError.duplicate }
        rebase(at: date)
        if let index = words.firstIndex(where: { $0.id == word.id }) {
            words[index] = word
        } else {
            words.append(word)
        }
    }

    mutating func remove(ids: Set<UUID>, at date: Date = Date()) {
        rebase(at: date)
        words.removeAll { ids.contains($0.id) }
    }
}

enum StorageError: LocalizedError {
    case appGroupUnavailable, duplicate

    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            return "Shared storage is unavailable. Enable the same App Group for both targets in Xcode, then reinstall the app."
        case .duplicate:
            return "This word is already in your list."
        }
    }
}

enum WordStorage {
    static let widgetKind = "VocalimaWidget"

    static func fileURL(named filename: String = "words.json") throws -> URL {
        guard let configured = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String else {
            throw StorageError.appGroupUnavailable
        }
        // AltStore writes the actual, account-specific groups into each signed
        // bundle's ALTAppGroups key, including the WidgetKit extension.
        let signedGroups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        let candidates = signedGroups.filter { $0 == configured || $0.hasPrefix(configured + ".") } + [configured]
        for group in candidates {
            if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return container.appendingPathComponent(filename)
            }
        }
        throw StorageError.appGroupUnavailable
    }

    static func load() throws -> WordCollection {
        let url = try fileURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return WordCollection() }
        return try JSONDecoder().decode(WordCollection.self, from: Data(contentsOf: url))
    }

    static func save(_ collection: WordCollection) throws {
        let data = try JSONEncoder().encode(collection)
        try data.write(to: fileURL(), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

struct WidgetSettings: Codable, Equatable {
    enum Size: String, Codable, CaseIterable {
        case medium, large
        var title: String { rawValue.capitalized }
    }
    var preferredSize: Size = .medium
    var backgroundHex = "#6250c9"

    static func load() throws -> WidgetSettings {
        let url = try WordStorage.fileURL(named: "widget-settings.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return WidgetSettings() }
        var settings = try JSONDecoder().decode(WidgetSettings.self, from: Data(contentsOf: url))
        if settings.backgroundHex.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) == nil {
            settings.backgroundHex = "#6250c9"
        }
        return settings
    }

    func save() throws {
        try JSONEncoder().encode(self).write(
            to: WordStorage.fileURL(named: "widget-settings.json"),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }
}


struct QuizSession {
    private(set) var wordID: UUID?
    private(set) var hintShown = false
    private(set) var answerShown = false

    mutating func showHint() { hintShown = true }
    mutating func showAnswer() { answerShown = true }

    mutating func reconcile(words: [Word]) {
        hintShown = false
        answerShown = false
        if !words.contains(where: { $0.id == wordID }) { next(words: words) }
    }

    mutating func next(words: [Word]) {
        let others = words.filter { $0.id != wordID }
        wordID = (others.isEmpty ? words : others).randomElement()?.id
        hintShown = false
        answerShown = false
    }
}
