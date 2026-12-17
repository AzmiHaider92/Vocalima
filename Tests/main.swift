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
