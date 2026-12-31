import CryptoKit
import LocalAuthentication

// Only the public key is needed to file a dictation. One Secure Enclave
// operation recovers the reading key for the lifetime of the open sheet.
struct HistoryLock: Codable, Equatable, Sendable {
  typealias Reader = Curve25519.KeyAgreement.PrivateKey
  typealias DeviceKey = SecureEnclave.P256.KeyAgreement.PrivateKey
  enum Problem: Error { case unavailable, damaged }
  // Older envelopes have no version and allowed the login password.
  private let version: Int?
  var needsUpgrade: Bool { version == nil }
  private static func keyInfo(_ version: Int?) -> Data {
    Data("Cricket Recents key v\(version ?? 1)".utf8)
  }
  private static let entryInfo = Data("Cricket Recents transcript v1".utf8)
  private let device: Data
  private let encapsulation: Data
  private let wrapped: Data
  private let writer: Data

  static func create() throws -> Self {
    guard SecureEnclave.isAvailable,
      let access = SecAccessControlCreateWithFlags(
        nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        [.privateKeyUsage, .biometryCurrentSet], nil)
    else { throw Problem.unavailable }
    let key = try DeviceKey(accessControl: access)
    return try Self(device: key.dataRepresentation, publicKey: key.publicKey)
  }

  init(device: Data, publicKey: P256.KeyAgreement.PublicKey, version: Int? = 2) throws {
    self.version = version
    let reader = Reader()
    writer = reader.publicKey.rawRepresentation
    self.device = device
    var sender = try HPKE.Sender(
      recipientKey: publicKey, ciphersuite: .P256_SHA256_AES_GCM_256, info: Self.keyInfo(version))
    encapsulation = sender.encapsulatedKey
    wrapped = try sender.seal(reader.rawRepresentation, authenticating: writer)
  }

  func unlock(_ context: LAContext) throws -> Reader {
    try unwrap(DeviceKey(dataRepresentation: device, authenticationContext: context))
  }

  func unwrap<Key: HPKEDiffieHellmanPrivateKey>(_ key: Key) throws -> Reader
  where Key.PublicKey == P256.KeyAgreement.PublicKey {
    guard version == nil || version == 2 else { throw Problem.damaged }
    var recipient = try HPKE.Recipient(
      privateKey: key, ciphersuite: .P256_SHA256_AES_GCM_256,
      info: Self.keyInfo(version), encapsulatedKey: encapsulation)
    let reader = try Reader(rawRepresentation: recipient.open(wrapped, authenticating: writer))
    guard reader.publicKey.rawRepresentation == writer else { throw Problem.damaged }
    return reader
  }

  func matches(_ reader: Reader) -> Bool { reader.publicKey.rawRepresentation == writer }

  func seal(_ body: Data) throws -> Data {
    let key = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: writer)
    var sender = try HPKE.Sender(
      recipientKey: key, ciphersuite: .Curve25519_SHA256_ChachaPoly, info: Self.entryInfo)
    return sender.encapsulatedKey + (try sender.seal(body))
  }

  static func open(_ body: Data, using reader: Reader) throws -> Data {
    // Curve25519 HPKE encapsulations are 32 bytes, followed by the sealed message.
    guard body.count >= 48 else { throw Problem.damaged }
    var recipient = try HPKE.Recipient(
      privateKey: reader, ciphersuite: .Curve25519_SHA256_ChachaPoly,
      info: entryInfo, encapsulatedKey: body.prefix(32))
    return try recipient.open(Data(body.dropFirst(32)))
  }
}
