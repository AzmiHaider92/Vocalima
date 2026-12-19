import SwiftUI
import WidgetKit

struct DailyEntry: TimelineEntry {
    let date: Date
    let word: Word?
    var settings = WidgetSettings()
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
            let settings = try WidgetSettings.load()
            // Precompute two weeks, so normal daily rotation requires neither
            // networking nor opening the app. Calendar addition respects DST.
            let entries = (0..<14).compactMap { offset -> DailyEntry? in
                guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { return nil }
                let date = offset == 0 ? now : day
                return DailyEntry(date: date, word: collection.word(for: date, calendar: calendar), settings: settings)
            }
            // Keep future daily entries for rotation, and periodically retry
            // shared settings if iOS coalesces a colour-change reload request.
            let next = now.addingTimeInterval(3600)
            completion(Timeline(entries: entries, policy: .after(next)))
        } catch {
            completion(Timeline(entries: [DailyEntry(date: now, word: nil, storageUnavailable: true)],
                                policy: .after(now.addingTimeInterval(3600))))
        }
    }

    private func currentEntry() -> DailyEntry {
        do { return DailyEntry(date: .now, word: try WordStorage.load().word(for: .now), settings: try WidgetSettings.load()) }
        catch { return DailyEntry(date: .now, word: nil, storageUnavailable: true) }
    }
}

struct DailyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyEntry

    var body: some View {
        WidgetContent(word: entry.word, settings: entry.settings, compact: family == .systemMedium,
                      storageUnavailable: entry.storageUnavailable)
        .containerBackground(entry.settings.backgroundColor, for: .widget)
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
        .description("Your daily word and Arabic meaning. كلمة يومية مع معناها بالعربية وجملة بسيطة.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
