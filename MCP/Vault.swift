import CryptoKit
import Darwin
import Foundation

struct ToolFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

final class Vault {
    static let maximumFileSize = 8 * 1024 * 1024
    private static let documentExtensions = Set(["md", "markdown", "mmd", "feature"])
    private let root: URL
    private let rootDescriptor: Int32
    private let agentAccess: String?
    let canWrite: Bool
    let canSuggest: Bool

    init(path: String, canWrite: Bool, suggestOnly: Bool = false, agentAccess: String? = nil) throws {
        guard path.hasPrefix("/"), !path.utf8.contains(0) else {
            throw ToolFailure("Use an absolute path for --vault.")
        }
        root = URL(fileURLWithPath: path, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
        guard root.path != "/" else { throw ToolFailure("Choose a vault folder instead of the disk root.") }
        rootDescriptor = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard rootDescriptor >= 0 else { throw ToolFailure("Could not open the vault folder.") }
        self.canWrite = canWrite
        self.canSuggest = canWrite || suggestOnly
        self.agentAccess = agentAccess
    }

    deinit { close(rootDescriptor) }

    func requireAccess() throws {
        var metadata = stat()
        if fstatat(rootDescriptor, ".agentmd-agent-vault", &metadata, AT_SYMLINK_NOFOLLOW) != 0,
           errno == ENOENT, agentAccess == nil {
            return
        }
        let denied = ToolFailure("This Agent Vault connection has no access. Add the agent again in Tools > Agent Vault.")
        guard let agentAccess, let delimiter = agentAccess.firstIndex(of: "-"),
              let client = Int(agentAccess[..<delimiter]), (0...9).contains(client),
              let token = UUID(uuidString: String(agentAccess[agentAccess.index(after: delimiter)...])) else {
            throw denied
        }
        let directory = openat(rootDescriptor, ".agentmd-agent-access", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { throw denied }
        defer { close(directory) }
        let entry = openat(directory, String(client), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard entry >= 0 else { throw denied }
        let handle = FileHandle(fileDescriptor: entry, closeOnDealloc: true)
        defer { try? handle.close() }
        let expected = Data(token.uuidString.utf8)
        guard fstat(entry, &metadata) == 0, (metadata.st_mode & S_IFMT) == S_IFREG,
              metadata.st_size == expected.count, try handle.read(upToCount: expected.count) == expected else {
            throw denied
        }
    }

    private func pathParts(_ path: String) throws -> [String] {
        let parts = path.components(separatedBy: "/")
        guard parts.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") && !$0.utf8.contains(0) }),
              Self.documentExtensions.contains((path as NSString).pathExtension.lowercased()) else {
            throw ToolFailure("Use a vault-relative path to a visible .md, .markdown, .mmd, or .feature file.")
        }
        return parts
    }

    private func withParent<T>(_ path: String, _ operation: (Int32, String) throws -> T) throws -> T {
        let parts = try pathParts(path)
        var directory = dup(rootDescriptor)
        guard directory >= 0 else { throw ToolFailure("Could not access the vault folder.") }
        defer { close(directory) }
        for part in parts.dropLast() {
            let child = openat(directory, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard child >= 0 else { throw ToolFailure("Parent folders must exist inside the vault and cannot be symbolic links.") }
            close(directory)
            directory = child
        }
        return try operation(directory, parts[parts.count - 1])
    }

    private func readFile(_ directory: Int32, _ name: String) throws -> (Data, mode_t) {
        let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { throw ToolFailure("Could not open the document. Check its path and permissions.") }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            throw ToolFailure("The document must be a regular file.")
        }
        guard info.st_size <= Self.maximumFileSize else { throw ToolFailure("The document exceeds the 8 MiB limit.") }
        let data = try handle.read(upToCount: Self.maximumFileSize + 1) ?? Data()
        guard data.count <= Self.maximumFileSize else { throw ToolFailure("The document exceeds the 8 MiB limit.") }
        guard String(data: data, encoding: .utf8) != nil else { throw ToolFailure("The document must contain valid UTF-8 text.") }
        return (data, info.st_mode & 0o777)
    }

    private func revision(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func documentPaths(after: String) throws -> [String] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey]
        var walkError: Error?
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, error in
                walkError = error
                return false
            }) else { throw ToolFailure("Could not list documents in the vault.") }
        let prefix = root.standardizedFileURL.path + "/"
        var paths: [String] = []
        for case let file as URL in files {
            let values = try file.resourceValues(forKeys: Set(keys))
            guard values.isSymbolicLink != true, values.isRegularFile == true else { continue }
            let fullPath = file.standardizedFileURL.path
            guard fullPath.hasPrefix(prefix) else { continue }
            let path = String(fullPath.dropFirst(prefix.count))
            if path > after, (try? pathParts(path)) != nil { paths.append(path) }
        }
        if let walkError { throw walkError }
        return paths.sorted()
    }

    func read(path: String, offset: Int, count: Int) throws -> [String: Any] {
        let (data, _) = try withParent(path, readFile)
        let isContinuation: (Int) -> Bool = { data[$0] & 0xC0 == 0x80 }
        guard offset <= data.count, offset == data.count || !isContinuation(offset) else {
            throw ToolFailure("Use byte offset 0 or a next_byte_offset from a previous read.")
        }
        var end = min(data.count, offset + count)
        while end < data.count, isContinuation(end) { end -= 1 }
        return ["path": path, "revision": revision(data), "bytes": data.count, "byte_offset": offset,
                "content": String(decoding: data[offset..<end], as: UTF8.self),
                "next_byte_offset": end < data.count ? end as Any : NSNull()]
    }

    func search(query: String, after: String, limit: Int) throws -> [String: Any] {
        let paths = try documentPaths(after: after)
        var matches: [[String: Any]] = []
        var scanned = 0
        var skipped = 0
        var bytesScanned = 0
        for path in paths.prefix(250) {
            scanned += 1
            guard let (data, _) = try? withParent(path, readFile) else { skipped += 1; continue }
            bytesScanned += data.count
            let text = String(decoding: data, as: UTF8.self)
            if let range = text.range(of: query, options: [.caseInsensitive, .literal]) {
                let lineNumber = text[..<range.lowerBound].filter(\.isNewline).count + 1
                let start = text[..<range.lowerBound].suffix(70).lastIndex(where: \.isNewline)
                    .map { text.index(after: $0) } ?? text[..<range.lowerBound].suffix(70).startIndex
                let excerpt = String(text[start...].prefix(240)).components(separatedBy: .newlines)[0]
                matches.append(["path": path, "line": lineNumber, "excerpt": excerpt])
            }
            if matches.count == limit || bytesScanned >= 32 * 1024 * 1024 { break }
        }
        return ["matches": matches, "scanned": scanned, "skipped": skipped,
                "next_after": scanned > 0 && scanned < paths.count ? paths[scanned - 1] as Any : NSNull()]
    }

    private func writeNewFile(_ directory: Int32, _ name: String, data: Data, mode: mode_t) throws {
        let descriptor = openat(directory, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode)
        guard descriptor >= 0 else { throw ToolFailure("Could not create a new file without overwriting an existing item.") }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize()
        } catch {
            unlinkat(directory, name, 0)
            throw error
        }
    }

    private func stagedWrite<T>(_ directory: Int32, data: Data, mode: mode_t,
                                commit: (String) throws -> T) throws -> T {
        guard data.count <= Self.maximumFileSize else { throw ToolFailure("The result exceeds the 8 MiB limit.") }
        let temporaryName = ".agentmd-" + UUID().uuidString
        try writeNewFile(directory, temporaryName, data: data, mode: mode)
        defer { unlinkat(directory, temporaryName, 0) }
        return try commit(temporaryName)
    }

    func create(path: String, text: String) throws -> [String: Any] {
        guard canWrite else { throw ToolFailure("Write access requires --write.") }
        let data = Data(text.utf8)
        return try withParent(path) { directory, name in
            try stagedWrite(directory, data: data, mode: 0o600) { temporary in
                guard linkat(directory, temporary, directory, name, 0) == 0 else {
                    throw ToolFailure("Could not create the document. The path may already exist.")
                }
                return ["path": path, "revision": revision(data), "bytes": data.count]
            }
        }
    }

    func savePromptVersion(project: String, prompt: String) throws -> [String: Any] {
        guard canWrite else { throw ToolFailure("Write access requires --write.") }
        guard ["md", "markdown"].contains((project as NSString).pathExtension.lowercased()),
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              prompt.utf8.count <= Self.maximumFileSize - 32 else {
            throw ToolFailure("Use an existing Markdown project and a nonempty prompt smaller than 8 MiB.")
        }
        guard flock(rootDescriptor, LOCK_EX | LOCK_NB) == 0 else {
            throw ToolFailure("Another Agent MD MCP edit is in progress. Try again.")
        }
        defer { flock(rootDescriptor, LOCK_UN) }
        return try withParent(project) { directory, name in
            let (projectData, _) = try readFile(directory, name)
            let stem = (name as NSString).deletingPathExtension
            let projectText = String(decoding: projectData, as: UTF8.self)
            let linkedFolderPattern = #"\]\(([^/)\n]+\.subpages)/[^)\n]+\.md\)"#
            let linkedFolder = projectText.range(of: linkedFolderPattern, options: .regularExpression)
                .flatMap { projectText[$0].dropFirst(2).split(separator: "/", maxSplits: 1).first }
                .flatMap { String($0).removingPercentEncoding }
            let folder = linkedFolder.flatMap { value in
                !value.hasPrefix(".") && value == (value as NSString).lastPathComponent &&
                    !value.utf8.contains(0) ? value : nil
            } ?? stem + ".subpages"
            guard mkdirat(directory, folder, 0o700) == 0 || errno == EEXIST else {
                throw ToolFailure("Could not create the project’s subpage folder.")
            }
            let pages = openat(directory, folder, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard pages >= 0 else { throw ToolFailure("The subpage folder must be a real folder inside the vault.") }
            defer { close(pages) }
            let latest = try latestPromptVersion(in: pages)
            let prefix = project.components(separatedBy: "/").dropLast() + [folder]
            func result(_ version: Int, created: Bool) -> [String: Any] {
                let label = promptVersionLabel(version)
                return ["project_path": project, "path": (Array(prefix) + [label + ".md"]).joined(separator: "/"),
                        "version": label, "created": created]
            }
            if latest > 0 {
                let label = promptVersionLabel(latest)
                let (data, _) = try readFile(pages, label + ".md")
                if data == Data("# \(label)\n\n\(prompt)".utf8) { return result(latest, created: false) }
            }
            guard latest < Int.max else { throw ToolFailure("The project has reached its version limit.") }
            let next = latest + 1
            let label = promptVersionLabel(next)
            let data = Data("# \(label)\n\n\(prompt)".utf8)
            return try stagedWrite(pages, data: data, mode: 0o600) { temporary in
                guard linkat(pages, temporary, pages, label + ".md", 0) == 0 else {
                    throw ToolFailure("Could not publish the prompt version. Try again.")
                }
                return result(next, created: true)
            }
        }
    }

    private func promptVersionLabel(_ version: Int) -> String {
        String(format: "v%03lld", Int64(version))
    }

    private func latestPromptVersion(in directory: Int32) throws -> Int {
        let descriptor = dup(directory)
        guard descriptor >= 0 else { throw ToolFailure("Could not read the prompt versions.") }
        guard let entries = fdopendir(descriptor) else {
            close(descriptor)
            throw ToolFailure("Could not list the prompt versions.")
        }
        defer { closedir(entries) }
        var latest = 0
        while let entry = readdir(entries) {
            let name = withUnsafeBytes(of: &entry.pointee.d_name) { buffer in
                String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
            }
            if name.hasPrefix("v"), name.hasSuffix(".md"),
               let version = Int(name.dropFirst().dropLast(3)), version > latest,
               name == promptVersionLabel(version) + ".md" { latest = version }
        }
        return latest
    }

    func replace(path: String, expectedRevision: String, old: String, new: String, proposal: String? = nil) throws -> [String: Any] {
        guard canWrite || (canSuggest && proposal != nil) else { throw ToolFailure("Write access requires --write.") }
        guard !old.isEmpty else { throw ToolFailure("old_text must be nonempty and occur exactly once.") }
        guard flock(rootDescriptor, LOCK_EX | LOCK_NB) == 0 else {
            throw ToolFailure("Another Agent MD MCP edit is in progress. Read the latest revision and try again.")
        }
        defer { flock(rootDescriptor, LOCK_UN) }
        return try withParent(path) { directory, name in
            let (original, mode) = try readFile(directory, name)
            guard revision(original) == expectedRevision else {
                throw ToolFailure("The revision is stale. Read the document again before editing.")
            }
            let needle = Data(old.utf8)
            guard let match = original.range(of: needle),
                  original.range(of: needle, in: (match.lowerBound + 1)..<original.endIndex) == nil else {
                throw ToolFailure("old_text must occur exactly once. Include more context and try again.")
            }
            var updated = original
            updated.replaceSubrange(match, with: new.utf8)
            if updated == original { return ["path": path, "revision": expectedRevision, "changed": false] }
            if let reason = proposal {
                guard updated.count <= Self.maximumFileSize, reason.utf8.count <= 2000 else {
                    throw ToolFailure("The edit or explanation is too long.")
                }
                let folder = ".agentmd-proposals"
                guard mkdirat(rootDescriptor, folder, 0o700) == 0 || errno == EEXIST else {
                    throw ToolFailure("Cannot create the review inbox.")
                }
                let inbox = openat(rootDescriptor, folder, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard inbox >= 0 else { throw ToolFailure("Cannot access the review inbox.") }
                defer { close(inbox) }
                let id = UUID().uuidString
                let payload = try JSONSerialization.data(withJSONObject: ["path": path, "revision": expectedRevision,
                    "old": old, "new": new, "reason": reason])
                return try stagedWrite(inbox, data: payload, mode: 0o600) { temporary in
                    guard renameat(inbox, temporary, inbox, id + ".json") == 0 else { throw ToolFailure("Cannot save proposal.") }
                    return ["id": id, "path": path, "status": "pending", "changed": false]
                }
            }
            return try stagedWrite(directory, data: updated, mode: mode) { temporary in
                let backup = try saveRecoveryCopy(original, path: path)
                let (latest, _) = try readFile(directory, name)
                guard latest == original else {
                    throw ToolFailure("The file changed during the edit. Read the document again before editing.")
                }
                guard renameat(directory, temporary, directory, name) == 0 else {
                    throw ToolFailure("Could not save the edit. The recovery copy is at \(backup).")
                }
                return ["path": path, "revision": revision(updated), "changed": true, "recovery_path": backup]
            }
        }
    }

    private func saveRecoveryCopy(_ data: Data, path: String) throws -> String {
        let folder = ".agentmd-history"
        guard mkdirat(rootDescriptor, folder, 0o700) == 0 || errno == EEXIST else {
            throw ToolFailure("Could not create the recovery folder. The document was not changed.")
        }
        let directory = openat(rootDescriptor, folder, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { throw ToolFailure("Could not open the recovery folder. The document was not changed.") }
        defer { close(directory) }
        let name = UUID().uuidString + "." + (path as NSString).pathExtension
        try writeNewFile(directory, name, data: data, mode: 0o600)
        return folder + "/" + name
    }
}
