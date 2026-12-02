// Keeps API credentials in the macOS Keychain and hands them only to their consumer.
import Darwin
import Foundation
import Security

/// Identifies a generic password in the current user's macOS Keychain.
func keychainQuery(service: String, keychain: SecKeychain?) -> [String: Any] {
    var query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.m-software-engineering.m-config.api-key.\(service)",
        kSecAttrAccount as String: "api-key",
    ]
    if let keychain { query[kSecMatchSearchList as String] = [keychain] }
    return query
}

/// Reports failures without including credential data or command arguments.
func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data(("m-config-keychain: " + message + "\n").utf8))
    exit(code)
}

/// Writes or rotates one credential without removing the existing Keychain item.
func storeKey(_ data: Data, query: [String: Any], keychain: SecKeychain?) {
    var item = query
    item.removeValue(forKey: kSecMatchSearchList as String)
    if let keychain { item[kSecUseKeychain as String] = keychain }
    item[kSecValueData as String] = data
    var status = SecItemAdd(item as CFDictionary, nil)
    if status == errSecDuplicateItem {
        let update = [kSecValueData as String: data]
        status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
    }
    guard status == errSecSuccess else { fail("could not store the API key (OSStatus \(status)).") }
}

/// Replaces this process with the consumer so it alone receives the credential.
func runWithKey(query: [String: Any], environmentName: String, command: [String]) -> Never {
    var lookup = query
    lookup[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(lookup as CFDictionary, &result)
    if status == errSecItemNotFound {
        fail("API key is missing. Run the dotfiles installer to configure it.", code: 3)
    }
    guard status == errSecSuccess else { fail("could not read the API key (OSStatus \(status)).") }
    guard let data = result as? Data, let key = String(data: data, encoding: .utf8),
          !key.isEmpty, !key.contains("\0") else {
        fail("Keychain item does not contain a usable API key.")
    }
    guard setenv(environmentName, key, 1) == 0 else { fail("could not set the consumer environment.") }

    var arguments = command.map { strdup($0) }
    guard arguments.allSatisfy({ $0 != nil }) else { fail("could not prepare the consumer command.") }
    arguments.append(nil)
    _ = arguments.withUnsafeMutableBufferPointer { execvp(command[0], $0.baseAddress!) }
    fail("could not launch the consumer (errno \(errno)).", code: 127)
}

#if M_CONFIG_KEYCHAIN_TESTING
/// Opens the disposable file-based keychain without editing the user's search list.
func openKeychain(_ path: String) -> SecKeychain {
    guard path.hasPrefix("/") else { fail("the keychain path must be absolute.", code: 2) }
    var keychain: SecKeychain?
    let status = SecKeychainOpen(path, &keychain)
    guard status == errSecSuccess, let keychain else {
        fail("could not open the selected keychain (OSStatus \(status)).")
    }
    return keychain
}
#endif

var args = Array(CommandLine.arguments.dropFirst())
var keychain: SecKeychain?
#if M_CONFIG_KEYCHAIN_TESTING
if args.first == "--keychain" {
    guard args.count >= 4 else { fail("--keychain requires a path and a command.", code: 2) }
    keychain = openKeychain(args[1])
    args.removeFirst(2)
}
#endif
guard args.count >= 2, args[1].range(of: #"\A[a-z][a-z0-9-]*\z"#, options: .regularExpression) != nil else {
    fail("usage: m-config-keychain has|store <service> or run <service> <ENV_VAR> <command> [args...]", code: 2)
}
let query = keychainQuery(service: args[1], keychain: keychain)

switch args[0] {
case "has" where args.count == 2:
    var lookup = query
    lookup[kSecReturnAttributes as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(lookup as CFDictionary, &result)
    if status == errSecItemNotFound { exit(3) }
    guard status == errSecSuccess else { fail("could not check the Keychain (OSStatus \(status)).") }
case "store" where args.count == 2:
    let data = FileHandle.standardInput.readDataToEndOfFile()
    guard let key = String(data: data, encoding: .utf8), !key.isEmpty, !key.contains("\0") else {
        fail("supply a non-empty API key on standard input.", code: 2)
    }
    storeKey(data, query: query, keychain: keychain)
case "run" where args.count >= 4:
    let name = args[2]
    guard name.range(of: #"\A[A-Z][A-Z0-9_]*_API_KEY\z"#, options: .regularExpression) != nil else {
        fail("expected an environment variable ending in _API_KEY.", code: 2)
    }
    runWithKey(query: query, environmentName: name, command: Array(args.dropFirst(3)))
default:
    fail("invalid operation or arguments.", code: 2)
}
