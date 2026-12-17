import SwiftUI
import WidgetKit

struct DailyEntry: TimelineEntry {
    let date: Date
    let word: Word?
    var storageUnavailable = false
}

struct DailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyEntry {
        DailyEntry(date: .now, word: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        do {
            let collection = try WordStorage.load()
            // Precompute two weeks, so normal daily rotation requires neither
            // networking nor opening the app. Calendar addition respects DST.
            let entries = (0..<14).compactMap { offset -> DailyEntry? in
                guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { return nil }
                let date = offset == 0 ? now : day
                return DailyEntry(date: date, word: collection.word(for: date, calendar: calendar))
            }
            let next = calendar.date(byAdding: .day, value: 14, to: calendar.startOfDay(for: now))!
            completion(Timeline(entries: entries, policy: .after(next)))
        } catch {
            completion(Timeline(entries: [DailyEntry(date: now, word: nil, storageUnavailable: true)],
                                policy: .after(now.addingTimeInterval(3600))))
        }
    }

    private func currentEntry() -> DailyEntry {
        do { return DailyEntry(date: .now, word: try WordStorage.load().word(for: .now)) }
        catch { return DailyEntry(date: .now, word: nil, storageUnavailable: true) }
    }
}

struct DailyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyEntry

    var body: some View {
        Group {
            if let word = entry.word {
                WordCard(word: word, compact: family == .systemMedium)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Vocalima", systemImage: "text.book.closed")
                        .font(.headline).foregroundStyle(WordStyle.mint)
                    Text(entry.storageUnavailable ? "Open Vocalima to reconnect your words." : "Your next word starts here.")
                        .font(.system(.title2, design: .serif))
                    Text(entry.storageUnavailable ? "Shared storage needs attention." : "Tap to add your first word.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(WordStyle.navy, for: .widget)
        .widgetURL(URL(string: "vocalima://today"))
    }
}

@main
struct VocalimaWidget: Widget {
    let kind = WordStorage.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyProvider()) { entry in
            DailyWidgetView(entry: entry)
        }
        .configurationDisplayName("Vocalima")
        .description("Your English word, its Arabic meaning, and a simple example.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
