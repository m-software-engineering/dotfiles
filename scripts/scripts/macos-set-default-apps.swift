// Uses AppKit and Uniform Type Identifiers to set and verify the chosen handlers.
import AppKit
import UniformTypeIdentifiers

/// Groups browser settings macOS applies together and identifies individual file types.
enum Association {
    case web
    case fileType(String)
    case fileExtension(String)

    var contentType: UTType? {
        switch self {
        case .web: return .html
        case .fileType(let identifier): return UTType(identifier)
        case .fileExtension(let extensionName): return UTType(filenameExtension: extensionName)
        }
    }
}

let associations: [(label: String, app: String, bundleID: String, association: Association)] = [
    ("HTTP, HTTPS and HTML", "Safari", "com.apple.Safari", .web),
    ("XHTML", "Safari", "com.apple.Safari", .fileType("public.xhtml")),
    ("PDF", "Preview", "com.apple.Preview", .fileType("com.adobe.pdf")),
    ("Unix executables", "WezTerm", "com.github.wez.wezterm", .fileType("public.unix-executable")),
    (".command", "WezTerm", "com.github.wez.wezterm", .fileExtension("command")),
    (".sh", "WezTerm", "com.github.wez.wezterm", .fileExtension("sh")),
    (".zsh", "WezTerm", "com.github.wez.wezterm", .fileExtension("zsh")),
    (".bash", "WezTerm", "com.github.wez.wezterm", .fileExtension("bash")),
    (".fish", "WezTerm", "com.github.wez.wezterm", .fileExtension("fish")),
    (".tool", "WezTerm", "com.github.wez.wezterm", .fileExtension("tool")),
]

/// Identifies a registered handler by its bundle identifier, including system apps in cryptexes.
func bundleIdentifier(at url: URL?) -> String? {
    url.flatMap { Bundle(url: $0)?.bundleIdentifier }
}

/// Reads all handlers affected by a single setter call.
@MainActor
func handlerIdentifiers(for association: Association, workspace: NSWorkspace) -> [String?] {
    if case .web = association {
        return ["http", "https"].map { scheme in
            let url = URL(string: "\(scheme)://example.invalid")!
            return bundleIdentifier(at: workspace.urlForApplication(toOpen: url))
        } + [bundleIdentifier(at: workspace.urlForApplication(toOpen: .html))]
    }
    guard let contentType = association.contentType else { return [nil] }
    return [bundleIdentifier(at: workspace.urlForApplication(toOpen: contentType))]
}

/// Applies and re-reads each association, continuing after a rejected or failed change.
@MainActor
func applyAssociations() async -> Int32 {
    let workspace = NSWorkspace.shared
    var failed = false

    for (label, app, bundleID, association) in associations {
        if handlerIdentifiers(for: association, workspace: workspace).allSatisfy({ $0 == bundleID }) {
            print("Already set: \(label) → \(app)")
            continue
        }
        guard let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
            failed = true
            reportError("\(label): \(app) is not registered on this Mac.")
            continue
        }
        guard let contentType = association.contentType else {
            failed = true
            reportError("\(label): macOS could not resolve the file type.")
            continue
        }
        do {
            if case .web = association {
                // The HTTP setter also updates HTTPS and HTML.
                try await workspace.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "http")
            } else {
                try await workspace.setDefaultApplication(at: appURL, toOpen: contentType)
            }
            if handlerIdentifiers(for: association, workspace: workspace).allSatisfy({ $0 == bundleID }) {
                print("Set: \(label) → \(app)")
            } else {
                failed = true
                reportError("\(label): macOS did not report \(app) as the default after the change.")
            }
        } catch {
            failed = true
            reportError("\(label): could not set \(app): \(error.localizedDescription)")
        }
    }

    return failed ? 1 : 0
}

/// Writes actionable failures separately from progress output.
func reportError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

if CommandLine.arguments.dropFirst().contains("--dry-run") {
    for (label, app, bundleID, _) in associations {
        print("[DRY] \(label) → \(app) (\(bundleID))")
    }
    print("Dry run complete. No defaults were changed.")
} else {
    print("Confirm any default app changes requested by macOS.")
    exit(await applyAssociations())
}
