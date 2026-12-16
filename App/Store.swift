import SwiftUI
import CryptoKit
import LocalAuthentication
import Security
import UniformTypeIdentifiers
import UIKit

private enum DeviceKey {
    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Schliessfach") + ".vault",
         kSecAttrAccount as String: "device-key-v1"]
    }

    static func fetch(context: LAContext, allowCreation: Bool) throws -> SymmetricKey {
        var lookup = query
        lookup[kSecUseAuthenticationContext as String] = context
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess {
            guard let data = result as? Data, data.count == 32 else { throw VaultError.invalidData }
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else { throw securityError(status) }
        guard allowCreation else { throw VaultError.missingKey }
        guard let acl = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                        .userPresence, nil) else { throw VaultError.missingKey }
        let key = SymmetricKey(size: .bits256)
        var addition = query
        addition[kSecAttrAccessControl as String] = acl
        addition[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        let added = SecItemAdd(addition as CFDictionary, nil)
        guard added == errSecSuccess else { throw securityError(added) }
        return key
    }

    static func securityError(_ status: OSStatus) -> NSError {
        NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Schlüsselbundzugriff fehlgeschlagen (\(status))."])
    }
}

@MainActor
final class VaultStore: ObservableObject {
    @Published private(set) var unlocked = false
    @Published private(set) var opening = false
    @Published private(set) var entries: [Login] = []
    @Published var message: String?
    private var key: SymmetricKey?
    private var context: LAContext?

    private func vaultURL() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        var folder = base.appendingPathComponent("Schliessfach", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent("vault.sf")
    }

    static func readLimited(_ url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var bytes = Data()
        while bytes.count <= VaultFormat.maxBytes {
            let chunk = try handle.read(upToCount: min(65536, VaultFormat.maxBytes + 1 - bytes.count))
            guard let chunk, !chunk.isEmpty else { return bytes }
            bytes.append(chunk)
        }
        throw VaultError.tooLarge
    }

    func unlock() async {
        guard !opening, !unlocked else { return }
        let auth = LAContext()
        auth.localizedReason = "Dein Schließfach öffnen"
        context = auth
        opening = true
        defer {
            auth.invalidate()
            if context === auth { context = nil; opening = false }
        }
        do {
            let approved = try await auth.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: auth.localizedReason)
            guard approved, context === auth else { return }
            let url = try vaultURL()
            let filenames = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
            let exists = filenames.contains(url.lastPathComponent)
            let data = exists ? try Self.readLimited(url) : nil
            let fetched = try await Task.detached(priority: .userInitiated) {
                try DeviceKey.fetch(context: auth, allowCreation: !exists)
            }.value
            guard context === auth else { return }
            let values: [Login]
            if let data { values = try VaultFormat.open(data, key: fetched, purpose: .device) }
            else {
                values = []
                try VaultFormat.seal(values, key: fetched, purpose: .device)
                    .write(to: url, options: [.atomic, .completeFileProtection])
            }
            key = fetched
            entries = values
            unlocked = true
        } catch {
            guard context === auth else { return }
            if let error = error as? LAError, [.userCancel, .systemCancel, .appCancel].contains(error.code) { return }
            message = error.localizedDescription
        }
    }

    func lock() {
        context?.invalidate()
        context = nil
        opening = false
        unlocked = false
        entries.removeAll()
        key = nil
        message = nil
    }

    private func commit(_ values: [Login]) throws {
        guard unlocked, let key else { throw VaultError.locked }
        let url = try vaultURL()
        try VaultFormat.seal(values, key: key, purpose: .device)
            .write(to: url, options: [.atomic, .completeFileProtection])
        entries = values
    }

    func save(_ entry: Login) throws {
        guard entry.isValid else { throw VaultError.invalidEntry }
        var values = entries
        if let index = values.firstIndex(where: { $0.id == entry.id }) { values[index] = entry }
        else { values.append(entry) }
        try commit(values)
    }

    func remove(_ id: UUID) throws { try commit(entries.filter { $0.id != id }) }

    func export(using backupKey: SymmetricKey) throws -> Data {
        guard unlocked else { throw VaultError.locked }
        return try VaultFormat.seal(entries, key: backupKey, purpose: .backup)
    }

    func restore(from url: URL, code: String) throws -> Int {
        guard unlocked else { throw VaultError.locked }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let restored = try VaultFormat.open(Self.readLimited(url), key: VaultFormat.recoveryKey(code), purpose: .backup)
        let existing = Set(entries.map(\.id))
        let newEntries = restored.filter { !existing.contains($0.id) }
        if !newEntries.isEmpty { try commit(entries + newEntries) }
        return newEntries.count
    }
}

@MainActor
func copyTemporarily(_ value: String) {
    UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: value]],
                                  options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(30)])
}
