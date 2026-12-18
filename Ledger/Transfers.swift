import SwiftUI
import UniformTypeIdentifiers

struct JSONFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let bytes: Data
    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw LedgerError("File unavailable.") }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private struct Transfer: Identifiable {
    let id = UUID()
    let next: Journal
    let original: Journal
    let preview: ImportPreview?
}

struct DataSettings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var choosing = false
    @State private var catalog = false
    @State private var sending = false
    @State private var document: JSONFile?
    @State private var filename = ""
    @State private var pending: Transfer?
    @State private var status = ""
    @State private var calculator = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Training") {
                    Toggle("Use pounds", isOn: setting(\.pounds)).disabled(store.book.draft != nil)
                    Toggle("Show RIR and RPE", isOn: setting(\.showEffort))
                    Toggle("Background rest alerts", isOn: Binding(get: { store.alerts }, set: { enabled in
                        if enabled {
                            RestAlerts.request { allowed in
                                store.setAlerts(allowed)
                                if !allowed { status = "Notifications unavailable. Rest timers still work in the app." }
                            }
                        } else { store.setAlerts(false) }
                    }))
                    Button("Exercise library") { catalog = true }
                    Button("Plate calculator") { calculator = true }
                }
                Section {
                    Button("Import Iron or restore Ledger", systemImage: "tray.and.arrow.down") { choosing = true }
                        .disabled(store.book.draft != nil)
                    Button("Export journal backup", systemImage: "square.and.arrow.up") {
                        export("Ledger-backup") { try Archive.pack(store.book) }
                    }
                    if let url = store.recovery, FileManager.default.fileExists(atPath: url.path) {
                        Button("Preview pre-transfer checkpoint") { load(url) }.disabled(store.book.draft != nil)
                    }
                } header: { Text("Your data") } footer: {
                    Text("Finish your session before importing. Choose Iron’s Backup (.ironbackup) for plans and custom exercises. Keep the original file. Ledger backups include measurements and imported weight, but exclude photos. They are unencrypted. Choose a protected destination.")
                }
                Section {
                    NavigationLink("Export for AI") {
                        ReportPreview { data in export("Ledger-report") { data } }
                    }
                }
                if !status.isEmpty { Section { Text(status) } }
                Section("About") {
                    Text("Ledger 0.1 · Built on Iron by Karim Abou Zeid. GPLv3.")
                }
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: $catalog) { Library() }
            .sheet(isPresented: $calculator) { Plates() }
            .sheet(item: $pending) { item in
                TransferReview(transfer: item) {
                    guard store.book == item.original else {
                        status = "Journal changed. Preview again."
                        pending = nil
                        return
                    }
                    if store.change(checkpoint: true, { $0 = item.next }) {
                        status = "Saved · \(item.next.history.count) workouts in history."
                    } else { status = store.error ?? "Couldn’t save." }
                    pending = nil
                }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.data]) { result in
                switch result {
                case .success(let url): load(url)
                case .failure(let error): status = error.localizedDescription
                }
            }
            .fileExporter(isPresented: $sending, document: document, contentType: .json, defaultFilename: filename) { result in
                if case .failure(let error) = result { status = error.localizedDescription }
                else { status = "Export saved." }
                document = nil
            }
        }
    }

    private func setting(_ path: WritableKeyPath<Settings,Bool>) -> Binding<Bool> {
        Binding(get: { store.book.settings[keyPath: path] }, set: { value in
            store.change { $0.settings[keyPath: path] = value }
        })
    }
    private func export(_ name: String, _ build: () throws -> Data) {
        do {
            document = JSONFile(bytes: try build())
            filename = name
            sending = true
        } catch { status = error.localizedDescription }
    }
    private func load(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let limit = 64 * 1024 * 1024
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            guard let data = try handle.read(upToCount: limit + 1), data.count <= limit else {
                throw LedgerError("File is empty or exceeds 64 MB.")
            }
            if let archive = try? JSONDecoder().decode(Archive.self, from: data) {
                pending = Transfer(next: try archive.unpack(), original: store.book, preview: nil)
            } else {
                let preview = try ImportPreview(data: data, fingerprint: Archive.hash(data), current: store.book)
                if preview.repeated { status = "This exact file was already imported."; return }
                pending = Transfer(next: preview.result, original: store.book, preview: preview)
            }
        } catch { status = "No changes made. \(error.localizedDescription)" }
    }
}

private struct TransferReview: View {
    @Environment(\.dismiss) var dismiss
    let transfer: Transfer
    let apply: () -> Void
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            List {
                if let preview = transfer.preview {
                    Section("Iron import") {
                        Text("\(preview.added) new sessions · \(preview.sets) sets")
                        Text("\(preview.templates) new templates · \(preview.unknown) unresolved exercise entries")
                        Text("\(preview.zeroReps) zero-rep results found. Excluded from strength estimates.")
                        Text("Keep local copies of \(preview.overlaps.count) matching IDs or start times and \(preview.conflicts) catalog or routine conflicts. Cancel to review the files first.")
                        Text("Imported load conventions remain unspecified. Plans are ordered suggestions without rest days.")
                    }
                    Section("Skipped sessions") {
                        ForEach(preview.overlaps.indices, id: \.self) { Text(preview.overlaps[$0]) }
                    }
                } else {
                    Section("Full replacement") {
                        Text("Replace \(transfer.original.history.count) sessions, settings and progress with \(transfer.next.history.count) sessions and all data in the backup.")
                    }
                }
                Section {
                    Text("The previous journal will be saved locally, replacing the last checkpoint. Export a separate backup for longer retention.")
                    Button(transfer.preview == nil ? "Replace journal…" : "Import and keep local matches…") {
                        confirm = true
                    }
                }
            }.navigationTitle("Review data")
                .toolbar { Button("Cancel") { dismiss() } }
                .confirmationDialog("Apply these changes?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Apply", role: .destructive, action: apply)
                }
        }
    }
}

struct Plates: View {
    @EnvironmentObject var store: Store
    @State private var target: Double?
    @State private var bar: Double?
    var body: some View {
        NavigationStack {
            Form {
                NumberBox(title: "Target \(store.symbol)", number: $target)
                NumberBox(title: "Bar \(store.symbol)", number: $bar)
                if let target, let bar, target >= bar, bar >= 0, target < 100000 {
                    let sizes = store.book.settings.pounds ? [45.0,35,25,10,5,2.5] : [25.0,20,15,10,5,2.5,1.25]
                    Section("Each side · unlimited pairs") {
                        Text(plateList((target - bar) / 2, sizes))
                    }
                }
            }.navigationTitle("Plates").onAppear { bar = store.unit.barbellWeight }
        }
    }
    private func plateList(_ load: Double, _ sizes: [Double]) -> String {
        var left = load
        var list: [String] = []
        for size in sizes {
            let n = Int(left / size)
            if n > 0 { list.append("\(n) × \(size.short)"); left -= Double(n) * size }
        }
        if left > 0 { list.append("Unfilled: \(left.short) \(store.symbol)") }
        return list.isEmpty ? "Empty bar" : list.joined(separator: "\n")
    }
}
