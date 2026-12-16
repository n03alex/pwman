import XCTest
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
@testable import VaultCore

final class VaultCoreTests: XCTestCase {
    let key = SymmetricKey(size: .bits256)
    let entry = Login(title: "Postfach", username: "test@example.invalid", password: "Testpasswort 🍎")

    func testAuthenticatedRoundTripAndFreshNonce() throws {
        let data = try VaultFormat.seal([entry], key: key, purpose: .device)
        XCTAssertEqual(try VaultFormat.open(data, key: key, purpose: .device), [entry])
        XCTAssertNotEqual(data, try VaultFormat.seal([entry], key: key, purpose: .device))
        XCTAssertNil(data.range(of: Data(entry.password.utf8)))
        XCTAssertThrowsError(try VaultFormat.open(data, key: key, purpose: .backup))
        var damaged = data
        damaged[damaged.count - 1] ^= 1
        XCTAssertThrowsError(try VaultFormat.open(damaged, key: key, purpose: .device))
        XCTAssertThrowsError(try VaultFormat.open(Data(data.dropLast()), key: key, purpose: .device))
    }

    func testBackupRecoveryAndWrongKey() throws {
        let data = try VaultFormat.seal([entry], key: key, purpose: .backup)
        let code = VaultFormat.recoveryCode(key)
        let recovered = try VaultFormat.recoveryKey(code.lowercased())
        XCTAssertEqual(try VaultFormat.open(data, key: recovered, purpose: .backup), [entry])
        XCTAssertThrowsError(try VaultFormat.open(data, key: SymmetricKey(size: .bits256), purpose: .backup))
        XCTAssertThrowsError(try VaultFormat.recoveryKey(String(code.dropLast())))
        XCTAssertThrowsError(try VaultFormat.recoveryKey(String(repeating: "Z", count: 64)))
    }

    func testInvalidRecordsRejected() {
        XCTAssertThrowsError(try VaultFormat.seal([Login()], key: key, purpose: .device))
        XCTAssertThrowsError(try VaultFormat.seal([entry, entry], key: key, purpose: .backup))
    }

    func testGeneratorLengthAndClasses() {
        for length in [12, 24, 64] {
            for symbols in [true, false] {
                for _ in 0..<32 {
                    let password = PasswordGenerator.make(length: length, symbols: symbols)
                    XCTAssertEqual(password.count, length)
                    XCTAssertTrue(password.contains(where: \.isUppercase))
                    XCTAssertTrue(password.contains(where: \.isLowercase))
                    XCTAssertTrue(password.contains(where: \.isNumber))
                    XCTAssertEqual(password.contains { !$0.isLetter && !$0.isNumber }, symbols)
                }
            }
        }
    }
}
