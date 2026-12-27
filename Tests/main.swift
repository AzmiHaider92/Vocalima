// Run on a Mac from the project directory:
// swiftc Shared/Word.swift Tests/main.swift -o /tmp/vocalima-checks && /tmp/vocalima-checks
import Foundation

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "America/New_York")!
func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}
func word(_ english: String) -> Word {
    Word(english: english, arabic: "معنى", example: "An example.")
}
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    precondition(value(), message)
}

// Answers the current question so that it earns the given rating.
func answer(_ state: inout LearningState, _ word: Word, _ rating: ReviewRating, at now: Date) -> Bool {
    if rating == .hard { state.session?.showHint() }
    guard let choice = state.session?.choices?.first(where: { ($0 == word.arabic) == rating.remembered }) else { return false }
    state.session?.choose(choice, word: word)
    return state.finishQuestion(word: word, words: [a, b, c], at: now, calendar: calendar)
}

let a = word("calm"), b = word("curious"), c = word("resilient")
var list = WordCollection(words: [a, b, c], anchor: date(2027, 3, 13))
check(list.word(for: date(2027, 3, 13), calendar: calendar)?.id == a.id, "First day")
check(list.word(for: date(2027, 3, 14), calendar: calendar)?.id == b.id, "Spring DST must advance one day")
check(list.word(for: date(2027, 3, 15), calendar: calendar)?.id == c.id, "Day after spring DST")
check(list.word(for: date(2027, 3, 16), calendar: calendar)?.id == a.id, "Rotation repeats")
check(list.word(for: date(2027, 3, 14, 23), calendar: calendar)?.id == b.id, "Stable all day")
list.rebase(at: date(2027, 3, 14), calendar: calendar)
list.words.append(word("gentle"))
check(list.word(for: date(2027, 3, 14), calendar: calendar)?.id == b.id, "Adding keeps today")
check(list.word(for: date(2027, 3, 15), calendar: calendar)?.id == c.id, "Adding keeps tomorrow")
check(list.word(for: date(2027, 3, 16), calendar: calendar)?.id == a.id, "Existing queue order")
check(list.word(for: date(2027, 3, 17), calendar: calendar)?.english == "gentle", "New word joins queue")

let autumn = WordCollection(words: [a, b, c], anchor: date(2027, 11, 6))
check(autumn.word(for: date(2027, 11, 7), calendar: calendar)?.id == b.id, "Fall DST")
check(autumn.word(for: date(2027, 11, 8), calendar: calendar)?.id == c.id, "Day after fall DST")
check(WordCollection().word(for: .now) == nil, "Empty list")

// Mutation APIs intentionally use the device's current calendar.
let now = Date()
var edits = WordCollection(words: [a, b], anchor: now)
var changed = a
changed.arabic = "هادئ"
try edits.upsert(changed, at: now)
check(edits.words.count == 2 && edits.word(for: now)?.arabic == "هادئ", "Editing keeps identity")
do {
    try edits.upsert(word("CALM"), at: now)
    preconditionFailure("Duplicate should have been rejected")
} catch StorageError.duplicate { }
edits.remove(ids: [a.id], at: now)
check(edits.word(for: now)?.id == b.id, "Deleting current word advances")
edits.remove(ids: [b.id], at: now)
check(edits.word(for: now) == nil, "Deleting last word")

let roundTrip = try JSONDecoder().decode(WordCollection.self, from: JSONEncoder().encode(list))
check(roundTrip.words == list.words, "Arabic and word identity survive persistence")
let defaults = WidgetSettings()
check(defaults.preferredSize == .medium && defaults.backgroundHex == "#6250c9", "Default widget appearance")
let preferences = WidgetSettings(preferredSize: .large, backgroundHex: "#ffffff")
let restoredPreferences = try JSONDecoder().decode(WidgetSettings.self, from: JSONEncoder().encode(preferences))
check(restoredPreferences == preferences, "Widget size and custom colour survive JSON persistence")
print("Passed daily rotation, DST, list mutation, duplicate, and persistence checks.")



let reviewTime = date(2027, 3, 13)
let forgotReview = WordReview.scheduled(after: nil, rating: .forgot, at: reviewTime, calendar: calendar)
let hardReview = WordReview.scheduled(after: nil, rating: .hard, at: reviewTime, calendar: calendar)
let easyReview = WordReview.scheduled(after: nil, rating: .easy, at: reviewTime, calendar: calendar)
check(forgotReview.due.timeIntervalSince(reviewTime) == 600, "Forgot returns in 10 minutes")
check(hardReview.intervalDays == 1 && easyReview.intervalDays == 3, "Hard returns sooner than Easy")
check(calendar.component(.hour, from: hardReview.due) == 12, "Review schedule preserves local time across DST")
let laterEasy = WordReview.scheduled(after: easyReview, rating: .easy, at: easyReview.due, calendar: calendar)
check(laterEasy.intervalDays == 8 && laterEasy.reviewCount == 2, "Repeated Easy grows interval")
let resetReview = WordReview.scheduled(after: laterEasy, rating: .forgot, at: laterEasy.due, calendar: calendar)
check(resetReview.intervalDays == 0, "Forgot resets a familiar word")
var learning = LearningState()
check(learning.quizCount == 10 && learning.session == nil, "Safe defaults for existing users")
learning.start(words: [], at: reviewTime)
check(learning.session == nil, "Empty library never starts a quiz")
learning.quizCount = 2
learning.reviews[a.id.uuidString] = WordReview(due: reviewTime.addingTimeInterval(-600), intervalDays: 1, rating: .hard, reviewCount: 1)
learning.reviews[c.id.uuidString] = easyReview
learning.start(words: [a, b, c], at: reviewTime)
check(learning.session?.wordIDs == [a.id, b.id], "Due then new words precede future reviews")
check(Set(learning.session!.wordIDs).count == 2, "Quiz uses distinct words")
check(learning.dueCount(words: [a, b, c], at: reviewTime) == 2, "Due/new count")
check(!learning.finishQuestion(word: a, words: [a, b, c], at: reviewTime), "Cannot continue before answering")
check(learning.session!.choices!.count == 4 && learning.session!.choices!.filter { $0 == a.arabic }.count == 1, "Four answers with one correct")
let firstChoices = learning.session!.choices!
learning.session?.showHint()
learning.reconcile(words: [a, b, c])
check(learning.session!.hintShown && learning.session!.chosen == nil && learning.session!.choices! == firstChoices, "Hint and reload keep the same answers")
check(learning.session?.choose("not an answer", word: a) == false, "Unknown answers are ignored")
let wrongChoice = firstChoices.first { $0 != a.arabic }!
check(learning.session?.choose(wrongChoice, word: a) == true, "First answer accepted")
check(learning.session?.choose(a.arabic, word: a) == false && learning.session?.rating(for: a) == .forgot, "A wrong answer cannot be changed")
let answeredState = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(learning))
check(answeredState == learning, "An answered question survives closing the app")
check(learning.finishQuestion(word: a, words: [a, b, c], at: reviewTime), "Next word accepted")
check(learning.reviews[a.id.uuidString]?.rating == .forgot, "Wrong answer schedules an early review")
check(!learning.finishQuestion(word: a, words: [a, b, c], at: reviewTime), "Duplicate tap cannot grade the next word")
check(learning.session?.wordID == b.id && learning.session!.chosen == nil && !learning.session!.hintShown && learning.session!.choices!.contains(b.arabic), "Next question starts fresh")
check(answer(&learning, b, .hard, at: reviewTime), "Correct answer with hint accepted")
check(learning.session!.isComplete && learning.session!.score == 50 && learning.session!.remembered == 1, "Finite quiz and honest score")
check(learning.session!.count(.forgot) == 1 && learning.session!.count(.hard) == 1, "Rating breakdown")
let restoredLearning = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(learning))
check(restoredLearning == learning, "Schedule, preference and completed results persist together")
learning.quizCount = 50
learning.start(words: [a], at: reviewTime, allowEarlyPractice: true)
check(learning.session!.wordIDs == [a.id], "Count is capped by available words")
check(answer(&learning, a, .easy, at: reviewTime), "One saved word still gets a full question")
check(learning.reviews[a.id.uuidString]?.rating == .easy, "Correct answer without hint earns the longest interval")
check(learning.session!.score == 100 && learning.session!.isComplete, "Single-word quiz completes")
learning.start(words: [a, b, c], at: reviewTime, allowEarlyPractice: true)
let currentID = learning.session!.wordID!
learning.reconcile(words: [a, b, c].filter { $0.id != currentID })
check(learning.session!.wordID != currentID && learning.session!.wordIDs.count == 2, "Deleting a pending word adjusts quiz safely")
learning.reconcile(words: [])
check(learning.session == nil && learning.reviews.isEmpty, "Deleting all words clears pending review references")
learning.quizCount = 1000
learning.reconcile(words: [])
check(learning.quizCount == 50, "Restored quiz count is bounded")
let adjective = Word(english: "serene", arabic: "هادِئ؛ مطمئن", example: "", partOfSpeech: "adjective")
let synonym = Word(english: "quiet", arabic: "هادئ", example: "", partOfSpeech: "adjective")
let sameKind = (1...3).map { Word(english: "w\($0)", arabic: "معنى \($0)", example: "", partOfSpeech: "Adjective") }
let otherKind = (1...3).map { Word(english: "v\($0)", arabic: "فعل \($0)", example: "", partOfSpeech: "verb") }
for _ in 0..<50 {
    let choices = QuizChoices.make(for: adjective, words: [adjective, synonym] + otherKind + sameKind)
    check(Set(choices) == Set([adjective.arabic] + sameKind.map(\.arabic)), "Same part of speech is preferred and synonyms are never offered")
    let short = QuizChoices.make(for: adjective, words: [adjective, synonym])
    check(Set(short).count == 4 && !short.contains(synonym.arabic), "Short lists are filled with other meanings")
}
var editedQuiz = LearningState()
editedQuiz.start(words: [a], at: reviewTime)
var editedWord = a
editedWord.arabic = "معنى جديد"
editedQuiz.reconcile(words: [editedWord])
check(editedQuiz.session!.choices!.contains(editedWord.arabic) && editedQuiz.session!.chosen == nil, "Editing the current word refreshes its answers")
var olderQuiz = try JSONSerialization.jsonObject(with: JSONEncoder().encode(editedQuiz)) as! [String: Any]
var olderSession = olderQuiz["session"] as! [String: Any]
olderSession["choices"] = nil
olderSession["answerShown"] = true
olderQuiz["session"] = olderSession
var upgradedQuiz = try JSONDecoder().decode(LearningState.self, from: JSONSerialization.data(withJSONObject: olderQuiz))
upgradedQuiz.reconcile(words: [editedWord])
check(upgradedQuiz.session!.choices!.count == 4 && upgradedQuiz.session!.chosen == nil, "A quiz started in an older version continues as multiple choice")
print("Passed multiple choice answers, spaced repetition, DST, due priority, quiz counts, independent reveals, duplicate-tap protection, scoring, persistence and deletion checks.")

var dueOnly = LearningState()
dueOnly.reviews[a.id.uuidString] = easyReview
dueOnly.start(words: [a], at: reviewTime)
check(dueOnly.session == nil, "Familiar words wait for their due date")
dueOnly.start(words: [a], at: reviewTime, allowEarlyPractice: true)
check(dueOnly.session?.wordID == a.id, "Explicit early practice remains available")
dueOnly.start(words: [a], at: easyReview.due)
check(dueOnly.session?.wordID == a.id, "Word returns when its due date arrives")
print("Passed due-date enforcement and explicit early practice checks.")


var streak = StudyStreak()
check(streak.activeCount(at: date(2027, 3, 13), calendar: calendar) == 0, "Fresh streak is zero")
streak.recordCompletion(at: date(2027, 3, 13), calendar: calendar)
check(streak.activeCount(at: date(2027, 3, 13), calendar: calendar) == 1, "First completed quiz starts streak")
streak.recordCompletion(at: date(2027, 3, 13, 23), calendar: calendar)
check(streak.count == 1, "Multiple quizzes count once per day")
check(streak.activeCount(at: date(2027, 3, 14), calendar: calendar) == 1, "Yesterday stays active until today ends")
streak.recordCompletion(at: date(2027, 3, 14), calendar: calendar)
check(streak.count == 2, "Spring DST is a consecutive calendar day")
check(streak.activeCount(at: date(2027, 3, 16), calendar: calendar) == 0, "Missing a full day extinguishes streak")
streak.recordCompletion(at: date(2027, 3, 16), calendar: calendar)
check(streak.count == 1, "Next completion restarts at one")
streak.recordCompletion(at: date(2027, 3, 15), calendar: calendar)
check(streak.count == 1 && streak.lastStudyDate == date(2027, 3, 16), "Clock rollback cannot increment or overwrite streak")
let weekStreak = StudyStreak(count: 3, lastStudyDate: date(2027, 3, 16))
let week = weekStreak.week(at: date(2027, 3, 17), calendar: calendar)
check(week.count == 7 && week[0].date == calendar.startOfDay(for: date(2027, 3, 11)), "Seven days ending today, across DST")
check(week.map(\.isStudied) == [false, false, false, true, true, true, false], "Only days in the streak are ticked")
check(week.map(\.isToday) == [false, false, false, false, false, false, true], "Today is last")
check(!weekStreak.week(at: date(2027, 3, 18), calendar: calendar).contains(where: \.isStudied), "A lost streak clears the week")
check(StudyStreak(count: 30, lastStudyDate: date(2027, 3, 17)).week(at: date(2027, 3, 17), calendar: calendar).allSatisfy(\.isStudied), "Long streaks fill the week")
check(!StudyStreak().week(at: date(2027, 3, 17), calendar: calendar).contains(where: \.isStudied), "New users start with an empty week")
var autumnStreak = StudyStreak()
autumnStreak.recordCompletion(at: date(2027, 11, 6), calendar: calendar)
autumnStreak.recordCompletion(at: date(2027, 11, 7), calendar: calendar)
check(autumnStreak.count == 2, "Fall DST is a consecutive calendar day")
var yearStreak = StudyStreak()
yearStreak.recordCompletion(at: date(2027, 12, 31), calendar: calendar)
yearStreak.recordCompletion(at: date(2028, 1, 1), calendar: calendar)
check(yearStreak.count == 2, "Streak crosses year boundaries")
var streakQuiz = LearningState()
streakQuiz.quizCount = 2
streakQuiz.start(words: [a, b], at: reviewTime)
let firstStreakWord = [a, b].first { $0.id == streakQuiz.session!.wordID }!
check(answer(&streakQuiz, firstStreakWord, .forgot, at: reviewTime), "Answer accepted")
check(streakQuiz.currentStreak(at: reviewTime, calendar: calendar) == 0, "Partial quiz does not count")
let lastStreakWord = [a, b].first { $0.id == streakQuiz.session!.wordID }!
check(answer(&streakQuiz, lastStreakWord, .forgot, at: reviewTime), "Answer accepted")
check(streakQuiz.currentStreak(at: reviewTime, calendar: calendar) == 1, "Completed quiz counts regardless of score")
let savedStreak = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(streakQuiz))
check(savedStreak == streakQuiz, "Streak and review progress persist together")
var legacyObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(streakQuiz)) as! [String: Any]
legacyObject.removeValue(forKey: "streak")
let legacy = try JSONDecoder().decode(LearningState.self, from: JSONSerialization.data(withJSONObject: legacyObject))
check(legacy.streak == nil && legacy.session == streakQuiz.session && legacy.reviews == streakQuiz.reviews && legacy.quizCount == 2, "Older progress loads without resetting existing data")
print("Passed streak completion, same-day deduplication, missed days, DST, year boundaries, rollback, persistence and legacy migration checks.")


var growthState = LearningState()
check(growthState.currentGarden.totalReviews == 0 && growthState.currentGarden.stage == 0, "Garden starts as a seedling")
growthState.reviews[a.id.uuidString] = WordReview(due: reviewTime, intervalDays: 1, rating: .hard, reviewCount: 4)
check(growthState.currentGarden.totalReviews == 4, "Existing review counts seed growth")
growthState.start(words: [a], at: reviewTime)
check(!growthState.finishQuestion(word: a, words: [a], at: reviewTime) && growthState.currentGarden.totalReviews == 4, "Unanswered questions do not grow tree")
check(answer(&growthState, a, .easy, at: reviewTime), "Answer accepted")
check(growthState.currentGarden.totalReviews == 5 && growthState.currentGarden.stage == 1, "One accepted review advances one milestone without double counting migration")
check(!growthState.finishQuestion(word: a, words: [a], at: reviewTime) && growthState.currentGarden.totalReviews == 5, "Duplicate taps cannot inflate garden")
growthState.reconcile(words: [])
check(growthState.currentGarden.totalReviews == 5, "Deleting words preserves lifetime growth")
check(growthState.currentStreak(at: reviewTime.addingTimeInterval(86400 * 3), calendar: calendar) == 0 && growthState.currentGarden.stage == 1, "Missed study days do not shrink tree")
for (index, value) in GardenProgress.milestones.enumerated() {
 let milestone = GardenProgress(totalReviews: value)
 check(milestone.stage == index && milestone.nextMilestone > value, "Growth milestone boundary")
}
let savedGarden = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(growthState))
check(savedGarden == growthState, "Garden persists with learning progress")
var oldGardenObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(learning)) as! [String: Any]
oldGardenObject.removeValue(forKey: "garden")
var oldGarden = try JSONDecoder().decode(LearningState.self, from: JSONSerialization.data(withJSONObject: oldGardenObject))
let oldReviewTotal = oldGarden.reviews.values.reduce(0) { $0 + $1.reviewCount }
oldGarden.reconcile(words: [])
check(oldGarden.currentGarden.totalReviews == oldReviewTotal, "Migration captures history before filtering deleted words")
print("Passed garden milestones, review counting, migration, duplicate protection, persistence and permanent growth checks.")


for (total, tree, reviews, grown) in [(0,1,0,0),(99,1,99,0),(100,1,100,1),(101,2,1,1),(249,2,149,1),(250,2,150,2),(251,3,1,2),(450,3,200,3),(451,4,1,3)] {
 let orchard = GardenProgress(totalReviews: total)
 check(orchard.treeNumber == tree && orchard.treeReviews == reviews && orchard.completedTrees == grown, "Orchard completion and next-tree boundaries")
 check(orchard.fraction >= 0 && orchard.fraction <= 1, "Tree progress stays bounded")
}
check(GardenProgress.goal(for: 1) == 100 && GardenProgress.goal(for: 2) == 150 && GardenProgress.goal(for: 3) == 200, "Tree goals increase gently")
check(GardenProgress.stages(for: 1) == [0,5,15,30,60,100], "First tree keeps all existing milestones")
check(GardenProgress.stages(for: 2) == [0,8,23,45,90,150], "Later stage thresholds scale to their tree")
let hugeOrchard = GardenProgress(totalReviews: 2_000_000_000)
check(hugeOrchard.completedTrees > 1000 && hugeOrchard.treeGoal > 100 && hugeOrchard.nextMilestone > hugeOrchard.totalReviews, "Orchard continues far beyond initial trees without a fixed cap")
let olderGarden = try JSONDecoder().decode(GardenProgress.self, from: Data("{\"totalReviews\":251}".utf8))
check(olderGarden.treeNumber == 3 && olderGarden.completedTrees == 2, "Existing lifetime totals automatically populate the orchard")
print("Passed endless orchard goals, scaled stages, exact completion boundaries, large totals and legacy migration checks.")

let orderedFamilies: [TreeFamily] = [.upright, .weeping, .twisted, .wideCanopy, .twinTrunks, .ancient]
check(TreeFamily.allCases == orderedFamilies, "Families follow requested difficulty order")
for (index, family) in orderedFamilies.enumerated() {
    let first = index * 5 + 1
    for tree in first...(first + 4) { check(TreeFamily.family(for: tree) == family, "Five trees per family") }
    check(TreeFamily.family(for: first + 30) == family, "Families repeat in harder cycles")
    let unlocked = GardenProgress(totalReviews: GardenProgress.start(of: first) + (first == 1 ? 0 : 1))
    check(unlocked.treeNumber == first && unlocked.family == family, "Family unlock boundary")
    if first > 1 {
        check(GardenProgress(totalReviews: GardenProgress.start(of: first)).treeNumber == first - 1, "Completed previous tree remains visible until next review")
        check(GardenProgress.goal(for: first) > GardenProgress.goal(for: first - 5), "Later families require more reviews")
    }
}
for number in 1...90 {
    let art = TreeDesign.make(number: number)
    check(art == TreeDesign.make(number: number), "Tree design is stable across launches")
    check(art != TreeDesign.make(number: number + 30), "New cycles bring new designs")
    let points = (art.trunks + art.branches + art.roots).flatMap { [$0.a,$0.b,$0.c,$0.d] }
    check(points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.x > 0 && $0.x < 300 && $0.y >= 0 && $0.y < 230 }, "All tree geometry fits canvas")
    check(art.family == .ancient ? !art.roots.isEmpty && art.hollow != nil : art.roots.isEmpty && art.hollow == nil, "Ancient trees have roots and hollow")
}
check(TreeDesign.make(number: 21).trunks.count == 2, "Twin trunks have two main trunks")
check(GardenProgress.stages(for: 1) == [0,5,15,30,60,100], "First tree remains easy")
check(GardenProgress(totalReviews: 25000).cycle == 2, "Progress continues beyond first thirty trees")
print("Passed family order, unlock boundaries, endless cycles, stable distinct geometry and progress preservation checks.")

check(ArabicCopy.translation("Today’s word") == "كلمة اليوم", "Daily heading has Arabic label")
for label in ["Home","My words","Quiz","Settings","Your progress","Progress","Preview tree","Show hint","Correct!","Not quite.","Next word","See results","Correct","With hint","Missed","Quiz complete!","Save","Cancel","Widget size","Style colour","Words saved","Lifetime reviews"] {
    check(ArabicCopy.translation(label) != nil, "Main controls have Arabic copy")
}
check(ArabicCopy.translation("Tree 26 · Ancient Roots · In bloom") == "الشجرة 26 · عتيقة الجذور · مزهرة", "Tree families and stages translate together")
check(ArabicCopy.translation("5 / 100 reviews for this tree · Next growth in 10") == "5 / 100 مراجعة لهذه الشجرة · النمو التالي بعد 10 مراجعة", "Review progress translates without changing numbers")
check(ArabicCopy.translation("2 of 5 correct") == "2 من 5 صحيحة", "Quiz result translation preserves counts")
check(ArabicCopy.translation("Streak: 1 day") == "المواظبة: يوم واحد", "Streak singular is Arabic")
check(ArabicCopy.translation("Streak: 2 days") == "المواظبة: يومان", "Streak dual is Arabic")
check(ArabicCopy.translation("resilient") == nil && ArabicCopy.translation("She stayed resilient during a difficult year.") == nil, "Vocabulary is not UI copy")
check(ArabicCopy.accessible("Pronounce serene").contains("استمع إلى نطق serene"), "Pronunciation accessibility is bilingual")
print("Passed bilingual headings, navigation, controls, review counters, tree labels, results and vocabulary separation checks.")

let oldLanguageSettings = try JSONDecoder().decode(WidgetSettings.self, from: Data(##"{"preferredSize":"large","backgroundHex":"#167367"}"##.utf8))
check(oldLanguageSettings.language == .english && oldLanguageSettings.preferredSize == .large && oldLanguageSettings.backgroundHex == "#167367", "Old settings gain English without losing colour or size")
var arabicLanguageSettings = oldLanguageSettings
arabicLanguageSettings.language = .arabic
let restoredLanguageSettings = try JSONDecoder().decode(WidgetSettings.self, from: JSONEncoder().encode(arabicLanguageSettings))
check(restoredLanguageSettings == arabicLanguageSettings, "Language persists with widget settings")
let unknownLanguageSettings = try JSONDecoder().decode(WidgetSettings.self, from: Data(##"{"preferredSize":"large","backgroundHex":"#167367","language":"unknown"}"##.utf8))
check(unknownLanguageSettings.language == .english && unknownLanguageSettings.preferredSize == .large, "Unknown language preserves settings")
check(InterfaceLanguage.english.text("Your progress") == "Your progress", "English only labels")
check(InterfaceLanguage.arabic.text("Your progress") == "تقدّمك", "Arabic only labels")
check(InterfaceLanguage.arabic.isArabic && !InterfaceLanguage.english.isArabic, "Language controls direction")
check(InterfaceLanguage.arabic.text("resilient") == "resilient", "Vocabulary remains unchanged")
check(InterfaceLanguage.arabic.text("34 / 100 reviews for this tree · Next growth in 26") == "34 / 100 مراجعة لهذه الشجرة · النمو التالي بعد 26 مراجعة", "Review counters translate")
print("Passed language migration, persistence, single-language labels and direction checks.")

let configuredGroup = "group.com.azmi.vocalima"
let grantedGroup = "group.TEAM123.com.azmi.vocalima"
let profilePlist = try PropertyListSerialization.data(
    fromPropertyList: ["Entitlements": ["com.apple.security.application-groups": [grantedGroup]]], format: .xml, options: 0)
let signedProfile = Data([0x30, 0x82, 0x00, 0xff]) + profilePlist + Data([0x00, 0xa0, 0xff])
check(WordStorage.provisionedGroups(in: signedProfile) == [grantedGroup], "Read renamed group from a signed profile")
check(WordStorage.provisionedGroups(in: Data()).isEmpty, "Missing profile grants no groups")
check(WordStorage.provisionedGroups(in: Data("<?xml broken".utf8)).isEmpty, "Damaged profile grants no groups")
check(WordStorage.candidateGroups(configured: configuredGroup, signed: [], provisioned: [grantedGroup])
    == [configuredGroup, grantedGroup], "Configured group is tried before a renamed one")
check(WordStorage.candidateGroups(configured: configuredGroup, signed: [configuredGroup + ".T"], provisioned: [configuredGroup + ".T"])
    == [configuredGroup + ".T", configuredGroup], "AltStore group stays first without duplicates")
print("Passed App Group discovery checks.")
