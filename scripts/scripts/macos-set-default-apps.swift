// Uses AppKit and Uniform Type Identifiers to set and verify the chosen handlers.
import AppKit
import CoreServices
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

let rexBundleID = "com.superlogical.rex"
let rexScriptLauncherBundleID = "software.m.dotfiles.rex-script-launcher"
let rexScriptLauncherName = "Rex Script Launcher"

let browserAndPDFAssociations: [(label: String, app: String, bundleID: String, association: Association)] = [
    ("HTTP, HTTPS and HTML", "Safari", "com.apple.Safari", .web),
    ("XHTML", "Safari", "com.apple.Safari", .fileType("public.xhtml")),
    ("PDF", "Preview", "com.apple.Preview", .fileType("com.adobe.pdf")),
]
let rexFileExtensions = ["command", "sh", "zsh", "bash", "fish", "tool"]
let associations = browserAndPDFAssociations +
    [("Unix executables", rexScriptLauncherName, rexScriptLauncherBundleID, Association.fileType("public.unix-executable"))] +
    rexFileExtensions.map { (".\($0)", rexScriptLauncherName, rexScriptLauncherBundleID, Association.fileExtension($0)) }

/// Creates and registers the per-user applet that receives Finder open events for scripts.
@MainActor
func prepareRexScriptLauncher(workspace: NSWorkspace) throws -> URL {
    guard workspace.urlForApplication(withBundleIdentifier: rexBundleID) != nil else {
        throw LauncherError(message: "Rex is not registered on this Mac. Install Rex and open it once.")
    }

    let files = FileManager.default
    let applications = files.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
    let app = applications.appendingPathComponent("\(rexScriptLauncherName).app", isDirectory: true)
    if files.fileExists(atPath: app.path) {
        guard Bundle(url: app)?.bundleIdentifier == rexScriptLauncherBundleID else {
            throw LauncherError(message: "An unrelated app already occupies \(app.path).")
        }
    } else {
        try files.createDirectory(at: applications, withIntermediateDirectories: true)
        let temporary = applications.appendingPathComponent(".rex-launcher-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: temporary, withIntermediateDirectories: false)
        defer {
            do { try files.removeItem(at: temporary) }
            catch { reportError("Could not remove temporary launcher files at \(temporary.path): \(error.localizedDescription)") }
        }
        let stagedApp = temporary.appendingPathComponent(app.lastPathComponent, isDirectory: true)
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("rex-open-script.applescript")
        try runLauncherTool("/usr/bin/osacompile", ["-o", stagedApp.path, source.path])

        let info = stagedApp.appendingPathComponent("Contents/Info.plist")
        let original = try Data(contentsOf: info)
        guard var properties = try PropertyListSerialization.propertyList(from: original, format: nil) as? [String: Any] else {
            throw LauncherError(message: "Could not read the generated launcher's Info.plist.")
        }
        properties["CFBundleIdentifier"] = rexScriptLauncherBundleID
        properties["CFBundleName"] = rexScriptLauncherName
        properties["NSAppleEventsUsageDescription"] = "The Rex Script Launcher asks Rex to open the selected executable in a local session."
        let supportedTypes = ["public.unix-executable"] + rexFileExtensions.compactMap { UTType(filenameExtension: $0)?.identifier }
        properties["CFBundleDocumentTypes"] = [[
            "CFBundleTypeName": "Shell scripts and Unix executables",
            "CFBundleTypeRole": "Shell",
            "LSHandlerRank": "Alternate",
            "LSItemContentTypes": supportedTypes,
        ]]
        try PropertyListSerialization.data(fromPropertyList: properties, format: .xml, options: 0).write(to: info, options: .atomic)
        try runLauncherTool("/usr/bin/codesign", ["--force", "--sign", "-", stagedApp.path])
        try files.moveItem(at: stagedApp, to: app)
    }

    // Register before asking AppKit to set file associations on the first run.
    let status = LSRegisterURL(app as CFURL, true)
    guard status == noErr else {
        throw LauncherError(message: "Launch Services could not register \(app.path) (\(status)).")
    }
    return app
}

/// A launcher installation error with context for the terminal or installer.
struct LauncherError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Runs a macOS build tool with fixed arguments and forwards its diagnostics.
func runLauncherTool(_ executable: String, _ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw LauncherError(message: "\(executable) exited with status \(process.terminationStatus).")
    }
}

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
    var launcher: URL?
    do { launcher = try prepareRexScriptLauncher(workspace: workspace) }
    catch {
        failed = true
        reportError("\(rexScriptLauncherName): \(error.localizedDescription)")
    }

    for (label, app, bundleID, association) in associations {
        if bundleID == rexScriptLauncherBundleID && launcher == nil { continue }
        if handlerIdentifiers(for: association, workspace: workspace).allSatisfy({ $0 == bundleID }) {
            print("Already set: \(label) → \(app)")
            continue
        }
        guard let appURL = bundleID == rexScriptLauncherBundleID ? launcher : workspace.urlForApplication(withBundleIdentifier: bundleID) else {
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
