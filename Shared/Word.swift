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


enum ReviewRating: String, Codable, CaseIterable {
    case forgot, hard, easy
    var title: String { rawValue.capitalized }
    var remembered: Bool { self != .forgot }
}

struct WordReview: Codable, Equatable {
    var due: Date
    var intervalDays: Int
    var rating: ReviewRating
    var reviewCount: Int

    static func scheduled(after previous: WordReview?, rating: ReviewRating, at now: Date,
                          calendar: Calendar = .current) -> WordReview {
        let oldInterval = min(365, max(0, previous?.intervalDays ?? 0))
        let days: Int
        switch rating {
        case .forgot: days = 0
        case .hard: days = min(365, max(1, Int(ceil(Double(oldInterval) * 1.2))))
        case .easy: days = min(365, max(3, Int(ceil(Double(oldInterval) * 2.5))))
        }
        let due = days == 0 ? now.addingTimeInterval(600)
            : (calendar.date(byAdding: .day, value: days, to: now) ?? now.addingTimeInterval(Double(days) * 86400))
        return WordReview(due: due, intervalDays: days, rating: rating, reviewCount: (previous?.reviewCount ?? 0) + 1)
    }

    var intervalLabel: String { intervalDays == 0 ? "10 min" : "\(intervalDays) \(intervalDays == 1 ? "day" : "days")" }
}

struct QuizResult: Codable, Equatable {
    let wordID: UUID
    let english: String
    let rating: ReviewRating
}

struct QuizSession: Codable, Equatable {
    var id = UUID()
    private(set) var wordIDs: [UUID]
    private(set) var results: [QuizResult] = []
    private(set) var hintShown = false
    private(set) var answerShown = false

    var wordID: UUID? { results.count < wordIDs.count ? wordIDs[results.count] : nil }
    var isComplete: Bool { !wordIDs.isEmpty && results.count == wordIDs.count }
    var remembered: Int { results.filter { $0.rating.remembered }.count }
    var score: Int { results.isEmpty ? 0 : Int((Double(remembered) / Double(results.count) * 100).rounded()) }
    func count(_ rating: ReviewRating) -> Int { results.filter { $0.rating == rating }.count }
    mutating func showHint() { if wordID != nil { hintShown = true } }
    mutating func showAnswer() { if wordID != nil { answerShown = true } }

    @discardableResult
    mutating func rate(_ rating: ReviewRating, word: Word) -> Bool {
        guard answerShown, wordID == word.id, !isComplete else { return false }
        results.append(QuizResult(wordID: word.id, english: word.english, rating: rating))
        hintShown = false
        answerShown = false
        return true
    }

    mutating func reconcile(words: [Word]) {
        let previousID = wordID
        let available = Set(words.map(\.id))
        let answered = Set(results.map(\.wordID))
        wordIDs.removeAll { !available.contains($0) && !answered.contains($0) }
        if previousID != wordID { hintShown = false; answerShown = false }
    }
}

struct StudyStreak: Codable, Equatable {
    var count = 0
    var lastStudyDate: Date?

    func activeCount(at now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let lastStudyDate,
              let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastStudyDate),
                                                to: calendar.startOfDay(for: now)).day,
              gap == 0 || gap == 1 else { return 0 }
        return max(0, count)
    }

    mutating func recordCompletion(at now: Date, calendar: Calendar = .current) {
        if let lastStudyDate {
            let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastStudyDate),
                                               to: calendar.startOfDay(for: now)).day ?? 0
            // Multiple quizzes on one day count once. Ignore a clock rollback.
            guard gap > 0 else { return }
            count = gap == 1 ? max(0, count) + 1 : 1
        } else { count = 1 }
        lastStudyDate = now
    }
}

struct GardenProgress: Codable, Equatable {
    var totalReviews = 0
    static let milestones = [0, 5, 15, 30, 60, 100]

    static func goal(for tree: Int) -> Int { 100 + 50 * (max(1, tree) - 1) }
    static func end(of tree: Int) -> Int { let n = max(0, tree); return 25 * n * (n + 3) }
    static func start(of tree: Int) -> Int { end(of: max(1, tree) - 1) }
    static func stages(for tree: Int) -> [Int] {
        let goal = goal(for: tree)
        return milestones.map { Int(ceil(Double($0) * Double(goal) / 100)) }
    }
    var completedTrees: Int {
        let total = max(0, totalReviews)
        var n = max(0, Int((sqrt(9 + Double(total) * 4 / 25) - 3) / 2))
        while Self.end(of: n + 1) <= total { n += 1 }
        while n > 0 && Self.end(of: n) > total { n -= 1 }
        return n
    }
    var treeNumber: Int {
        let completed = completedTrees
        return completed > 0 && Self.end(of: completed) == totalReviews ? completed : completed + 1
    }
    var treeGoal: Int { Self.goal(for: treeNumber) }
    var treeReviews: Int { max(0, totalReviews - Self.start(of: treeNumber)) }
    var isTreeComplete: Bool { treeReviews >= treeGoal }
    var stage: Int { Self.stages(for: treeNumber).lastIndex(where: { treeReviews >= $0 }) ?? 0 }
    var title: String { ["Seedling", "Taking root", "Growing strong", "In bloom", "First fruit", "Flourishing"][stage] }
    var nextMilestone: Int {
        Self.stages(for: treeNumber).first(where: { $0 > treeReviews }).map { Self.start(of: treeNumber) + $0 } ?? (totalReviews + 1)
    }
    var fraction: Double { min(1, Double(treeReviews) / Double(treeGoal)) }
}

struct LearningState: Codable, Equatable {
    var quizCount = 10
    var reviews: [String: WordReview] = [:]
    var session: QuizSession?
    // Optional so existing learning-state files decode without losing progress.
    var streak: StudyStreak?
    var garden: GardenProgress?

    var currentGarden: GardenProgress {
        garden ?? GardenProgress(totalReviews: reviews.values.reduce(0) { $0 + max(0, $1.reviewCount) })
    }

    func currentStreak(at now: Date = Date(), calendar: Calendar = .current) -> Int {
        streak?.activeCount(at: now, calendar: calendar) ?? 0
    }

    func dueCount(words: [Word], at now: Date = Date()) -> Int {
        words.filter { (reviews[$0.id.uuidString]?.due ?? now) <= now }.count
    }

    mutating func start(words: [Word], at now: Date = Date(), allowEarlyPractice: Bool = false) {
        // Normal quizzes respect due dates. Early practice is an explicit
        // choice once caught up. Never repeat a word within a session.
        let eligible = words.filter { allowEarlyPractice || (reviews[$0.id.uuidString]?.due ?? now) <= now }
        let ordered = eligible.shuffled().sorted {
            (reviews[$0.id.uuidString]?.due ?? now) < (reviews[$1.id.uuidString]?.due ?? now)
        }
        let ids = Array(ordered.prefix(min(50, max(1, quizCount)))).map(\.id)
        session = ids.isEmpty ? nil : QuizSession(wordIDs: ids)
    }

    @discardableResult
    mutating func rate(_ rating: ReviewRating, word: Word, at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard session?.rate(rating, word: word) == true else { return false }
        var growth = currentGarden
        growth.totalReviews += 1
        garden = growth
        reviews[word.id.uuidString] = WordReview.scheduled(after: reviews[word.id.uuidString], rating: rating, at: now, calendar: calendar)
        if session?.isComplete == true {
            var updated = streak ?? StudyStreak()
            updated.recordCompletion(at: now, calendar: calendar)
            streak = updated
        }
        return true
    }

    mutating func reconcile(words: [Word]) {
        // Seed from existing review history before removing deleted word IDs.
        if garden == nil { garden = currentGarden }
        quizCount = min(50, max(1, quizCount))
        let available = Set(words.map { $0.id.uuidString })
        reviews = reviews.filter { available.contains($0.key) }
        session?.reconcile(words: words)
        if session?.wordIDs.isEmpty == true { session = nil }
    }

    static func load() throws -> LearningState {
        let url = try WordStorage.fileURL(named: "learning-state.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return LearningState() }
        var value = try JSONDecoder().decode(LearningState.self, from: Data(contentsOf: url))
        value.quizCount = min(50, max(1, value.quizCount))
        return value
    }

    func save() throws {
        try JSONEncoder().encode(self).write(to: WordStorage.fileURL(named: "learning-state.json"),
                                            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
