import CryptoKit
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 4 else {
    FileHandle.standardError.write(Data("usage: verify_update_signature.swift <file> <edSignature> <SUPublicEDKey>\n".utf8))
    exit(2)
}
guard let signature = Data(base64Encoded: arguments[2]),
      let keyData = Data(base64Encoded: arguments[3]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
      let file = try? Data(contentsOf: URL(filePath: arguments[1]), options: .mappedIfSafe)
else {
    FileHandle.standardError.write(Data("verify_update_signature: unreadable file, signature or key\n".utf8))
    exit(1)
}
guard key.isValidSignature(signature, for: file) else {
    FileHandle.standardError.write(Data("verify_update_signature: the signature does not match SUPublicEDKey\n".utf8))
    exit(1)
}
print("The update signature matches SUPublicEDKey")
