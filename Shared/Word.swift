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
