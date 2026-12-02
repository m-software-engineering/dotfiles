// Gives file cleanup one auditable preview and retention policy so irreplaceable data stays recoverable.
import Darwin
import Foundation

enum Operation: String {
    case preview
    case apply
}

enum Group: String {
    case userCaches = "user-caches"
    case developerCaches = "developer-caches"
    case iosBackups = "ios-backups"
    case packageCaches = "package-caches"
    case mavenRepository = "maven-repository"

    var usesTrash: Bool { self == .iosBackups || self == .mavenRepository }

    var cachePaths: [String] {
        switch self {
        case .userCaches:
            return [
                "Library/Caches/com.apple.Safari/WebKitCache",
                "Library/Caches/com.apple.Safari/fsCachedData",
                "Library/Caches/com.apple.WebKit.Networking",
                "Library/Caches/Homebrew",
            ]
        case .developerCaches:
            return [
                "Library/Developer/Xcode/DerivedData",
                "Library/Developer/CoreSimulator/Caches",
                "Library/Caches/com.apple.dt.Xcode",
                "Library/Caches/org.swift.swiftpm",
                "Library/Caches/CocoaPods",
            ]
        case .packageCaches:
            return ["Library/Caches/pip", ".cargo/registry/cache", ".cargo/git/db", ".gradle/caches"]
        case .mavenRepository:
            return [".m2/repository"]
        case .iosBackups:
            return []
        }
    }
}

enum CleanupError: LocalizedError {
    case unsafePath(String)

    var errorDescription: String? {
        switch self {
        case .unsafePath(let path): return "Refusing to follow a symlink in \(path)."
        }
    }
}

struct Backup {
    let directory: URL
    let device: String
    let updated: Date
}

/// Resolve known paths below the home without following a symlink in any component.
func existingDirectory(_ relative: String, in home: URL) throws -> URL? {
    var directory = home
    for name in relative.split(separator: "/") {
        directory.appendPathComponent(String(name), isDirectory: true)
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: directory.path)) != nil {
            throw CleanupError.unsafePath(directory.path)
        }
        var isDirectory = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
    }
    return directory
}

/// Plan old backup recovery by device, keeping the most recent backup for each device.
func expiredBackups(in directory: URL, now: Date) throws -> [URL] {
    let entries = try FileManager.default.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
        options: [.skipsHiddenFiles]
    )
    let backups: [Backup] = try entries.compactMap { entry in
        let metadata = try entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey])
        guard metadata.isDirectory == true, metadata.isSymbolicLink != true,
              let updated = metadata.contentModificationDate else { return nil }
        let device = entry.lastPathComponent.replacingOccurrences(
            of: #"-[0-9]{8}-[0-9]{6}$"#, with: "", options: .regularExpression
        )
        return Backup(directory: entry, device: device, updated: updated)
    }
    let cutoff = now.addingTimeInterval(-180 * 24 * 60 * 60)
    let grouped = Dictionary(grouping: backups, by: \.device)
    return grouped.values.flatMap { siblings in
        siblings.sorted {
            if $0.updated == $1.updated { return $0.directory.path < $1.directory.path }
            return $0.updated > $1.updated
        }
        .dropFirst()
        .filter { $0.updated < cutoff }
        .map(\.directory)
    }.sorted { $0.path < $1.path }
}

/// Execute or display the typed plan and report failures per path.
func run(_ operation: Operation, group: Group, home: URL) throws -> Bool {
    let backupRoot = "Library/Application Support/MobileSync/Backup"
    var targets: [URL]
    if group == .iosBackups {
        guard let directory = try existingDirectory(backupRoot, in: home) else {
            print("No local iOS backups found.")
            return true
        }
        targets = try expiredBackups(in: directory, now: Date())
    } else {
        targets = try group.cachePaths.compactMap { try existingDirectory($0, in: home) }
    }
    guard !targets.isEmpty else {
        print("Nothing to clean for \(group.rawValue).")
        return true
    }

    var success = true
    for target in targets {
        let label = group.usesTrash ? "Move to Trash" : "Remove rebuildable cache"
        if operation == .preview {
            print("Would \(label.lowercased()): \(target.path)")
            continue
        }
        do {
            let relative = String(target.path.dropFirst(home.path.count + 1))
            guard try existingDirectory(relative, in: home) != nil else { continue }
            if group == .iosBackups {
                // Recheck protection in case another backup was removed after the plan was made.
                let current = try expiredBackups(in: target.deletingLastPathComponent(), now: Date())
                guard current.contains(target) else { continue }
            }
            if group.usesTrash {
                try FileManager.default.trashItem(at: target, resultingItemURL: nil)
            } else {
                try FileManager.default.removeItem(at: target)
            }
            print("\(label): \(target.path)")
        } catch {
            fputs("Cleanup could not handle \(target.path): \(error.localizedDescription)\n", stderr)
            success = false
        }
    }
    return success
}

let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 3,
      let operation = Operation(rawValue: arguments[1]),
      let group = Group(rawValue: arguments[2]),
      arguments[3].hasPrefix("/") else {
    fputs("Usage: macos-cleanup-files.swift preview|apply user-caches|developer-caches|ios-backups|package-caches|maven-repository /path/to/home\n", stderr)
    exit(2)
}

let requestedHome = URL(fileURLWithPath: arguments[3], isDirectory: true).standardizedFileURL
let home = requestedHome.resolvingSymlinksInPath()
var isDirectory = ObjCBool(false)
guard home.path != "/", geteuid() != 0,
      (try? FileManager.default.destinationOfSymbolicLink(atPath: requestedHome.path)) == nil,
      FileManager.default.fileExists(atPath: home.path, isDirectory: &isDirectory), isDirectory.boolValue else {
    fputs("Cleanup requires a real, non-root home directory and a non-root user.\n", stderr)
    exit(2)
}

do {
    exit(try run(operation, group: group, home: home) ? 0 : 1)
} catch {
    fputs("Could not prepare cleanup: \(error.localizedDescription)\n", stderr)
    exit(1)
}
