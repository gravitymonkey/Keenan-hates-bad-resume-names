// FileRenamer.swift
// ResumeRenamer
//
// Orchestrates the rename pipeline for a single directory: discover files,
// extract text, call Claude, rename, preserve timestamps, and write a
// changes.txt log.

import Foundation

/// The outcome of processing a single file.
struct RenameResult {
    let originalName: String
    let newName: String
    let success: Bool
    let error: String?
}

/// Discovers supported files in a directory, renames them via the Claude API,
/// resolves naming conflicts, and preserves original file timestamps.
struct FileRenamer {
    let directoryURL: URL
    let apiClient: ClaudeAPIClient

    /// Returns all supported files (non-hidden, top-level) sorted alphabetically.
    func discoverFiles() throws -> [URL] {
        let fileManager = FileManager.default
        let contents = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        return contents.filter { url in
            guard let resourceValues = try? url.resourceValues(forKeys: [.isRegularFileKey]),
                  resourceValues.isRegularFile == true else {
                return false
            }
            return DocumentTextExtractor.canHandle(url)
        }.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Processes a single file: extract text → ask Claude → rename → preserve timestamps.
    func processFile(_ url: URL) async throws -> RenameResult {
        let originalName = url.lastPathComponent
        let ext = url.pathExtension

        // Extract text content from the document
        let text = try await DocumentTextExtractor.extractText(from: url)

        // Ask Claude for a suggested name
        let suggestedBaseName = try await apiClient.suggestFileName(
            documentText: text,
            originalFileName: originalName
        )

        // Append -1, -2, etc. if a file with that name already exists
        let newBaseName = resolveConflict(baseName: suggestedBaseName, ext: ext)
        let newName = "\(newBaseName).\(ext)"

        // Capture original timestamps before renaming
        let fileManager = FileManager.default
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        let creationDate = attributes[.creationDate] as? Date
        let modificationDate = attributes[.modificationDate] as? Date

        // Rename the file
        let newURL = directoryURL.appendingPathComponent(newName)
        try fileManager.moveItem(at: url, to: newURL)

        // Restore the original creation and modification dates
        var restoredAttributes: [FileAttributeKey: Any] = [:]
        if let creation = creationDate {
            restoredAttributes[.creationDate] = creation
        }
        if let modification = modificationDate {
            restoredAttributes[.modificationDate] = modification
        }
        if !restoredAttributes.isEmpty {
            try fileManager.setAttributes(restoredAttributes, ofItemAtPath: newURL.path)
        }

        return RenameResult(originalName: originalName, newName: newName, success: true, error: nil)
    }

    /// Appends `-1`, `-2`, etc. to the base name until no conflict exists.
    private func resolveConflict(baseName: String, ext: String) -> String {
        let fileManager = FileManager.default
        var candidate = baseName
        var counter = 1

        while fileManager.fileExists(atPath: directoryURL.appendingPathComponent("\(candidate).\(ext)").path) {
            candidate = "\(baseName)-\(counter)"
            counter += 1
        }

        return candidate
    }

    /// Writes (or appends to) `changes.txt` in the target directory with a
    /// timestamped log of all successful renames.
    func writeChangesLog(_ results: [RenameResult]) throws {
        let logLines = results.filter(\.success).map { result in
            "\(result.originalName) → \(result.newName)"
        }

        guard !logLines.isEmpty else { return }

        let header = "File Rename Log — \(formattedDate())\n" + String(repeating: "=", count: 50) + "\n\n"
        let content = header + logLines.joined(separator: "\n") + "\n"

        let logURL = directoryURL.appendingPathComponent("changes.txt")

        if FileManager.default.fileExists(atPath: logURL.path) {
            let existingContent = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
            let combined = existingContent + "\n" + content
            try combined.write(to: logURL, atomically: true, encoding: .utf8)
        } else {
            try content.write(to: logURL, atomically: true, encoding: .utf8)
        }
    }

    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .medium
        return formatter.string(from: Date())
    }
}
