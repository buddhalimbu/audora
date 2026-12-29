import SwiftUI

struct FormatBadge: View {
    let text: String

    var body: some View {
        Text(text.isEmpty ? "?" : text)
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.onLavender)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 4)
            .frame(width: 46, height: 38)
            .background(Color.lavender, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.muted)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Large segmented control used for bitrates, sorting and appearance.
struct PillPicker<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Namespace private var space

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? .white : Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 12).fill(Color.brand)
                                    .matchedGeometryEffect(id: "pill", in: space)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct InfoRow: View {
    let title: String
    let value: String
    var showsChevron = false

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(Color.muted).multilineTextAlignment(.trailing)
            if showsChevron {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.muted)
            }
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// A row that opens a menu of choices.
struct ChoiceRow<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
            }
        } label: {
            HStack {
                Text(title).foregroundStyle(Color.ink)
                Spacer(minLength: 12)
                Text(options.first { $0.value == selection }?.title ?? "").foregroundStyle(Color.muted)
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Color.muted)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(options.first { $0.value == selection }?.title ?? "")
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Color.hairline).frame(height: 1) }
}

struct NameField: View {
    @Binding var name: String
    let ext: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Save as")
            HStack {
                TextField("File name", text: $name)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("outputName")
                if !name.isEmpty {
                    Button { name = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted) }
                        .accessibilityLabel("Clear name")
                }
                Text(".\(ext)").foregroundStyle(Color.muted)
            }
            .frame(minHeight: 50)
            .padding(.horizontal, 16)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(Color.onLavender)
                .frame(width: 84, height: 84)
                .background(Color.lavender, in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.bold))
            Text(message).font(.subheadline).foregroundStyle(Color.muted).multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

/// The app’s signature: a row of sound bars.
struct WaveBars: View {
    let peaks: [Float]
    var isOn: (Int) -> Bool = { _ in true }
    var on = Color.waveOn
    var off = Color.waveOff

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty else { return }
            let step = size.width / CGFloat(peaks.count)
            let width = max(1, step * 0.62)
            for (index, peak) in peaks.enumerated() {
                let height = max(width, size.height * CGFloat(peak))
                let rect = CGRect(x: CGFloat(index) * step + (step - width) / 2,
                                  y: (size.height - height) / 2, width: width, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(isOn(index) ? on : off))
            }
        }
        .accessibilityHidden(true)
    }

    static let brand: [Float] = [22, 40, 30, 58, 44, 70, 52, 34, 62, 76, 48, 66, 38, 56, 28, 46, 64, 36, 50, 24, 40, 18, 30, 14]
        .map { $0 / 76 }
}
