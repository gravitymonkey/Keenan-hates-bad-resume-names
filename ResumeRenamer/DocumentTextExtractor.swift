// DocumentTextExtractor.swift
// ResumeRenamer
//
// Extracts plain text from supported document formats so it can be sent to
// Claude for analysis. No third-party dependencies — uses PDFKit for PDFs,
// NSAttributedString for RTF, and /usr/bin/unzip + XML parsing for DOCX.

import Foundation
import PDFKit

/// Extracts readable text from PDF, TXT, MD, RTF, and DOCX files.
struct DocumentTextExtractor {

    /// File extensions this extractor can handle.
    static let supportedExtensions: Set<String> = ["pdf", "txt", "rtf", "md", "docx"]

    /// Returns `true` if the file at `url` has a supported extension.
    static func canHandle(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    /// Extracts text from the file at `url`. Async because DOCX extraction
    /// shells out to `/usr/bin/unzip` on a background thread.
    static func extractText(from url: URL) async throws -> String {
        let ext = url.pathExtension.lowercased()

        switch ext {
        case "pdf":
            return try extractPDFText(from: url)
        case "txt", "md":
            return try extractPlainText(from: url)
        case "rtf":
            return try extractRTFText(from: url)
        case "docx":
            return try await extractDOCXText(from: url)
        default:
            throw RenamerError.fileReadError("Unsupported file type: .\(ext)")
        }
    }

    // MARK: - PDF

    /// Uses PDFKit to extract text from the first 10 pages of a PDF.
    private static func extractPDFText(from url: URL) throws -> String {
        guard let document = PDFDocument(url: url) else {
            throw RenamerError.fileReadError("Could not open PDF: \(url.lastPathComponent)")
        }

        var text = ""
        let pageCount = min(document.pageCount, 10)
        for i in 0..<pageCount {
            if let page = document.page(at: i), let pageText = page.string {
                text += pageText + "\n"
            }
        }

        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw RenamerError.fileReadError("PDF contains no extractable text: \(url.lastPathComponent)")
        }

        return text
    }

    // MARK: - Plain Text / Markdown

    /// Reads a plain text or Markdown file. Tries UTF-8 first, then falls
    /// back to common legacy encodings (Mac Roman, Latin-1, Windows-1252).
    private static func extractPlainText(from url: URL) throws -> String {
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw RenamerError.fileReadError("File is empty: \(url.lastPathComponent)")
            }
            return text
        } catch let error as RenamerError {
            throw error
        } catch {
            if let data = try? Data(contentsOf: url) {
                for encoding: String.Encoding in [.macOSRoman, .isoLatin1, .windowsCP1252] {
                    if let text = String(data: data, encoding: encoding),
                       !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return text
                    }
                }
            }
            throw RenamerError.fileReadError("Could not read text file: \(url.lastPathComponent)")
        }
    }

    // MARK: - RTF

    /// Uses NSAttributedString to convert RTF data to plain text.
    private static func extractRTFText(from url: URL) throws -> String {
        do {
            let data = try Data(contentsOf: url)
            let attributed = try NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
            let text = attributed.string
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw RenamerError.fileReadError("RTF file is empty: \(url.lastPathComponent)")
            }
            return text
        } catch let error as RenamerError {
            throw error
        } catch {
            throw RenamerError.fileReadError("Could not read RTF file: \(url.lastPathComponent)")
        }
    }

    // MARK: - DOCX

    /// Extracts text from a DOCX file by unzipping it to a temp directory
    /// and parsing `word/document.xml`. The unzip runs on a GCD background
    /// thread via `withCheckedThrowingContinuation` to avoid blocking the
    /// Swift concurrency cooperative thread pool.
    private static func extractDOCXText(from url: URL) async throws -> String {
        let fileManager = FileManager.default
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        do {
            try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: tempDir) }

            let unzipSuccess = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let process = Process()
                        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
                        process.arguments = ["-o", "-q", url.path, "-d", tempDir.path]
                        process.standardOutput = nil
                        process.standardError = nil
                        try process.run()
                        process.waitUntilExit()
                        continuation.resume(returning: process.terminationStatus == 0)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }

            guard unzipSuccess else {
                throw RenamerError.fileReadError("Could not unzip DOCX: \(url.lastPathComponent)")
            }

            let documentXML = tempDir.appendingPathComponent("word/document.xml")
            guard fileManager.fileExists(atPath: documentXML.path) else {
                throw RenamerError.fileReadError("Invalid DOCX structure: \(url.lastPathComponent)")
            }

            let xmlData = try Data(contentsOf: documentXML)
            let text = extractTextFromWordXML(xmlData)

            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw RenamerError.fileReadError("DOCX contains no text: \(url.lastPathComponent)")
            }

            return text
        } catch let error as RenamerError {
            throw error
        } catch {
            throw RenamerError.fileReadError("Could not read DOCX: \(url.lastPathComponent) - \(error.localizedDescription)")
        }
    }

    /// Lightweight XML parser that pulls text content from `<w:t>` elements
    /// inside Word's `document.xml`. Inserts newlines at paragraph boundaries.
    private static func extractTextFromWordXML(_ data: Data) -> String {
        guard let xmlString = String(data: data, encoding: .utf8) else { return "" }

        var result = ""
        var inParagraph = false
        let scanner = Scanner(string: xmlString)
        scanner.charactersToBeSkipped = nil

        while !scanner.isAtEnd {
            if scanner.scanUpToString("<") != nil || true {
                guard scanner.scanString("<") != nil else { break }

                if let tagContent = scanner.scanUpToString(">") {
                    _ = scanner.scanString(">")

                    if tagContent.hasPrefix("w:p ") || tagContent == "w:p" {
                        if inParagraph { result += "\n" }
                        inParagraph = true
                    } else if tagContent.hasPrefix("w:t") && !tagContent.hasPrefix("w:tbl") {
                        if let textContent = scanner.scanUpToString("<") {
                            result += textContent
                        }
                    } else if tagContent == "/w:p" {
                        inParagraph = false
                    }
                }
            }
        }

        return result
    }
}
