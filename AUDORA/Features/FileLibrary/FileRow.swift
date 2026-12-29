import SwiftUI

struct FileRow: View {
    let file: LibraryFile
    let onPlay: () -> Void

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 12) {
                FormatBadge(text: file.badge)
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name).font(.callout.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                    Text(file.summary).font(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                }
                Spacer()
                Image(systemName: "play.fill").foregroundStyle(Color.brandText).frame(width: 44, height: 44)
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Play \(file.fileName), \(file.summary)")
        .accessibilityAddTraits(.isButton)
    }
}
