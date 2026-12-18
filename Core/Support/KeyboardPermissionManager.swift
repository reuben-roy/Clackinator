import AppKit
import CoreGraphics
import Foundation
import Security

@MainActor
public protocol KeyboardPermissionManaging: AnyObject {
    func preflight() -> Bool
    @discardableResult func requestAccess() -> Bool
    @discardableResult func openSystemSettings() -> Bool
}

@MainActor
public final class KeyboardPermissionManager: KeyboardPermissionManaging {
    public static let shared = KeyboardPermissionManager()

    private init() {}

    public func preflight() -> Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    public func requestAccess() -> Bool {
        CGRequestListenEventAccess()
    }

    @discardableResult
    public func openSystemSettings() -> Bool {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    static let hasTeamSignature: Bool = {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let values = info as? [String: Any] else { return false }
        return values[kSecCodeInfoTeamIdentifier as String] as? String != nil
    }()
}
