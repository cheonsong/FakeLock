// 사용법: swift scripts/verify-ed-signature.swift <SUPublicEDKey> <edSignature> <파일>
// Sparkle이 업데이트를 받을 때처럼, 앱에 들어 있는 공개키로 파일의 EdDSA(ed25519) 서명을 검증해요.
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4 else {
    FileHandle.standardError.write("사용법: verify-ed-signature.swift <공개키> <서명> <파일>\n".data(using: .utf8)!)
    exit(2)
}
guard let keyData = Data(base64Encoded: args[1]), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else {
    FileHandle.standardError.write("공개키를 읽지 못했어요\n".data(using: .utf8)!)
    exit(2)
}
guard let signature = Data(base64Encoded: args[2]) else {
    FileHandle.standardError.write("서명을 읽지 못했어요\n".data(using: .utf8)!)
    exit(2)
}
guard let file = FileManager.default.contents(atPath: args[3]) else {
    FileHandle.standardError.write("파일을 읽지 못했어요: \(args[3])\n".data(using: .utf8)!)
    exit(2)
}
if key.isValidSignature(signature, for: file) {
    print("EdDSA 서명 확인: 앱의 SUPublicEDKey와 맞아요")
} else {
    FileHandle.standardError.write("EdDSA 서명이 공개키와 맞지 않아요\n".data(using: .utf8)!)
    exit(1)
}
