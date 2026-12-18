import SwiftUI
import PhotosUI
import ImageIO

// The filename is generated here. No user-supplied URL or Photos metadata is retained.
struct LocalPhoto: Identifiable, Equatable {
    let url: URL
    let date: Date
    var id: URL { url }

    static func folder() throws -> URL {
        let fm = FileManager.default
        var dir = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("PrivateProgress", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try dir.setResourceValues(flags)
        return dir
    }

    static func list() throws -> [LocalPhoto] {
        try FileManager.default.contentsOfDirectory(at: folder(), includingPropertiesForKeys: nil).compactMap { url in
            guard url.pathExtension == "jpg",
                  let seconds = Double(url.lastPathComponent.prefix(while: { $0 != "_" })), seconds.isFinite else { return nil }
            return LocalPhoto(url: url, date: Date(timeIntervalSince1970: seconds))
        }.sorted { $0.date < $1.date }
    }

    static func add(_ data: Data, date: Date) throws -> LocalPhoto {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1800]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary),
              let bytes = UIImage(cgImage: image).jpegData(compressionQuality: 0.9) else {
            throw LedgerError("Could not read the selected photo.")
        }
        let url = try folder().appendingPathComponent("\(date.timeIntervalSince1970)_\(UUID()).jpg")
        try bytes.write(to: url, options: [.atomic,.completeFileProtection])
        return LocalPhoto(url: url, date: date)
    }
}

struct PhotoComparison: View {
    @Environment(\.scenePhase) private var scene
    @State private var items: [LocalPhoto] = []
    @State private var pick: PhotosPickerItem?
    @State private var date = Date()
    @State private var first: URL?
    @State private var second: URL?
    @State private var deleting: LocalPhoto?
    @State private var message = ""
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(alignment: .top, spacing: 8) {
                    if !items.isEmpty { column("Before", selection: $first) }
                    if items.count > 1 { column("After", selection: $second) }
                }
                if items.isEmpty {
                    ContentUnavailableView("Private photos", systemImage: "photo.on.rectangle",
                        description: Text("Choose a date and add a photo. Add a second to compare them."))
                }
                DatePicker("Photo date", selection: $date, in: ...Date(), displayedComponents: .date)
                PhotosPicker(selection: $pick, matching: .images) {
                    Label("Add local copy", systemImage: "plus")
                }.buttonStyle(.borderedProminent).disabled(busy)
                if busy { ProgressView() }
                Text("Ledger stores resized copies on this device only. They are excluded from backups and reports. Keep your originals. Deleting an app copy leaves the original in Photos.")
                    .font(.footnote).foregroundStyle(.secondary)
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
            }.padding()
        }
        .navigationTitle("Compare photos")
        .privacySensitive()
        .overlay { if scene != .active { Color(uiColor: .systemBackground).ignoresSafeArea() } }
        .onAppear { reload() }
        .onChange(of: pick) { _, value in
            guard let value else { return }
            let chosenDate = date
            busy = true
            Task { @MainActor in
                defer { busy = false; pick = nil }
                do {
                    guard let data = try await value.loadTransferable(type: Data.self) else {
                        throw LedgerError("Photo unavailable.")
                    }
                    let photo = try LocalPhoto.add(data, date: chosenDate)
                    reload()
                    first = items.first?.url
                    second = photo.url == first ? items.last?.url : photo.url
                } catch { message = error.localizedDescription }
            }
        }
        .alert("Delete this local copy?", isPresented: Binding(get: { deleting != nil }, set: { _ in deleting = nil }),
               presenting: deleting) { photo in
            Button("Delete", role: .destructive) {
                do { try FileManager.default.removeItem(at: photo.url); reload() }
                catch { message = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
    private func reload() {
        do {
            items = try LocalPhoto.list()
            first = items.first?.url
            second = items.last?.url
            message = ""
        } catch { message = error.localizedDescription }
    }

    private func column(_ label: String, selection: Binding<URL?>) -> some View {
        VStack {
            Text(label).font(.caption.bold())
            Picker(label, selection: selection) {
                ForEach(items) { item in
                    Text(item.date.formatted(date: .abbreviated, time: .shortened)).tag(Optional(item.url))
                }
            }.labelsHidden()
            if let photo = items.first(where: { $0.url == selection.wrappedValue }) {
                if let image = UIImage(contentsOfFile: photo.url.path) {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                } else { Text("Unavailable") }
                Button("Delete", role: .destructive) { deleting = photo }
            }
        }.frame(maxWidth: .infinity)
    }
}
