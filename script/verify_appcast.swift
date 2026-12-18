import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 5 else {
    fail("Usage: swift script/verify_appcast.swift APPCAST DMG VERSION BUILD")
}

let feed = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let image = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]), options: .mappedIfSafe)
let version = CommandLine.arguments[3]
let build = CommandLine.arguments[4]
guard let info = NSDictionary(contentsOfFile: "Config/ClackinatorDirect-Info.plist"),
      let encoded = info["SUPublicEDKey"] as? String,
      let raw = Data(base64Encoded: encoded) else { fail("Missing public key") }
let key = try Curve25519.Signing.PublicKey(rawRepresentation: raw)

guard let marker = feed.range(of: Data("<!-- sparkle-signatures:\n".utf8), options: .backwards) else {
    fail("Unsigned feed")
}
let content = feed.prefix(upTo: marker.lowerBound)
let trailer = String(decoding: feed[marker.upperBound...], as: UTF8.self).split(separator: "\n")
guard trailer.count == 3, trailer[0].hasPrefix("edSignature: "),
      trailer[1] == "length: \(content.count)", trailer[2] == "-->",
      let signature = Data(base64Encoded: String(trailer[0].dropFirst("edSignature: ".count))),
      key.isValidSignature(signature, for: content) else { fail("Invalid appcast signature or length") }

let xml = try XMLDocument(data: content, options: .nodeLoadExternalEntitiesNever)
func field(_ path: String) -> String {
    guard let nodes = try? xml.nodes(forXPath: "/rss/channel/" + path),
          nodes.count == 1, let value = nodes.first?.stringValue else { fail("Missing or ambiguous \(path)") }
    return value
}
let expected = "https://github.com/reuben-roy/Clackinator/releases/download/v\(version)-build.\(build)/ClackinatorDirect-\(version).dmg"
guard field("sparkle:bundleIdentifier") == "com.clackinator.direct",
      field("item/sparkle:version") == build,
      field("item/sparkle:shortVersionString") == version,
      field("item/enclosure/@url") == expected,
      field("item/enclosure/@length") == String(image.count),
      let updateSignature = Data(base64Encoded: field("item/enclosure/@sparkle:edSignature")),
      key.isValidSignature(updateSignature, for: image) else { fail("Invalid release metadata or DMG signature") }
print("Verified signed feed and DMG for Clackinator \(version) (\(build))")
