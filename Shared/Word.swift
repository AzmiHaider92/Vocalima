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

    // Sideloading tools may rename the App Group for the user's Apple account.
    // The provisioning profile embedded in each signed bundle lists the groups
    // that were actually granted. It is a plist inside a signed CMS envelope.
    static func provisionedGroups(in profile: Data) -> [String] {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                  from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }

    // Sorted, so the app and the widget choose the same group.
    static func candidateGroups(configured: String, signed: [String], provisioned: [String]) -> [String] {
        func related(_ group: String) -> Bool { group == configured || group.hasPrefix(configured + ".") }
        let ordered = signed.filter(related).sorted() + [configured]
            + provisioned.filter(related).sorted() + provisioned.sorted()
        var seen = Set<String>()
        return ordered.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private static let sharedContainer: URL? = {
        let configured = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? ""
        // AltStore also writes the granted groups into ALTAppGroups.
        let signed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        let profile = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
            .flatMap { try? Data(contentsOf: $0) } ?? Data()
        for group in candidateGroups(configured: configured, signed: signed, provisioned: provisionedGroups(in: profile)) {
            if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return container
            }
        }
        return nil
    }()

    static func fileURL(named filename: String = "words.json") throws -> URL {
        let manager = FileManager.default
        // Extensions cannot access the app's private container.
        if Bundle.main.bundleURL.pathExtension == "appex" {
            guard let sharedContainer else { throw StorageError.appGroupUnavailable }
            return sharedContainer.appendingPathComponent(filename)
        }
        // The main app must remain usable when sideloading strips App Groups.
        let privateFile = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                          appropriateFor: nil, create: true).appendingPathComponent(filename)
        guard let sharedContainer else { return privateFile }
        let sharedFile = sharedContainer.appendingPathComponent(filename)
        // Carry over anything saved privately before the group became available.
        if !manager.fileExists(atPath: sharedFile.path), manager.fileExists(atPath: privateFile.path) {
            try manager.copyItem(at: privateFile, to: sharedFile)
        }
        return sharedFile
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
    var language: InterfaceLanguage = .english
    enum CodingKeys: String, CodingKey { case preferredSize, backgroundHex, language }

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
    var title: String {
        switch self {
        case .forgot: return "Missed"
        case .hard: return "With hint"
        case .easy: return "Correct"
        }
    }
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

// Builds the answers for a multiple choice question.
enum QuizChoices {
    static let count = 4

    // Fills the remaining places while the saved list is still short.
    static let fallback: [(arabic: String, partOfSpeech: String)] = [
        ("مدينة", "noun"), ("ذاكرة", "noun"), ("مفتاح", "noun"), ("رحلة", "noun"), ("نافذة", "noun"), ("صداقة", "noun"),
        ("يكتب", "verb"), ("ينتظر", "verb"), ("يساعد", "verb"), ("يبني", "verb"), ("يختار", "verb"), ("يسافر", "verb"),
        ("سريع", "adjective"), ("ثقيل", "adjective"), ("غامض", "adjective"), ("كريم", "adjective"), ("ضيّق", "adjective"), ("بارد", "adjective"),
        ("غالبًا", "adverb"), ("ببطء", "adverb"), ("فجأة", "adverb"), ("هنا", "adverb"), ("بعناية", "adverb"), ("أمس", "adverb")
    ]

    // Individual senses, without vowel marks, so spelling variants still match.
    static func senses(_ arabic: String) -> Set<String> {
        let plain = String(String.UnicodeScalarView(arabic.unicodeScalars.filter {
            !(0x064B...0x0652).contains($0.value) && $0.value != 0x0640
        }))
        return Set(plain.components(separatedBy: CharacterSet(charactersIn: "؛،;,/\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
    }

    // Always contains the word's own meaning. An answer that shares a sense
    // with one already chosen is left out, so only one answer is correct.
    static func make(for word: Word, words: [Word]) -> [String] {
        let part = word.partOfSpeech.lowercased()
        let saved = words.filter { $0.id != word.id }.map { (arabic: $0.arabic, partOfSpeech: $0.partOfSpeech.lowercased()) }.shuffled()
        let spare = fallback.shuffled()
        func same(_ item: (arabic: String, partOfSpeech: String)) -> Bool { !part.isEmpty && item.partOfSpeech == part }
        // Matching parts of speech first, so grammar does not give the answer away.
        let candidates = saved.filter(same) + saved.filter { !same($0) } + spare.filter(same) + spare.filter { !same($0) }
        var choices = [word.arabic]
        var used = senses(word.arabic)
        for candidate in candidates where choices.count < count {
            let meaning = senses(candidate.arabic)
            guard !meaning.isEmpty, used.isDisjoint(with: meaning) else { continue }
            choices.append(candidate.arabic)
            used.formUnion(meaning)
        }
        return choices.shuffled()
    }
}

struct QuizSession: Codable, Equatable {
    var id = UUID()
    private(set) var wordIDs: [UUID]
    private(set) var results: [QuizResult] = []
    private(set) var hintShown = false
    // Optional so a quiz saved by an older version still decodes.
    private(set) var choices: [String]?
    private(set) var chosen: String?

    init(wordIDs: [UUID]) { self.wordIDs = wordIDs }

    var wordID: UUID? { results.count < wordIDs.count ? wordIDs[results.count] : nil }
    var isComplete: Bool { !wordIDs.isEmpty && results.count == wordIDs.count }
    var remembered: Int { results.filter { $0.rating.remembered }.count }
    var score: Int { results.isEmpty ? 0 : Int((Double(remembered) / Double(results.count) * 100).rounded()) }
    func count(_ rating: ReviewRating) -> Int { results.filter { $0.rating == rating }.count }
    mutating func showHint() { if wordID != nil, chosen == nil { hintShown = true } }

    // Keeps the same answers in the same order until the question changes.
    mutating func prepareQuestion(words: [Word]) {
        guard let word = words.first(where: { $0.id == wordID }) else { return }
        if choices?.contains(word.arabic) == true { return }
        choices = QuizChoices.make(for: word, words: words)
        chosen = nil
    }

    // Only the first answer to a question counts.
    @discardableResult
    mutating func choose(_ choice: String, word: Word) -> Bool {
        guard chosen == nil, wordID == word.id, choices?.contains(choice) == true else { return false }
        chosen = choice
        return true
    }

    // Wrong is Forgot, right with the hint is Hard, right without it is Easy.
    func rating(for word: Word) -> ReviewRating? {
        guard let chosen, wordID == word.id else { return nil }
        if chosen != word.arabic { return .forgot }
        return hintShown ? .hard : .easy
    }

    mutating func recordAnswer(word: Word) -> ReviewRating? {
        guard let rating = rating(for: word) else { return nil }
        results.append(QuizResult(wordID: word.id, english: word.english, rating: rating))
        resetQuestion()
        return rating
    }

    private mutating func resetQuestion() { hintShown = false; choices = nil; chosen = nil }

    mutating func reconcile(words: [Word]) {
        let previousID = wordID
        let available = Set(words.map(\.id))
        let answered = Set(results.map(\.wordID))
        wordIDs.removeAll { !available.contains($0) && !answered.contains($0) }
        if previousID != wordID { resetQuestion() }
        prepareQuestion(words: words)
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
    var family: TreeFamily { TreeFamily.family(for: treeNumber) }
    var cycle: Int { (treeNumber - 1) / 30 + 1 }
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
        session?.prepareQuestion(words: words)
    }

    @discardableResult
    mutating func finishQuestion(word: Word, words: [Word], at now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let rating = session?.recordAnswer(word: word) else { return false }
        session?.prepareQuestion(words: words)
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

enum TreeFamily: Int, CaseIterable {
    case upright, weeping, twisted, wideCanopy, twinTrunks, ancient
    var title: String { ["Upright", "Weeping", "Twisted", "Wide Canopy", "Twin Trunks", "Ancient Roots"][rawValue] }
    var firstTree: Int { rawValue * 5 + 1 }
    static func family(for tree: Int) -> TreeFamily { allCases[((max(1, tree) - 1) / 5) % allCases.count] }
}

struct TreePoint: Equatable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

struct TreeCurve: Equatable {
    var a: TreePoint
    var b: TreePoint
    var c: TreePoint
    var d: TreePoint
    var width: Double
    func point(_ t: Double) -> TreePoint {
        let u = 1 - t
        let w0 = u * u * u
        let w1 = 3 * u * u * t
        let w2 = 3 * u * t * t
        let w3 = t * t * t
        let x = w0 * a.x + w1 * b.x + w2 * c.x + w3 * d.x
        let y = w0 * a.y + w1 * b.y + w2 * c.y + w3 * d.y
        return TreePoint(x, y)
    }
}

struct TreeLeaf: Equatable {
    var point: TreePoint
    var angle: Double
    var size: Double
    var tone: Int
}

struct TreeDesign: Equatable {
    var family: TreeFamily
    var trunks: [TreeCurve]
    var branches: [TreeCurve]
    var roots: [TreeCurve]
    var leaves: [TreeLeaf]
    var fruit: [TreePoint]
    var hollow: TreePoint?

    static func make(number: Int) -> TreeDesign {
        let n = max(1, number)
        let family = TreeFamily.family(for: n)
        let variant = (n - 1) % 5
        let seed = Double(n)
        var trunks: [TreeCurve] = []
        var branches: [TreeCurve] = []
        var roots: [TreeCurve] = []
        func curve(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double,
                   _ cx: Double, _ cy: Double, _ dx: Double, _ dy: Double, _ width: Double) -> TreeCurve {
            TreeCurve(a: TreePoint(ax, ay), b: TreePoint(bx, by), c: TreePoint(cx, cy), d: TreePoint(dx, dy), width: width)
        }
        func branch(_ trunk: Int, _ t: Double, _ x: Double, _ y: Double) -> TreeCurve {
            let start = trunks[trunk].point(t)
            let index = Double(branches.count)
            let x = x + sin(seed * 2.17 + index * 1.7) * 7
            let y = y + cos(seed * 1.31 + index * 2.3) * 6
            let side = x < start.x ? -1.0 : 1.0
            let b = TreePoint(start.x + side * 20, start.y - 18)
            let c = TreePoint(x - side * 20, y + 12)
            return TreeCurve(a: start, b: b, c: c, d: TreePoint(x,y), width: 3)
        }
        switch family {
        case .upright:
            let lean = variant % 2 == 0 ? 0.0 : 22.0
            trunks = [curve(150,210,140,150,156 + lean,96,150 + lean,28,9)]
            let tips: [(Double,Double,Double)] = [(0.3,88,145),(0.42,208,125),(0.53,80,95),(0.66,215,78),(0.77,105,49),(0.9,190,32)]
            for tip in tips { branches.append(branch(0,tip.0,tip.1 + lean * tip.0,tip.2)) }
        case .weeping:
            let lean = variant % 2 == 0 ? 0.0 : 27.0
            trunks = [curve(150,210,130,153,142 + lean,72,160 + lean,36,12)]
            for index in 0..<8 {
                let left = index < 4
                let reach = 48.0 + Double(index % 4) * 20
                let start = trunks[0].point(0.76 + Double(index % 3) * 0.08)
                let sign = left ? -1.0 : 1.0
                let x = 155 + lean + sign * reach
                let endY = 136.0 + Double((index * 17) % 48)
                let c = curve(start.x,start.y,start.x + sign * reach * 0.6,8,x,44,x,endY,2.4)
                branches.append(c)
            }
        case .twisted:
            let shift = variant % 2 == 0 ? 0.0 : 20.0
            trunks = [curve(150,210,80,169,213,159,125,115,17),curve(125,115,62,90,203 + shift,85,166 + shift,31,13)]
            let tips: [(Int,Double,Double,Double)] = [(0,0.85,48,104),(1,0.3,58,63),(1,0.53,95,22),(1,0.65,229,62),(1,0.8,249,96),(1,0.9,209,25)]
            for tip in tips { branches.append(branch(tip.0,tip.1,tip.2,tip.3)) }
        case .wideCanopy:
            trunks = [curve(150,210,139,171,160,159,150,124,18)]
            let tips: [(Double,Double,Double)] = [(0.6,24,121),(0.73,52,85),(0.85,102,62),(1,145,51),(0.9,200,61),(0.76,251,88),(0.55,278,119)]
            for tip in tips { branches.append(branch(0,tip.0,tip.1,tip.2)) }
        case .twinTrunks:
            if variant % 2 == 0 {
                trunks = [curve(150,210,139,159,102,123,79,70,13),curve(150,210,165,159,198,123,223,70,13)]
            } else {
                trunks = [curve(150,210,80,151,211,104,122,45,13),curve(150,210,219,151,89,104,183,45,13)]
            }
            let tips: [(Int,Double,Double,Double)] = [(0,0.48,37,124),(0,0.72,36,64),(0,0.87,82,26),(0,0.96,124,50),(1,0.48,263,124),(1,0.72,264,64),(1,0.87,220,26),(1,0.96,175,50)]
            for tip in tips { branches.append(branch(tip.0,tip.1,tip.2,tip.3)) }
        case .ancient:
            trunks = [curve(150,205,101,167,178,143,135,108,30),curve(135,108,100,73,178,70,153,31,24)]
            let tips: [(Int,Double,Double,Double)] = [(0,0.5,29,126),(0,0.85,38,89),(1,0.25,46,44),(1,0.5,101,22),(1,0.62,216,35),(1,0.4,270,82),(0,0.92,271,125)]
            for tip in tips { var limb = branch(tip.0,tip.1,tip.2,tip.3); limb.width = 6; branches.append(limb) }
            for index in 0..<8 {
                let x = 38.0 + Double(index) * 32
                let y = 209.0 + Double(index % 3) * 4
                roots.append(curve(150,198,150 + (x-150) * 0.35,207,x + 12,201,x,y,5))
            }
        }
        // Apply a whole-tree transform so joins remain connected while each
        // tree has a stable lean, spread and height within its family.
        let spread = 0.94 + sin(seed * 1.37) * 0.045
        let lean = sin(seed * 0.91) * 0.045
        let height = 0.96 + cos(seed * 1.1) * 0.035
        func transform(_ p: TreePoint) -> TreePoint {
            TreePoint(150 + (p.x - 150) * spread + (210 - p.y) * lean, 210 - (210 - p.y) * height)
        }
        func transformed(_ c: TreeCurve) -> TreeCurve {
            TreeCurve(a: transform(c.a), b: transform(c.b), c: transform(c.c), d: transform(c.d), width: c.width)
        }
        trunks = trunks.map(transformed); branches = branches.map(transformed); roots = roots.map(transformed)
        var leaves: [TreeLeaf] = []
        var fruit: [TreePoint] = []
        for (index, limb) in branches.enumerated() {
            let samples: [Double] = family == .weeping ? [0.42,0.6,0.78,0.94] : [0.46,0.7,0.93]
            for t in samples {
                let point = limb.point(t)
                let next = limb.point(min(1,t+0.02))
                let direction = atan2(next.y-point.y,next.x-point.x) * 180 / .pi + 90
                for side in [-1.0,1.0] {
                    let angle = direction + side * (family == .weeping ? 25 : 45)
                    let size = (family == .weeping ? 17.0 : 21.0) + sin(seed + Double(index)) * 2
                    leaves.append(TreeLeaf(point: point, angle: angle, size: size, tone: (index + (side > 0 ? 1 : 0)) % 3))
                }
            }
            let bud = limb.point(0.78)
            let point = TreePoint(bud.x,bud.y+7)
            if !fruit.contains(where: { hypot($0.x-point.x,$0.y-point.y) < 20 }) { fruit.append(point) }
        }
        let hollow = family == .ancient ? trunks.first?.point(0.37) : nil
        return TreeDesign(family: family, trunks: trunks, branches: branches, roots: roots, leaves: leaves, fruit: fruit, hollow: hollow)
    }
}

// Compact bilingual interface copy. Vocabulary content is never translated here.
enum ArabicCopy {
    static let labels: [String: String] = [
        "Language": "اللغة",
        "Interface language": "لغة التطبيق",
        "An English sentence": "جملة إنجليزية",
        "Home": "الرئيسية",
        "My words": "كلماتي",
        "Quiz": "اختبار",
        "Settings": "الإعدادات",
        "Today’s word": "كلمة اليوم",
        "WORD OF THE DAY": "كلمة اليوم",
        "Your progress": "تقدّمك",
        "View orchard": "عرض البستان",
        "In a sentence": "في جملة",
        "Arabic meaning": "المعنى بالعربية",
        "Your word": "كلمتك",
        "A LITTLE LEARNING, EVERY DAY": "قليل من التعلّم كل يوم",
        "Add a word": "إضافة كلمة",
        "Edit word": "تعديل الكلمة",
        "Your first word starts here.": "رحلتك تبدأ بكلمة.",
        "You have 0 saved words.\nAdd a word you’d like to remember.": "لم تحفظ أي كلمات بعد.\nأضف كلمة تودّ تعلّمها.",
        "Room for your first word.": "مساحة لكلمتك الأولى.",
        "No matching words.": "لا توجد كلمات مطابقة.",
        "Find a word": "ابحث عن كلمة",
        "Find a saved word": "ابحث في كلماتك",
        "Try a different spelling.": "جرّب تهجئة أخرى.",
        "Save a word and make it part of your day.": "احفظ كلمة واجعلها جزءًا من يومك.",
        "Widget size": "حجم الويدجت",
        "Medium": "متوسط",
        "Large": "كبير",
        "Style colour": "لون التطبيق",
        "Custom style colour": "لون مخصّص",
        "Widget preview": "معاينة الويدجت",
        "Quiz length": "طول الاختبار",
        "Words per quiz": "عدد كلمات الاختبار",
        "The maximum for your next quiz. Only due or new words appear, with no repeats. Fewer due words means a shorter quiz. You can choose extra practice when caught up.": "الحد الأقصى لكلمات الاختبار. تظهر الكلمات الجديدة أو التي حان وقت مراجعتها دون تكرار. يمكنك اختيار تدريب إضافي بعد إنهائها.",
        "Choose the same size when adding or resizing Vocalima on your Home Screen. iOS controls the size of installed widgets.": "اختر الحجم نفسه عند إضافة الويدجت إلى الشاشة الرئيسية. يتحكّم iOS بحجم الويدجت المثبّت.",
        "Choose the same size when adding or resizing Vocalima on your iPhone Home Screen.": "اختر الحجم نفسه عند إضافة الويدجت إلى الشاشة الرئيسية أو تغيير حجمه.",
        "Applies to the app’s accents and widget background. The pomegranate logo always keeps its original colours.": "يغيّر ألوان التطبيق وخلفية الويدجت. يبقى شعار الرمان بألوانه الأصلية.",
        "To add the widget, touch and hold your iPhone Home Screen, choose Edit → Add Widget, search for Vocalima, and choose Medium or Large.": "لإضافة الويدجت، اضغط مطوّلًا على الشاشة الرئيسية، ثم اختر تحرير ← إضافة ويدجت، وابحث عن Vocalima واختر الحجم المتوسط أو الكبير.",
        "For buttons, highlights, and the widget background.": "للأزرار والعناصر المميّزة وخلفية الويدجت.",
        "The chosen colour styles the app and widget. The pomegranate logo stays the same.": "يُطبّق اللون على التطبيق والويدجت، ويبقى شعار الرمان كما هو.",
        "Purple": "بنفسجي",
        "Blue": "أزرق",
        "Teal": "أخضر مزرق",
        "Rose": "وردي",
        "Charcoal": "فحمي",
        "Cream": "كريمي",
        "Make it yours.": "على ذوقك.",
        "Your daily practice": "تدريبك اليومي",
        "What does it mean?": "ما معنى الكلمة؟",
        "Your quiz starts with a word.": "اختبارك يبدأ بكلمة.",
        "A little practice. A lasting word.": "قليل من التدريب، وكلمة تبقى.",
        "A little practice.": "قليل من التدريب.",
        "Build a lasting vocabulary": "مفردات تبقى معك",
        "A lasting word starts here.": "تعلّم كلمة تبقى معك.",
        "Add a word to your list, then come back to practise.": "أضف كلمة إلى قائمتك، ثم عُد للتدرّب.",
        "Practice again": "تدرّب مجددًا",
        "Start quiz": "ابدأ الاختبار",
        "Another quiz": "اختبار آخر",
        "You’re all caught up. Extra practice is optional.": "أنهيت مراجعاتك. التدريب الإضافي اختياري.",
        "Change quiz length in Settings.": "غيّر عدد الكلمات من الإعدادات.",
        "No sentence saved for this word.": "لا توجد جملة محفوظة لهذه الكلمة.",
        "Show hint": "إظهار تلميح",
        "Choose the Arabic meaning. We’ll plan when to show each word again.": "اختر المعنى بالعربية، وسنحدّد موعد مراجعة كل كلمة.",
        "Correct!": "إجابة صحيحة!",
        "Not quite.": "ليست الإجابة الصحيحة.",
        "Next review": "المراجعة التالية",
        "Next word": "الكلمة التالية",
        "See results": "عرض النتيجة",
        "Correct": "صحيحة",
        "With hint": "مع تلميح",
        "Missed": "خاطئة",
        "Correct answer": "الإجابة الصحيحة",
        "Your answer": "إجابتك",
        "Quiz complete!": "أكملت الاختبار!",
        "You got every word right. Beautiful work!": "أجبت عن كل الكلمات بشكل صحيح. أحسنت!",
        "Every review is a step forward. Well done!": "كل مراجعة خطوة إلى الأمام. أحسنت!",
        "Your review schedule is saved. Difficult words return sooner; familiar ones get more space.": "حُفظ جدول مراجعاتك. تعود الكلمات الصعبة أقرب، وتتباعد مراجعات الكلمات المألوفة.",
        "A little stronger, every day": "تتقدّم قليلًا كل يوم",
        "Words saved": "الكلمات المحفوظة",
        "Lifetime reviews": "إجمالي المراجعات",
        "Your endless orchard": "بستانك الذي لا ينتهي",
        "Your orchard": "بستانك",
        "Every tree stays yours": "كل شجرة تبقى لك",
        "Family unlocks": "فتح عائلات الأشجار",
        "Complete": "مكتملة",
        "Previous": "السابق",
        "Next": "التالي",
        "Done": "تم",
        "Back to Home": "العودة للرئيسية",
        "Upright": "مستقيمة",
        "Weeping": "متدلّية",
        "Twisted": "ملتوية",
        "Wide Canopy": "واسعة التاج",
        "Twin Trunks": "مزدوجة الجذع",
        "Ancient Roots": "عتيقة الجذور",
        "Seedling": "شتلة",
        "Taking root": "تترسّخ جذورها",
        "Growing strong": "تنمو بقوة",
        "In bloom": "مزهرة",
        "First fruit": "أولى الثمار",
        "Flourishing": "مزدهرة",
        "Five trees per family, each with its own shape. Later families need more reviews. After Ancient Roots, a new, harder cycle begins. Your completed trees stay yours.": "خمس أشجار لكل عائلة، ولكل شجرة شكلها. تحتاج العائلات التالية إلى مراجعات أكثر. بعد العتيقة، تبدأ دورة أصعب وتبقى أشجارك المكتملة.",
        "Five trees per family, each with its own shape. Later families need more reviews. After Ancient Roots, a new, harder cycle begins.": "خمس أشجار لكل عائلة. تحتاج العائلات التالية إلى مراجعات أكثر. وبعد العتيقة تبدأ دورة أصعب.",
        "English word": "الكلمة بالإنجليزية",
        "A simple example": "جملة بسيطة",
        "An English sentence using the word": "جملة إنجليزية تستخدم الكلمة",
        "e.g. resilient": "مثل: resilient",
        "A simple English sentence…": "جملة إنجليزية بسيطة…",
        "A word you’d like to make your own.": "كلمة تودّ تعلّمها.",
        "A new word.": "كلمة جديدة.",
        "Edit your word.": "عدّل كلمتك.",
        "Finding meaning and example…": "جارٍ البحث عن المعنى والجملة…",
        "Find meaning and example": "البحث عن المعنى والجملة",
        "Find meaning & example": "البحث عن المعنى والجملة",
        "Finding your word…": "جارٍ البحث عن كلمتك…",
        "Looking up the meaning and a usage example…": "جارٍ البحث عن المعنى ومثال على الاستخدام…",
        "Cancel": "إلغاء",
        "Save": "حفظ",
        "Save word": "حفظ الكلمة",
        "Close": "إغلاق",
        "Undo": "تراجع",
        "Review or edit the result before saving. Automatic lookup sends the word to Free Dictionary API and its definition to MyMemory for Arabic translation. Saved words stay on this device.": "راجع النتيجة قبل الحفظ. يُرسل البحث الكلمة إلى Free Dictionary API وتعريفها إلى MyMemory للترجمة. تبقى كلماتك المحفوظة على هذا الجهاز.",
        "Review and edit before saving. Some common words fill in instantly; other words use an online dictionary and translation service.": "راجع النتيجة قبل الحفظ. تُملأ بعض الكلمات مباشرةً، وتستخدم بقية الكلمات قاموسًا وخدمة ترجمة عبر الإنترنت.",
        "Example generated on your iPhone with Apple Intelligence.": "أُنشئت الجملة على جهازك باستخدام Apple Intelligence.",
        "Dictionary source": "مصدر القاموس",
        "Translation by MyMemory": "الترجمة بواسطة MyMemory",
        "No example was available. Try again, or add a sentence above before saving.": "لم تتوفّر جملة. حاول مجددًا أو أضف جملة قبل الحفظ.",
        "Arabic translation is temporarily unavailable. Try again or enter the meaning above.": "الترجمة العربية غير متاحة مؤقتًا. حاول مجددًا أو اكتب المعنى.",
        "Enter one English word (up to 80 characters).": "أدخل كلمة إنجليزية واحدة، بحد أقصى 80 حرفًا.",
        "That word wasn’t found. Check the spelling, or enter its meaning and example yourself.": "لم يُعثر على الكلمة. تحقّق من تهجئتها أو أدخل المعنى والجملة بنفسك.",
        "The dictionary is unavailable. Check your connection and try again, or fill in the fields yourself.": "القاموس غير متاح. تحقّق من الاتصال وحاول مجددًا، أو املأ الحقول بنفسك.",
        "This word is already in your list.": "هذه الكلمة موجودة في قائمتك.",
        "Couldn’t update Vocalima": "تعذّر تحديث Vocalima",
        "OK": "حسنًا",
        "Open Vocalima to reconnect your words.": "افتح Vocalima لإعادة ربط كلماتك.",
        "Shared storage needs attention.": "تحتاج مساحة التخزين المشتركة إلى التحقّق.",
        "Your next word starts here.": "كلمتك التالية تبدأ هنا.",
        "Add your first word in Vocalima.": "أضف كلمتك الأولى في Vocalima.",
        "Shared storage is unavailable. Enable the same App Group for both targets in Xcode, then reinstall the app.": "التخزين المشترك غير متاح. فعّل مجموعة التطبيقات نفسها للتطبيق والويدجت في Xcode، ثم أعد تثبيت التطبيق.",
        "Enter one English word, such as resilient.": "أدخل كلمة إنجليزية واحدة، مثل resilient.",
        "Ready to save. You can change either field.": "جاهزة للحفظ. يمكنك تعديل المعنى أو الجملة.",
        "Ready to review and save.": "جاهزة للمراجعة والحفظ.",
        "Word not found. Check its spelling, or fill in the fields yourself.": "لم يُعثر على الكلمة. تحقّق من تهجئتها أو املأ الحقول بنفسك.",
        "The dictionary is unavailable. You can enter the meaning and example yourself.": "القاموس غير متاح. يمكنك إدخال المعنى والجملة بنفسك.",
        "No definition was found for this word.": "لم يُعثر على تعريف لهذه الكلمة.",
        "Translation is temporarily unavailable. Any example found is kept above. You can add the Arabic meaning yourself.": "الترجمة غير متاحة مؤقتًا. احتُفظ بالجملة، ويمكنك كتابة المعنى بالعربية.",
        "Arabic translation is unavailable right now. Try again later or enter it yourself.": "الترجمة العربية غير متاحة الآن. حاول لاحقًا أو اكتب المعنى بنفسك.",
        "Meaning found. This dictionary has no example; add a sentence above. The native app can generate examples on supported iPhones.": "وُجد المعنى دون جملة. أضف جملة بنفسك؛ يمكن للتطبيق إنشاء أمثلة على أجهزة iPhone المدعومة.",
        "The lookup timed out. Please try again.": "انتهت مهلة البحث. حاول مجددًا.",
        "Word removed.": "حُذفت الكلمة.",
        "Word restored.": "استُعيدت الكلمة.",
        "Storage is unavailable. Changes may be lost when you close this page.": "التخزين غير متاح. قد تُفقد التغييرات عند إغلاق الصفحة.",
        "Settings could not be saved in this browser.": "تعذّر حفظ الإعدادات في هذا المتصفح.",
        "Complete a quiz each day to keep your streak": "أكمل اختبارًا كل يوم للحفاظ على مواظبتك",
        "Hear the word spoken in English": "استمع إلى نطق الكلمة بالإنجليزية",
        "Switch to light appearance": "التبديل إلى المظهر الفاتح",
        "Switch to dark appearance": "التبديل إلى المظهر الداكن",
        "Quiz progress": "تقدّم الاختبار",
        "Progress for current tree": "تقدّم الشجرة الحالية",
        "Overall learning progress": "تقدّم التعلّم",
        "Main navigation": "التنقّل الرئيسي",
        "Fewer quiz words": "تقليل كلمات الاختبار",
        "More quiz words": "زيادة كلمات الاختبار",
        "App style colour": "لون التطبيق",
        "Custom app style colour": "لون مخصّص للتطبيق",
        "noun": "اسم",
        "verb": "فعل",
        "adjective": "صفة",
        "adverb": "ظرف",
        "pronoun": "ضمير",
        "preposition": "حرف جر",
        "conjunction": "حرف عطف",
        "interjection": "تعجّب",
        "HOME": "الرئيسية",
        "MY WORDS": "كلماتي",
        "QUIZ": "اختبار",
        "SETTINGS": "الإعدادات",
        "TODAY’S WORD": "كلمة اليوم",
        "YOUR PROGRESS": "تقدّمك",
        "VIEW ORCHARD": "عرض البستان",
        "IN A SENTENCE": "في جملة",
        "ARABIC MEANING": "المعنى بالعربية",
        "YOUR WORD": "كلمتك",
        "ADD A WORD": "إضافة كلمة",
        "EDIT WORD": "تعديل الكلمة",
        "YOUR FIRST WORD STARTS HERE.": "رحلتك تبدأ بكلمة.",
        "YOU HAVE 0 SAVED WORDS.\nADD A WORD YOU’D LIKE TO REMEMBER.": "لم تحفظ أي كلمات بعد.\nأضف كلمة تودّ تعلّمها.",
        "ROOM FOR YOUR FIRST WORD.": "مساحة لكلمتك الأولى.",
        "NO MATCHING WORDS.": "لا توجد كلمات مطابقة.",
        "FIND A WORD": "ابحث عن كلمة",
        "FIND A SAVED WORD": "ابحث في كلماتك",
        "TRY A DIFFERENT SPELLING.": "جرّب تهجئة أخرى.",
        "SAVE A WORD AND MAKE IT PART OF YOUR DAY.": "احفظ كلمة واجعلها جزءًا من يومك.",
        "WIDGET SIZE": "حجم الويدجت",
        "MEDIUM": "متوسط",
        "LARGE": "كبير",
        "STYLE COLOUR": "لون التطبيق",
        "CUSTOM STYLE COLOUR": "لون مخصّص",
        "WIDGET PREVIEW": "معاينة الويدجت",
        "QUIZ LENGTH": "طول الاختبار",
        "WORDS PER QUIZ": "عدد كلمات الاختبار",
        "THE MAXIMUM FOR YOUR NEXT QUIZ. ONLY DUE OR NEW WORDS APPEAR, WITH NO REPEATS. FEWER DUE WORDS MEANS A SHORTER QUIZ. YOU CAN CHOOSE EXTRA PRACTICE WHEN CAUGHT UP.": "الحد الأقصى لكلمات الاختبار. تظهر الكلمات الجديدة أو التي حان وقت مراجعتها دون تكرار. يمكنك اختيار تدريب إضافي بعد إنهائها.",
        "CHOOSE THE SAME SIZE WHEN ADDING OR RESIZING VOCALIMA ON YOUR HOME SCREEN. IOS CONTROLS THE SIZE OF INSTALLED WIDGETS.": "اختر الحجم نفسه عند إضافة الويدجت إلى الشاشة الرئيسية. يتحكّم iOS بحجم الويدجت المثبّت.",
        "CHOOSE THE SAME SIZE WHEN ADDING OR RESIZING VOCALIMA ON YOUR IPHONE HOME SCREEN.": "اختر الحجم نفسه عند إضافة الويدجت إلى الشاشة الرئيسية أو تغيير حجمه.",
        "APPLIES TO THE APP’S ACCENTS AND WIDGET BACKGROUND. THE POMEGRANATE LOGO ALWAYS KEEPS ITS ORIGINAL COLOURS.": "يغيّر ألوان التطبيق وخلفية الويدجت. يبقى شعار الرمان بألوانه الأصلية.",
        "TO ADD THE WIDGET, TOUCH AND HOLD YOUR IPHONE HOME SCREEN, CHOOSE EDIT → ADD WIDGET, SEARCH FOR VOCALIMA, AND CHOOSE MEDIUM OR LARGE.": "لإضافة الويدجت، اضغط مطوّلًا على الشاشة الرئيسية، ثم اختر تحرير ← إضافة ويدجت، وابحث عن Vocalima واختر الحجم المتوسط أو الكبير.",
        "FOR BUTTONS, HIGHLIGHTS, AND THE WIDGET BACKGROUND.": "للأزرار والعناصر المميّزة وخلفية الويدجت.",
        "THE CHOSEN COLOUR STYLES THE APP AND WIDGET. THE POMEGRANATE LOGO STAYS THE SAME.": "يُطبّق اللون على التطبيق والويدجت، ويبقى شعار الرمان كما هو.",
        "PURPLE": "بنفسجي",
        "BLUE": "أزرق",
        "TEAL": "أخضر مزرق",
        "ROSE": "وردي",
        "CHARCOAL": "فحمي",
        "CREAM": "كريمي",
        "MAKE IT YOURS.": "على ذوقك.",
        "YOUR DAILY PRACTICE": "تدريبك اليومي",
        "WHAT DOES IT MEAN?": "ما معنى الكلمة؟",
        "YOUR QUIZ STARTS WITH A WORD.": "اختبارك يبدأ بكلمة.",
        "A LITTLE PRACTICE. A LASTING WORD.": "قليل من التدريب، وكلمة تبقى.",
        "A LITTLE PRACTICE.": "قليل من التدريب.",
        "BUILD A LASTING VOCABULARY": "مفردات تبقى معك",
        "A LASTING WORD STARTS HERE.": "تعلّم كلمة تبقى معك.",
        "ADD A WORD TO YOUR LIST, THEN COME BACK TO PRACTISE.": "أضف كلمة إلى قائمتك، ثم عُد للتدرّب.",
        "PRACTICE AGAIN": "تدرّب مجددًا",
        "START QUIZ": "ابدأ الاختبار",
        "ANOTHER QUIZ": "اختبار آخر",
        "YOU’RE ALL CAUGHT UP. EXTRA PRACTICE IS OPTIONAL.": "أنهيت مراجعاتك. التدريب الإضافي اختياري.",
        "CHANGE QUIZ LENGTH IN SETTINGS.": "غيّر عدد الكلمات من الإعدادات.",
        "NO SENTENCE SAVED FOR THIS WORD.": "لا توجد جملة محفوظة لهذه الكلمة.",
        "SHOW HINT": "إظهار تلميح",
        "QUIZ COMPLETE!": "أكملت الاختبار!",
        "EVERY REVIEW IS A STEP FORWARD. WELL DONE!": "كل مراجعة خطوة إلى الأمام. أحسنت!",
        "YOUR REVIEW SCHEDULE IS SAVED. DIFFICULT WORDS RETURN SOONER; FAMILIAR ONES GET MORE SPACE.": "حُفظ جدول مراجعاتك. تعود الكلمات الصعبة أقرب، وتتباعد مراجعات الكلمات المألوفة.",
        "A LITTLE STRONGER, EVERY DAY": "تتقدّم قليلًا كل يوم",
        "WORDS SAVED": "الكلمات المحفوظة",
        "LIFETIME REVIEWS": "إجمالي المراجعات",
        "YOUR ENDLESS ORCHARD": "بستانك الذي لا ينتهي",
        "YOUR ORCHARD": "بستانك",
        "EVERY TREE STAYS YOURS": "كل شجرة تبقى لك",
        "FAMILY UNLOCKS": "فتح عائلات الأشجار",
        "COMPLETE": "مكتملة",
        "PREVIOUS": "السابق",
        "NEXT": "التالي",
        "DONE": "تم",
        "BACK TO HOME": "العودة للرئيسية",
        "UPRIGHT": "مستقيمة",
        "WEEPING": "متدلّية",
        "TWISTED": "ملتوية",
        "WIDE CANOPY": "واسعة التاج",
        "TWIN TRUNKS": "مزدوجة الجذع",
        "ANCIENT ROOTS": "عتيقة الجذور",
        "SEEDLING": "شتلة",
        "TAKING ROOT": "تترسّخ جذورها",
        "GROWING STRONG": "تنمو بقوة",
        "IN BLOOM": "مزهرة",
        "FIRST FRUIT": "أولى الثمار",
        "FLOURISHING": "مزدهرة",
        "FIVE TREES PER FAMILY, EACH WITH ITS OWN SHAPE. LATER FAMILIES NEED MORE REVIEWS. AFTER ANCIENT ROOTS, A NEW, HARDER CYCLE BEGINS. YOUR COMPLETED TREES STAY YOURS.": "خمس أشجار لكل عائلة، ولكل شجرة شكلها. تحتاج العائلات التالية إلى مراجعات أكثر. بعد العتيقة، تبدأ دورة أصعب وتبقى أشجارك المكتملة.",
        "FIVE TREES PER FAMILY, EACH WITH ITS OWN SHAPE. LATER FAMILIES NEED MORE REVIEWS. AFTER ANCIENT ROOTS, A NEW, HARDER CYCLE BEGINS.": "خمس أشجار لكل عائلة. تحتاج العائلات التالية إلى مراجعات أكثر. وبعد العتيقة تبدأ دورة أصعب.",
        "ENGLISH WORD": "الكلمة بالإنجليزية",
        "A SIMPLE EXAMPLE": "جملة بسيطة",
        "AN ENGLISH SENTENCE USING THE WORD": "جملة إنجليزية تستخدم الكلمة",
        "E.G. RESILIENT": "مثل: resilient",
        "A SIMPLE ENGLISH SENTENCE…": "جملة إنجليزية بسيطة…",
        "A WORD YOU’D LIKE TO MAKE YOUR OWN.": "كلمة تودّ تعلّمها.",
        "A NEW WORD.": "كلمة جديدة.",
        "EDIT YOUR WORD.": "عدّل كلمتك.",
        "FINDING MEANING AND EXAMPLE…": "جارٍ البحث عن المعنى والجملة…",
        "FIND MEANING AND EXAMPLE": "البحث عن المعنى والجملة",
        "FIND MEANING & EXAMPLE": "البحث عن المعنى والجملة",
        "FINDING YOUR WORD…": "جارٍ البحث عن كلمتك…",
        "LOOKING UP THE MEANING AND A USAGE EXAMPLE…": "جارٍ البحث عن المعنى ومثال على الاستخدام…",
        "CANCEL": "إلغاء",
        "SAVE": "حفظ",
        "SAVE WORD": "حفظ الكلمة",
        "CLOSE": "إغلاق",
        "UNDO": "تراجع",
        "REVIEW OR EDIT THE RESULT BEFORE SAVING. AUTOMATIC LOOKUP SENDS THE WORD TO FREE DICTIONARY API AND ITS DEFINITION TO MYMEMORY FOR ARABIC TRANSLATION. SAVED WORDS STAY ON THIS DEVICE.": "راجع النتيجة قبل الحفظ. يُرسل البحث الكلمة إلى Free Dictionary API وتعريفها إلى MyMemory للترجمة. تبقى كلماتك المحفوظة على هذا الجهاز.",
        "REVIEW AND EDIT BEFORE SAVING. SOME COMMON WORDS FILL IN INSTANTLY; OTHER WORDS USE AN ONLINE DICTIONARY AND TRANSLATION SERVICE.": "راجع النتيجة قبل الحفظ. تُملأ بعض الكلمات مباشرةً، وتستخدم بقية الكلمات قاموسًا وخدمة ترجمة عبر الإنترنت.",
        "EXAMPLE GENERATED ON YOUR IPHONE WITH APPLE INTELLIGENCE.": "أُنشئت الجملة على جهازك باستخدام Apple Intelligence.",
        "DICTIONARY SOURCE": "مصدر القاموس",
        "TRANSLATION BY MYMEMORY": "الترجمة بواسطة MyMemory",
        "NO EXAMPLE WAS AVAILABLE. TRY AGAIN, OR ADD A SENTENCE ABOVE BEFORE SAVING.": "لم تتوفّر جملة. حاول مجددًا أو أضف جملة قبل الحفظ.",
        "ARABIC TRANSLATION IS TEMPORARILY UNAVAILABLE. TRY AGAIN OR ENTER THE MEANING ABOVE.": "الترجمة العربية غير متاحة مؤقتًا. حاول مجددًا أو اكتب المعنى.",
        "ENTER ONE ENGLISH WORD (UP TO 80 CHARACTERS).": "أدخل كلمة إنجليزية واحدة، بحد أقصى 80 حرفًا.",
        "THAT WORD WASN’T FOUND. CHECK THE SPELLING, OR ENTER ITS MEANING AND EXAMPLE YOURSELF.": "لم يُعثر على الكلمة. تحقّق من تهجئتها أو أدخل المعنى والجملة بنفسك.",
        "THE DICTIONARY IS UNAVAILABLE. CHECK YOUR CONNECTION AND TRY AGAIN, OR FILL IN THE FIELDS YOURSELF.": "القاموس غير متاح. تحقّق من الاتصال وحاول مجددًا، أو املأ الحقول بنفسك.",
        "THIS WORD IS ALREADY IN YOUR LIST.": "هذه الكلمة موجودة في قائمتك.",
        "COULDN’T UPDATE VOCALIMA": "تعذّر تحديث Vocalima",
        "OPEN VOCALIMA TO RECONNECT YOUR WORDS.": "افتح Vocalima لإعادة ربط كلماتك.",
        "SHARED STORAGE NEEDS ATTENTION.": "تحتاج مساحة التخزين المشتركة إلى التحقّق.",
        "YOUR NEXT WORD STARTS HERE.": "كلمتك التالية تبدأ هنا.",
        "ADD YOUR FIRST WORD IN VOCALIMA.": "أضف كلمتك الأولى في Vocalima.",
        "SHARED STORAGE IS UNAVAILABLE. ENABLE THE SAME APP GROUP FOR BOTH TARGETS IN XCODE, THEN REINSTALL THE APP.": "التخزين المشترك غير متاح. فعّل مجموعة التطبيقات نفسها للتطبيق والويدجت في Xcode، ثم أعد تثبيت التطبيق.",
        "ENTER ONE ENGLISH WORD, SUCH AS RESILIENT.": "أدخل كلمة إنجليزية واحدة، مثل resilient.",
        "READY TO SAVE. YOU CAN CHANGE EITHER FIELD.": "جاهزة للحفظ. يمكنك تعديل المعنى أو الجملة.",
        "READY TO REVIEW AND SAVE.": "جاهزة للمراجعة والحفظ.",
        "WORD NOT FOUND. CHECK ITS SPELLING, OR FILL IN THE FIELDS YOURSELF.": "لم يُعثر على الكلمة. تحقّق من تهجئتها أو املأ الحقول بنفسك.",
        "THE DICTIONARY IS UNAVAILABLE. YOU CAN ENTER THE MEANING AND EXAMPLE YOURSELF.": "القاموس غير متاح. يمكنك إدخال المعنى والجملة بنفسك.",
        "NO DEFINITION WAS FOUND FOR THIS WORD.": "لم يُعثر على تعريف لهذه الكلمة.",
        "TRANSLATION IS TEMPORARILY UNAVAILABLE. ANY EXAMPLE FOUND IS KEPT ABOVE. YOU CAN ADD THE ARABIC MEANING YOURSELF.": "الترجمة غير متاحة مؤقتًا. احتُفظ بالجملة، ويمكنك كتابة المعنى بالعربية.",
        "ARABIC TRANSLATION IS UNAVAILABLE RIGHT NOW. TRY AGAIN LATER OR ENTER IT YOURSELF.": "الترجمة العربية غير متاحة الآن. حاول لاحقًا أو اكتب المعنى بنفسك.",
        "MEANING FOUND. THIS DICTIONARY HAS NO EXAMPLE; ADD A SENTENCE ABOVE. THE NATIVE APP CAN GENERATE EXAMPLES ON SUPPORTED IPHONES.": "وُجد المعنى دون جملة. أضف جملة بنفسك؛ يمكن للتطبيق إنشاء أمثلة على أجهزة iPhone المدعومة.",
        "THE LOOKUP TIMED OUT. PLEASE TRY AGAIN.": "انتهت مهلة البحث. حاول مجددًا.",
        "WORD REMOVED.": "حُذفت الكلمة.",
        "WORD RESTORED.": "استُعيدت الكلمة.",
        "STORAGE IS UNAVAILABLE. CHANGES MAY BE LOST WHEN YOU CLOSE THIS PAGE.": "التخزين غير متاح. قد تُفقد التغييرات عند إغلاق الصفحة.",
        "SETTINGS COULD NOT BE SAVED IN THIS BROWSER.": "تعذّر حفظ الإعدادات في هذا المتصفح.",
        "COMPLETE A QUIZ EACH DAY TO KEEP YOUR STREAK": "أكمل اختبارًا كل يوم للحفاظ على مواظبتك",
        "HEAR THE WORD SPOKEN IN ENGLISH": "استمع إلى نطق الكلمة بالإنجليزية",
        "SWITCH TO LIGHT APPEARANCE": "التبديل إلى المظهر الفاتح",
        "SWITCH TO DARK APPEARANCE": "التبديل إلى المظهر الداكن",
        "QUIZ PROGRESS": "تقدّم الاختبار",
        "PROGRESS FOR CURRENT TREE": "تقدّم الشجرة الحالية",
        "OVERALL LEARNING PROGRESS": "تقدّم التعلّم",
        "MAIN NAVIGATION": "التنقّل الرئيسي",
        "FEWER QUIZ WORDS": "تقليل كلمات الاختبار",
        "MORE QUIZ WORDS": "زيادة كلمات الاختبار",
        "APP STYLE COLOUR": "لون التطبيق",
        "CUSTOM APP STYLE COLOUR": "لون مخصّص للتطبيق",
        "NOUN": "اسم",
        "VERB": "فعل",
        "ADJECTIVE": "صفة",
        "ADVERB": "ظرف",
        "PRONOUN": "ضمير",
        "PREPOSITION": "حرف جر",
        "CONJUNCTION": "حرف عطف",
        "INTERJECTION": "تعجّب"
    ]
    static let patterns: [(String, String)] = [
        ("^Streak: (\\d+) days?$", "المواظبة: $1 أيام"),
        ("^(\\d+) saved words$", "الكلمات المحفوظة: $1"),
        ("^(\\d+) saved$", "محفوظة: $1"),
        ("^Words per quiz: (\\d+)$", "عدد كلمات الاختبار: $1"),
        ("^(\\d+) of (\\d+) correct$", "$1 من $2 صحيحة"),
        ("^(\\d+) of (\\d+)$", "$1 من $2"),
        ("^(\\d+) words ready$", "$1 كلمات جاهزة"),
        ("^(\\d+) due or new$", "$1 للمراجعة أو جديدة"),
        ("^(\\d+) days?$", "$1 أيام"),
        ("^(\\d+) min$", "$1 دقائق"),
        ("^Tree (\\d+)$", "الشجرة $1"),
        ("^Trees grown: (\\d+)$", "الأشجار المكتملة: $1"),
        ("^(\\d+) lifetime reviews$", "إجمالي المراجعات: $1"),
        ("^Trees (\\d+)–(\\d+)$", "الأشجار $1–$2"),
        ("^From (\\d+) lifetime reviews$", "ابتداءً من $1 مراجعة إجمالية"),
        ("^Cycle (\\d+)$", "الدورة $1"),
        ("^(\\d+) reviews$", "$1 مراجعة"),
        ("^(\\d+) / (\\d+) reviews for this tree$", "$1 / $2 مراجعة لهذه الشجرة"),
        ("^Next growth in (\\d+)$", "النمو التالي بعد $1 مراجعة"),
        ("^Tree (\\d+) complete! Your next review plants a new tree\\.$", "اكتملت الشجرة $1! المراجعة التالية تزرع شجرة جديدة."),
        ("^Dictionary license: (.+)$", "ترخيص القاموس: $1"),
        ("^Pronounce (.+)$", "استمع إلى نطق $1"),
        ("^Edit (.+)$", "تعديل $1"),
        ("^Delete (.+)$", "حذف $1")
    ]
    static func translation(_ text: String) -> String? {
        if let exact = labels[text] { return exact }
        if text == "1 day" { return "يوم واحد" }
        if text == "2 days" { return "يومان" }
        if text == "Streak: 1 day" { return "المواظبة: يوم واحد" }
        if text == "Streak: 2 days" { return "المواظبة: يومان" }
        for (pattern, template) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            if regex.firstMatch(in: text, range: range) != nil {
                return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
            }
        }
        for separator in [" · ", "\n"] where text.contains(separator) {
            let pieces = text.components(separatedBy: separator)
            let translated = pieces.map { piece -> String? in
                if piece.range(of: "^[0-9 /%–]+$", options: .regularExpression) != nil { return piece }
                return translation(piece)
            }
            if translated.allSatisfy({ $0 != nil }) { return translated.compactMap { $0 }.joined(separator: separator) }
        }
        return nil
    }
    static func accessible(_ text: String) -> String { translation(text).map { text + ". " + $0 } ?? text }
}


enum InterfaceLanguage: String, Codable, CaseIterable {
    case english = "en", arabic = "ar"
    var isArabic: Bool { self == .arabic }
    func text(_ english: String) -> String { isArabic ? (ArabicCopy.translation(english) ?? english) : english }
    func errorText(_ message: String) -> String {
        isArabic ? (ArabicCopy.translation(message) ?? "تعذّر إكمال العملية. تحقّق من الاتصال وحاول مجددًا.") : message
    }
}

extension WidgetSettings {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        preferredSize = try values.decodeIfPresent(Size.self, forKey: .preferredSize) ?? .medium
        backgroundHex = try values.decodeIfPresent(String.self, forKey: .backgroundHex) ?? "#6250c9"
        let code = try values.decodeIfPresent(String.self, forKey: .language) ?? "en"
        language = InterfaceLanguage(rawValue: code) ?? .english
    }
}
