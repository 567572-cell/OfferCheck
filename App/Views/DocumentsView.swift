import SwiftUI
import PhotosUI

struct DocumentsView: View {
    @EnvironmentObject var docs: DocumentsStore
    @EnvironmentObject var settings: SettingsStore
    @State private var pickerItem: PhotosPickerItem?
    @State private var pending: PendingDoc?

    struct PendingDoc: Identifiable {
        let id = UUID()
        var image: UIImage
        var title = ""
        var expiry: Date?
        var reading = true
    }

    var body: some View {
        NavigationStack {
            List {
                if docs.docs.isEmpty {
                    Text("Add your driving licence, insurance, right-to-work and other papers. They stay on this phone.")
                        .foregroundStyle(.secondary)
                }
                ForEach(docs.docs.sorted { ($0.expiry ?? .distantFuture) < ($1.expiry ?? .distantFuture) }) { doc in
                    NavigationLink { DocumentDetail(doc: doc) } label: { DocRow(doc: doc) }
                }
                Section {
                    Stepper(value: $settings.s.docReminderDays, in: 1...90) {
                        Text("Remind me \(settings.s.docReminderDays) days before expiry")
                    }
                }
            }
            .offerCheckNav("Papers")
            .toolbar {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("Add", systemImage: "plus")
                }
            }
            .onChange(of: pickerItem) { item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        pending = PendingDoc(image: img)
                        DocumentsStore.suggestExpiry(from: img) { date in
                            pending?.expiry = date
                            pending?.reading = false
                        }
                    }
                    pickerItem = nil
                }
            }
            .sheet(item: $pending) { _ in
                if let binding = Binding($pending) {
                    AddDocSheet(pending: binding) {
                        let p = binding.wrappedValue
                        docs.add(title: p.title.isEmpty ? "Document" : p.title, image: p.image,
                                 expiry: p.expiry, reminderDays: settings.s.docReminderDays)
                        pending = nil
                    } onCancel: { pending = nil }
                }
            }
        }
    }
}

struct DocRow: View {
    let doc: DriverDocument
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(doc.title).font(.headline)
            if let e = doc.expiry {
                let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()),
                                                           to: Calendar.current.startOfDay(for: e)).day ?? 0
                Text(days < 0 ? "Expired \(e.formatted(date: .abbreviated, time: .omitted))"
                              : "Expires \(e.formatted(date: .abbreviated, time: .omitted)) · \(days) days")
                    .font(.caption)
                    .foregroundStyle(days < 0 ? .red : days < 30 ? .orange : .secondary)
            } else {
                Text("No expiry set").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct AddDocSheet: View {
    @Binding var pending: DocumentsView.PendingDoc
    var onSave: () -> Void
    var onCancel: () -> Void
    @State private var hasExpiry = true

    private let presets = ["Driving licence", "Insurance", "Right to work", "ID / Passport", "Vehicle V5C", "MOT"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Image(uiImage: pending.image).resizable().scaledToFit().frame(maxHeight: 220)
                }
                Section("Name") {
                    TextField("e.g. Insurance", text: $pending.title)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(presets, id: \.self) { p in
                            Button(p) { pending.title = p }.buttonStyle(.bordered).font(.caption)
                        } }
                    }
                }
                Section {
                    Toggle("Has an expiry date", isOn: $hasExpiry)
                    if hasExpiry {
                        if pending.reading {
                            HStack { ProgressView(); Text("Reading date from document…") }
                        } else {
                            DatePicker("Expires", selection: Binding(
                                get: { pending.expiry ?? Date() },
                                set: { pending.expiry = $0 }), displayedComponents: .date)
                        }
                    }
                } footer: {
                    Text(pending.expiry == nil || pending.reading ? "" : "Read from the document – please check it's right.")
                }
            }
            .navigationTitle("New document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if !hasExpiry { pending.expiry = nil }
                        else if pending.expiry == nil { pending.expiry = Date() }
                        onSave()
                    }
                }
            }
        }
    }
}

struct DocumentDetail: View {
    @EnvironmentObject var docs: DocumentsStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State var doc: DriverDocument

    var body: some View {
        Form {
            if let img = docs.image(for: doc) {
                Section { Image(uiImage: img).resizable().scaledToFit() }
            }
            Section {
                TextField("Name", text: $doc.title)
                DatePicker("Expires", selection: Binding(get: { doc.expiry ?? Date() }, set: { doc.expiry = $0 }),
                           displayedComponents: .date)
            }
            Section {
                ShareLink(item: docs.fileURL(for: doc)) { Label("Send", systemImage: "square.and.arrow.up") }
                Button("Delete", role: .destructive) { docs.delete(doc); dismiss() }
            }
        }
        .navigationTitle(doc.title)
        .onDisappear {
            if docs.docs.contains(where: { $0.id == doc.id }) {
                docs.update(doc, reminderDays: settings.s.docReminderDays)
            }
        }
    }
}
