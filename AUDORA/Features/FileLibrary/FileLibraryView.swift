import SwiftUI

struct FileLibraryView: View {
    @Environment(AppModel.self) private var app
    @State private var search = ""
    @State private var sort = LibrarySort.date
    @State private var selecting = false
    @State private var selected: Set<URL> = []
    @State private var renaming: LibraryFile?
    @State private var newName = ""
    @State private var deleting: [LibraryFile] = []
    @State private var exporting: LibraryFile?

    private var files: [LibraryFile] { app.library.list(search: search, sort: sort) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if app.library.files.isEmpty {
                    EmptyState(icon: "folder", title: "No files yet",
                               message: "Converted files are kept here and in the Files app, under On My iPhone, AUDORA.")
                } else {
                    PillPicker(options: LibrarySort.allCases.map { ($0, $0.name) }, selection: $sort)
                    if files.isEmpty {
                        EmptyState(icon: "magnifyingglass", title: "Nothing found", message: "No file name contains “\(search)”.")
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(files) { file in
                                row(file)
                                if file != files.last { Hairline().padding(.leading, 14) }
                            }
                        }
                        .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .screen()
        .navigationTitle("Files")
        .searchable(text: $search, prompt: "Search files")
        .refreshable { app.library.refresh() }
        .toolbar {
            if !app.library.files.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(selecting ? "Done" : "Select") {
                        selecting.toggle()
                        selected = []
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { if selecting { selectionBar } }
        .saveToFiles($exporting)
        .alert("Rename file", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") { if let renaming { app.rename(renaming, to: newName) } }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(deleting.count == 1 ? "Delete \(deleting[0].fileName)?" : "Delete \(deleting.count) files?",
                            isPresented: Binding(get: { !deleting.isEmpty }, set: { if !$0 { deleting = [] } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                app.delete(deleting)
                selecting = false
                selected = []
            }
        } message: { Text("This can’t be undone. Your original videos and audio are not touched.") }
    }

    private func row(_ file: LibraryFile) -> some View {
        HStack(spacing: 0) {
            Button {
                if selecting { selected.formSymmetricDifference([file.url]) } else { app.play(file.url, in: files) }
            } label: {
                HStack(spacing: 12) {
                    if selecting {
                        Image(systemName: selected.contains(file.url) ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(Color.brandText)
                    }
                    FormatBadge(text: file.badge)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.name).font(.callout.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                        Text(file.summary).font(.footnote).foregroundStyle(Color.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(selecting ? "" : "Play ")\(file.fileName), \(file.summary)")
            .accessibilityAddTraits(selected.contains(file.url) ? .isSelected : [])
            if !selecting { menu(file) }
        }
    }

    private func menu(_ file: LibraryFile) -> some View {
        Menu {
            Button { app.play(file.url, in: files) } label: { Label("Play", systemImage: "play") }
            ShareLink(item: file.url)
            Button { exporting = file } label: { Label("Save to Files", systemImage: "folder") }
            Button { newName = file.name; renaming = file } label: { Label("Rename", systemImage: "pencil") }
            Button { app.reuse(file, trim: true) } label: { Label("Trim", systemImage: "scissors") }
            Button { app.reuse(file, trim: false) } label: { Label("Convert", systemImage: "arrow.left.arrow.right") }
            Button(role: .destructive) { deleting = [file] } label: { Label("Delete", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis").foregroundStyle(Color.muted).frame(width: 48, height: 64).contentShape(Rectangle())
        }
        .accessibilityLabel("More for \(file.fileName)")
    }

    private var selectionBar: some View {
        HStack {
            ShareLink(items: files.map(\.url).filter(selected.contains)) { Label("Share", systemImage: "square.and.arrow.up") }
            Spacer()
            Text(selected.count == 1 ? "1 selected" : "\(selected.count) selected").foregroundStyle(Color.muted)
            Spacer()
            Button(role: .destructive) { deleting = files.filter { selected.contains($0.url) } } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .font(.subheadline.weight(.semibold))
        .disabled(selected.isEmpty)
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
        .background(Color.card, in: Capsule())
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}
