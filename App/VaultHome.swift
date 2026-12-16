import SwiftUI

struct VaultHome: View {
    @ObservedObject var store: VaultStore
    @State private var search = ""
    @State private var favorites = false
    @State private var add = false
    @State private var backups = false

    private var filtered: [Login] {
        store.entries.filter { item in
            (!favorites || item.favorite) && (search.isEmpty || [item.title, item.username, item.website].contains {
                $0.localizedCaseInsensitiveContains(search)
            })
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Ansicht", selection: $favorites) {
                    Text("Alle").tag(false)
                    Text("Favoriten").tag(true)
                }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                if filtered.isEmpty {
                    if store.entries.isEmpty {
                        ContentUnavailableView {
                            Label("Dein Tresor ist leer", systemImage: "lock.square.stack")
                        } description: { Text("Speichere hier deinen ersten Zugang.") }
                        actions: { Button("Zugang anlegen") { add = true } }
                    } else {
                        ContentUnavailableView("Keine Treffer", systemImage: "magnifyingglass",
                                               description: Text("Prüfe die Suche und den Favoritenfilter."))
                    }
                } else {
                    Section {
                        ForEach(filtered) { entry in
                            NavigationLink(value: entry.id) {
                                HStack(spacing: 12) {
                                    Text(String(entry.title.prefix(1)).uppercased())
                                        .font(.system(.title3, design: .serif).bold())
                                        .frame(width: 40, height: 40)
                                        .foregroundStyle(Palette.accent)
                                        .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.title).font(.headline)
                                        if !entry.username.isEmpty { Text(entry.username).font(.subheadline).foregroundStyle(.secondary) }
                                    }
                                    Spacer()
                                    if entry.favorite { Image(systemName: "star.fill").foregroundStyle(Palette.accent).accessibilityLabel("Favorit") }
                                }.padding(.vertical, 3)
                            }
                        }
                    } header: { Text("\(filtered.count) Zugänge") }
                }
            }
            .navigationTitle("Schließfach")
            .searchable(text: $search, prompt: "Titel, Benutzername, Website")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Backup verwalten", systemImage: "externaldrive") { backups = true }
                        Button("Jetzt sperren", systemImage: "lock") { store.lock() }
                    } label: { Label("Tresoroptionen", systemImage: "ellipsis.circle") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { add = true } label: { Label("Zugang anlegen", systemImage: "plus") }
                }
            }
            .navigationDestination(for: UUID.self) { id in EntryDetail(store: store, id: id) }
            .sheet(isPresented: $add) { EntryEditor(store: store, entry: Login()) }
            .sheet(isPresented: $backups) { BackupView(store: store) }
        }
    }
}

private struct EntryDetail: View {
    @ObservedObject var store: VaultStore
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false
    @State private var revealed = false
    @State private var copied = false

    var body: some View {
        if let item = store.entries.first(where: { $0.id == id }) {
            List {
                if !item.username.isEmpty { Section("Benutzername") { Text(verbatim: item.username) } }
                Section("Passwort") {
                    Text(verbatim: revealed ? item.password : "••••••••••••")
                        .font(.system(.body, design: .monospaced))
                        .accessibilityLabel(revealed ? item.password : "Passwort verborgen")
                    Button(revealed ? "Verbergen" : "Anzeigen", systemImage: revealed ? "eye.slash" : "eye") { revealed.toggle() }
                    Button(copied ? "Kopiert · 30 Sekunden gültig" : "Passwort kopieren", systemImage: "doc.on.doc") {
                        copyTemporarily(item.password)
                        copied = true
                    }
                    .task(id: copied) {
                        guard copied else { return }
                        try? await Task.sleep(for: .seconds(2))
                        if !Task.isCancelled { copied = false }
                    }
                }
                if !item.website.isEmpty { Section("Website") { Text(verbatim: item.website) } }
                if !item.notes.isEmpty { Section("Notizen") { Text(verbatim: item.notes) } }
                Button("Zugang löschen", role: .destructive) { deleting = true }
            }
            .navigationTitle(item.title)
            .toolbar { Button("Bearbeiten") { revealed = false; editing = true } }
            .sheet(isPresented: $editing) { EntryEditor(store: store, entry: item) }
            .confirmationDialog("„\(item.title)“ endgültig löschen?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Zugang löschen", role: .destructive) {
                    do { try store.remove(id); dismiss() } catch { store.message = error.localizedDescription }
                }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }
}

struct EntryEditor: View {
    @ObservedObject var store: VaultStore
    @State private var entry: Login
    @State private var length = 24
    @State private var symbols = true
    @State private var replacing = false
    @State private var errorText: String?
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool

    init(store: VaultStore, entry: Login) {
        self.store = store
        _entry = State(initialValue: entry)
        isNew = !store.entries.contains(where: { $0.id == entry.id })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Zugang") {
                    TextField("Titel", text: $entry.title)
                    TextField("Benutzername oder E-Mail", text: $entry.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Passwort", text: $entry.password)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Website (optional)", text: $entry.website)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                }
                Section("Passwortgenerator") {
                    Stepper("\(length) Zeichen", value: $length, in: 12...64)
                    Toggle("Sonderzeichen", isOn: $symbols)
                    Button("Passwort generieren", systemImage: "dice") {
                        if entry.password.isEmpty { generate() } else { replacing = true }
                    }
                }
                Section {
                    Toggle("Favorit", isOn: $entry.favorite)
                    TextField("Notizen (optional)", text: $entry.notes, axis: .vertical)
                        .lineLimit(2...8).autocorrectionDisabled()
                }
                if let errorText { Text(errorText).foregroundStyle(.red) }
            }
            .navigationTitle(isNew ? "Neuer Zugang" : "Zugang bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        do { try store.save(entry); dismiss() } catch { errorText = error.localizedDescription }
                    }.disabled(!entry.isValid)
                }
            }
            .confirmationDialog("Vorhandenes Passwort im Entwurf ersetzen?", isPresented: $replacing, titleVisibility: .visible) {
                Button("Neues Passwort einsetzen") { generate() }
            }
        }
    }

    private func generate() { entry.password = PasswordGenerator.make(length: length, symbols: symbols) }
}
