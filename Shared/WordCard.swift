import SwiftUI

enum WordStyle {
    static let navy = Color(red: 0.06, green: 0.13, blue: 0.23)
    static let mint = Color(red: 0.61, green: 0.89, blue: 0.77)
}

struct WordCard: View {
    let word: Word
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 18) {
            HStack {
                Image(systemName: "sun.max")
                Text("WORD OF THE DAY")
                    .font(.caption.weight(.semibold)).tracking(1.2)
                Spacer(minLength: 0)
            }
            .foregroundStyle(WordStyle.mint)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.english)
                    .font(.system(compact ? .title2 : .largeTitle, design: .serif, weight: .semibold))
                    .minimumScaleFactor(0.65).lineLimit(1)
                if !compact && !word.partOfSpeech.isEmpty {
                    Text(word.partOfSpeech).font(.caption).foregroundStyle(.white.opacity(0.65))
                }
            }

            Text(word.arabic)
                .font(compact ? .body : .title3)
                .environment(\.layoutDirection, .rightToLeft)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .lineLimit(compact ? 2 : nil)
                .environment(\.locale, Locale(identifier: "ar"))

            if !compact { Divider().overlay(.white.opacity(0.18)) }

            Text(word.example)
                .font(compact ? .subheadline : .body)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(compact ? 2 : nil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
    }
}
