import Foundation
#if canImport(CryptoKit)
import CryptoKit
#elseif os(Windows)
import WinSDK
#endif

struct Archive: Codable {
    let schema: Int
    let payload: Data
    let checksum: String
    static func hash(_ data: Data) throws -> String {
        #if canImport(CryptoKit)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #elseif os(Windows)
        // Use the Windows provider to test the exact same file format without dependencies.
        var handle: BCRYPT_ALG_HANDLE?
        let opened = "SHA256".withCString(encodedAs: UTF16.self) {
            BCryptOpenAlgorithmProvider(&handle, $0, nil, 0)
        }
        guard opened == 0, let handle else { throw LedgerError("SHA-256 unavailable.") }
        defer { _ = BCryptCloseAlgorithmProvider(handle, 0) }
        var input = Array(data)
        var bytes = [UInt8](repeating: 0, count: 32)
        guard let size = UInt32(exactly: data.count),
              BCryptHash(handle, nil, 0, &input, size, &bytes, 32) == 0 else {
            throw LedgerError("Could not verify SHA-256.")
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
        #else
        throw LedgerError("SHA-256 provider unavailable.")
        #endif
    }
    static func pack(_ journal: Journal) throws -> Data {
        try journal.validate()
        let data = try JSONEncoder().encode(journal)
        return try JSONEncoder().encode(Archive(schema: 1, payload: data, checksum: hash(data)))
    }
    func unpack() throws -> Journal {
        guard schema == 1, try Self.hash(payload) == checksum else { throw LedgerError("Unknown or damaged backup.") }
        let book = try JSONDecoder().decode(Journal.self, from: payload)
        try book.validate()
        return book
    }
}
