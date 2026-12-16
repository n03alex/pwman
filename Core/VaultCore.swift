import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

struct Login: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var username = ""
    var password = ""
    var website = ""
    var notes = ""
    var favorite = false

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }
}

enum VaultError: LocalizedError {
    case invalidData, invalidCode, tooLarge, missingKey, locked, invalidEntry

    var errorDescription: String? {
        switch self {
        case .invalidData: return "Die Datei konnte nicht geöffnet werden. Prüfe Datei und Schlüssel."
        case .invalidCode: return "Der Wiederherstellungsschlüssel muss 64 Hexadezimalzeichen enthalten."
        case .tooLarge: return "Diese Daten überschreiten die Größenbegrenzung von 16 MiB."
        case .missingKey: return "Der Geräteschlüssel fehlt. Die Tresordatei wurde beibehalten. Ein verschlüsseltes Backup kann auf einer neuen Installation geöffnet werden."
        case .locked: return "Entsperre zuerst dein Schließfach."
        case .invalidEntry: return "Gib einen Titel und ein Passwort ein."
        }
    }
}

enum VaultFormat {
    enum Purpose: String { case device = "SF.device.1", backup = "SF.backup.1" }
    static let maxBytes = 16 * 1024 * 1024

    static func seal(_ entries: [Login], key: SymmetricKey, purpose: Purpose) throws -> Data {
        guard entries.allSatisfy(\.isValid), Set(entries.map(\.id)).count == entries.count else {
            throw VaultError.invalidData
        }
        let header = Data(purpose.rawValue.utf8)
        let plain = try JSONEncoder().encode(entries)
        guard plain.count + header.count + 28 <= maxBytes else { throw VaultError.tooLarge }
        let box = try AES.GCM.seal(plain, using: key, authenticating: header)
        guard let combined = box.combined else { throw VaultError.invalidData }
        return header + combined
    }

    static func open(_ data: Data, key: SymmetricKey, purpose: Purpose) throws -> [Login] {
        let header = Data(purpose.rawValue.utf8)
        guard data.count <= maxBytes else { throw VaultError.tooLarge }
        guard data.starts(with: header) else { throw VaultError.invalidData }
        do {
            let box = try AES.GCM.SealedBox(combined: data.dropFirst(header.count))
            let plain = try AES.GCM.open(box, using: key, authenticating: header)
            let entries = try JSONDecoder().decode([Login].self, from: plain)
            guard entries.allSatisfy(\.isValid), Set(entries.map(\.id)).count == entries.count else {
                throw VaultError.invalidData
            }
            return entries
        } catch { throw VaultError.invalidData }
    }

    static func recoveryCode(_ key: SymmetricKey) -> String {
        key.withUnsafeBytes { bytes in
            stride(from: 0, to: bytes.count, by: 4).map { offset in
                bytes[offset..<min(offset + 4, bytes.count)].map { String(format: "%02X", $0) }.joined()
            }.joined(separator: "-")
        }
    }

    static func recoveryKey(_ code: String) throws -> SymmetricKey {
        let digits = Array(code.utf8.filter { ![9, 10, 13, 32, 45].contains($0) })
        guard digits.count == 64 else { throw VaultError.invalidCode }
        var bytes = Data()
        for index in stride(from: 0, to: 64, by: 2) {
            let pair = String(decoding: digits[index...index + 1], as: UTF8.self)
            guard pair.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
                  let value = UInt8(pair, radix: 16) else { throw VaultError.invalidCode }
            bytes.append(value)
        }
        return SymmetricKey(data: bytes)
    }
}

enum PasswordGenerator {
    static func make(length: Int = 24, symbols: Bool = true) -> String {
        var groups = ["abcdefghijklmnopqrstuvwxyz", "ABCDEFGHIJKLMNOPQRSTUVWXYZ", "0123456789"]
        if symbols { groups.append("!#$%&()*+,-./:;<=>?@[]^_{|}~") }
        var rng = SystemRandomNumberGenerator()
        let alphabet = Array(groups.joined())
        var characters = groups.map { $0.randomElement(using: &rng)! }
        while characters.count < min(max(length, 12), 64) {
            characters.append(alphabet.randomElement(using: &rng)!)
        }
        characters.shuffle(using: &rng)
        return String(characters)
    }
}
