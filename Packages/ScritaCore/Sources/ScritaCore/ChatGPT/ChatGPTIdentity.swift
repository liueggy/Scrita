import Foundation
#if canImport(Security)
import Security
#endif

public struct ChatGPTIdentity: Codable, Sendable, Equatable {
    public let subject: String
    public let email: String?
    public let name: String?

    private struct Header: Decodable {
        let alg: String
        let kid: String
        let crit: [String]?
    }

    private struct KeySet: Decodable {
        struct Key: Decodable {
            let kty: String
            let alg: String?
            let use: String?
            let kid: String
            let n: String?
            let e: String?
        }
        let keys: [Key]
    }

    private struct Claims: Decodable {
        struct Audience: Decodable {
            let values: [String]
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let string = try? c.decode(String.self) { values = [string] }
                else { values = try c.decode([String].self) }
            }
        }
        let iss: String
        let sub: String
        let aud: Audience
        let exp: TimeInterval
        let iat: TimeInterval
        let nbf: TimeInterval?
        let azp: String?
        let nonce: String?
        let email: String?
        let email_verified: Bool?
        let name: String?
    }

    static func validateClaims(_ data: Data, clientID: String, nonce: String?, expectedSubject: String?,
                               now: Date) throws -> Self {
        guard let claims = try? JSONDecoder().decode(Claims.self, from: data),
              claims.iss == ChatGPTAuthorization.issuer, !claims.sub.isEmpty,
              claims.aud.values.contains(clientID), claims.aud.values.count == 1 || claims.azp == clientID,
              claims.azp == nil || claims.azp == clientID,
              claims.exp > now.timeIntervalSince1970, claims.iat <= now.timeIntervalSince1970 + 60,
              claims.iat < claims.exp, (claims.nbf ?? 0) <= now.timeIntervalSince1970 + 60,
              nonce == nil || (claims.nonce == nonce && nonce?.isEmpty == false),
              expectedSubject == nil || claims.sub == expectedSubject else {
            throw ChatGPTError.invalidIdentity
        }
        return Self(subject: claims.sub, email: claims.email_verified == false ? nil : claims.email,
                    name: claims.name)
    }

    static func verify(_ compact: String, jwks: Data, clientID: String, nonce: String?,
                       expectedSubject: String?, now: Date = Date()) throws -> Self {
        #if canImport(Security)
        let parts = compact.components(separatedBy: ".")
        guard compact.utf8.count <= 65_536, parts.count == 3, !clientID.isEmpty,
              let headerBytes = Data(base64URL: parts[0]),
              let header = try? JSONDecoder().decode(Header.self, from: headerBytes),
              header.alg == "RS256", !header.kid.isEmpty, header.crit == nil,
              let body = Data(base64URL: parts[1]), let signature = Data(base64URL: parts[2]),
              let keys = try? JSONDecoder().decode(KeySet.self, from: jwks).keys.filter({ $0.kid == header.kid }),
              keys.count == 1, let key = keys.first, key.kty == "RSA",
              key.use == nil || key.use == "sig", key.alg == nil || key.alg == "RS256",
              let n = Data(base64URL: key.n ?? ""), (256...1024).contains(n.count),
              let e = Data(base64URL: key.e ?? ""), (1...8).contains(e.count) else {
            throw ChatGPTError.invalidIdentity
        }
        // SecKey accepts a PKCS#1 public key. Convert only the published JWK's
        // two unsigned integers; all signature processing stays in Security.
        let bytes = der(0x30, derInteger(n) + derInteger(e))
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA,
                                             kSecAttrKeyClass: kSecAttrKeyClassPublic]
        let signed = Data((parts[0] + "." + parts[1]).utf8)
        guard let publicKey = SecKeyCreateWithData(bytes as CFData, attributes as CFDictionary, nil),
              SecKeyVerifySignature(publicKey, .rsaSignatureMessagePKCS1v15SHA256,
                                    signed as CFData, signature as CFData, nil) else {
            throw ChatGPTError.invalidIdentity
        }
        return try validateClaims(body, clientID: clientID, nonce: nonce, expectedSubject: expectedSubject, now: now)
        #else
        throw ChatGPTError.unsupported
        #endif
    }

    #if canImport(Security)
    private static func der(_ tag: UInt8, _ body: Data) -> Data {
        let count = body.count
        let low = UInt8(truncatingIfNeeded: count)
        let size: [UInt8] = count < 128 ? [low] : (count < 256 ? [0x81, low] : [0x82, UInt8(count >> 8), low])
        return Data([tag] + size) + body
    }

    private static func derInteger(_ value: Data) -> Data {
        der(0x02, (value.first ?? 0) >= 128 ? Data([0]) + value : value)
    }
    #endif
}
