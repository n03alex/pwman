import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

private struct EncryptedDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw VaultError.invalidData }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct BackupView: View {
    @ObservedObject var store: VaultStore
    @Environment(\.dismiss) private var dismiss
    @State private var document: EncryptedDocument?
    @State private var exportCode = ""
    @State private var savedCode = false
    @State private var importCode = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var status = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if exportCode.isEmpty {
                        Button("Backup vorbereiten", systemImage: "lock.doc") {
                            do {
                                let key = SymmetricKey(size: .bits256)
                                document = try EncryptedDocument(store.export(using: key))
                                exportCode = VaultFormat.recoveryCode(key)
                                savedCode = false
                                status = ""
                            } catch { status = error.localizedDescription }
                        }
                    } else {
                        Text("Wiederherstellungsschlüssel").font(.headline)
                        Text(verbatim: exportCode).font(.system(.body, design: .monospaced))
                        Button("Schlüssel für 30 Sekunden kopieren") { copyTemporarily(exportCode) }
                        Toggle("Schlüssel separat aufbewahrt", isOn: $savedCode)
                        Button("Backupdatei sichern", systemImage: "square.and.arrow.up") { exporting = true }
                            .disabled(!savedCode)
                    }
                } header: { Text("Exportieren") }
                footer: {
                    Text("Jeder Export hat einen eigenen Schlüssel. Bewahre ihn getrennt von der Datei auf. Für die Wiederherstellung brauchst du beides.")
                }
                Section {
                    SecureField("Wiederherstellungsschlüssel", text: $importCode)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("Backupdatei auswählen", systemImage: "folder") { importing = true }
                        .disabled((try? VaultFormat.recoveryKey(importCode)) == nil)
                } header: { Text("Wiederherstellen") }
                footer: { Text("Neue Zugänge werden ergänzt. Bereits vorhandene Zugänge mit derselben ID behalten ihren aktuellen Stand.") }
                if !status.isEmpty { Section { Text(status) } }
            }
            .navigationTitle("Verschlüsseltes Backup").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { dismiss() } }
            .fileExporter(isPresented: $exporting, document: document, contentType: .data, defaultFilename: "Schliessfach.sfbackup") { result in
                switch result {
                case .success:
                    exportCode = ""; document = nil; savedCode = false
                    status = "Backupdatei gesichert."
                case .failure(let error): status = error.localizedDescription
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let count = try store.restore(from: url, code: importCode)
                    importCode = ""
                    status = "\(count) neue Zugänge übernommen."
                } catch { status = error.localizedDescription }
            }
        }
    }
}
