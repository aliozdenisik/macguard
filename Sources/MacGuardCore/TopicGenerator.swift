import Foundation
import Security

public enum TopicGenerator {
    /// Generates an unguessable `ntfy.sh` topic with 128 bits of cryptographic entropy (`sf-` + 32 hex chars).
    public static func generate(byteCount: Int = 16) -> String {
        precondition(byteCount >= 16, "Topic must have at least 128 bits (16 bytes) of entropy")
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed with status \(status)")
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        return "mg-\(hex)"
    }
}
