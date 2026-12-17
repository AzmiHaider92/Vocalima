import SwiftUI

enum WordStyle {
    static let navy = Color(red: 0.06, green: 0.13, blue: 0.23)
    static let mint = Color(red: 0.61, green: 0.89, blue: 0.77)
}

struct WordCard: View {
    let word: Word
    var compact = false
    var ink: Color = .white
    var accent: Color = WordStyle.mint

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 18) {
            HStack {
                Image(systemName: "sun.max")
                Text("WORD OF THE DAY")
                    .font(.caption.weight(.semibold)).tracking(1.2)
                Spacer(minLength: 0)
            }
            .foregroundStyle(accent)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.english)
                    .font(.system(compact ? .title2 : .largeTitle, design: .serif, weight: .semibold))
                    .minimumScaleFactor(0.65).lineLimit(1)
                if !compact && !word.partOfSpeech.isEmpty {
                    Text(word.partOfSpeech).font(.caption).foregroundStyle(ink.opacity(0.65))
                }
            }

            Text(word.arabic)
                .font(compact ? .body : .title3)
                .environment(\.layoutDirection, .rightToLeft)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .lineLimit(compact ? 2 : nil)
                .environment(\.locale, Locale(identifier: "ar"))

            if !compact { Divider().overlay(ink.opacity(0.18)) }

            Text(word.example)
                .font(compact ? .subheadline : .body)
                .foregroundStyle(ink.opacity(0.85))
                .lineLimit(compact ? 2 : nil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ink)
    }
}

extension WidgetSettings {
    private var rgb: (Double, Double, Double) {
        let value = UInt32(backgroundHex.dropFirst(), radix: 16) ?? 0x6250c9
        return (Double((value >> 16) & 255) / 255, Double((value >> 8) & 255) / 255, Double(value & 255) / 255)
    }
    var backgroundColor: Color {
        let (r, g, b) = rgb
        return Color(red: r, green: g, blue: b)
    }
    var textColor: Color {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = rgb
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.179 ? .black : .white
    }
}

struct WidgetContent: View {
    let word: Word?
    let settings: WidgetSettings
    var compact = true
    var storageUnavailable = false

    var body: some View {
        Group {
            if let word {
                WordCard(word: word, compact: compact, ink: settings.textColor, accent: settings.textColor.opacity(0.8))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Vocalima", systemImage: "text.book.closed").font(.headline)
                    Text(storageUnavailable ? "Open Vocalima to reconnect your words." : "Your next word starts here.")
                        .font(.system(.title2, design: .serif))
                    Text(storageUnavailable ? "Shared storage needs attention." : "Add your first word in Vocalima.")
                        .font(.subheadline).opacity(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(settings.textColor)
    }
}
