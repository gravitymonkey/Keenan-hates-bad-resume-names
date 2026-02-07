// ClaudeAPIClient.swift
// ResumeRenamer
//
// HTTP client for the Anthropic Messages API. Sends document text to Claude
// and receives a suggested file name. All network calls use async/await via
// URLSession — no third-party dependencies.

import Foundation

/// Sends document text to the Claude API and returns a suggested file name.
struct ClaudeAPIClient {
    let apiKey: String
    let customPrompt: String
    let model: String

    /// Default Claude model used when the user hasn't overridden it.
    static let defaultModel = "claude-sonnet-4-20250514"

    /// Default system prompt that instructs Claude how to name files.
    /// Resumes → "LastName, FirstName, Title"
    /// Other docs → "Category - Descriptive Title"
    static let defaultPrompt = """
    You are a file-naming assistant. Analyze the following document text and suggest a clean file name (WITHOUT the file extension).

    Rules:
    1. If it's a resume/CV, return EXACTLY this format: LastName, FirstName, Title
       - Example: Smith, John, Senior Software Engineer
       - Use the person's most recent or primary job title
    2. If it's NOT a resume, return EXACTLY this format: Category - Descriptive Title
       - Category examples: Report, Notes, Letter, Contract, Invoice, Article, Guide, Proposal, Memo
       - Example: Report - Q4 2024 Sales Analysis
       - Example: Contract - Service Agreement Acme Corp
    3. Keep the name concise (under 80 characters)
    4. Do not include the file extension
    5. Do not use characters that are invalid in file names: / \\ : * ? " < > |
    6. Return ONLY the suggested file name, nothing else — no explanation, no quotes, no prefix
    """

    // MARK: - API Request/Response Types

    private struct ClaudeRequest: Encodable {
        let model: String
        let max_tokens: Int
        let messages: [Message]

        struct Message: Encodable {
            let role: String
            let content: String
        }
    }

    private struct ClaudeResponse: Decodable {
        let content: [ContentBlock]

        struct ContentBlock: Decodable {
            let type: String
            let text: String?
        }
    }

    private struct ClaudeErrorResponse: Decodable {
        let error: ErrorDetail?
        struct ErrorDetail: Decodable {
            let message: String
        }
    }

    // MARK: - Public API

    /// Asks Claude to suggest a file name based on extracted document text.
    /// - Parameters:
    ///   - documentText: The full extracted text of the document.
    ///   - originalFileName: The current file name (provided as context to Claude).
    /// - Returns: A sanitized file name (without extension).
    func suggestFileName(documentText: String, originalFileName: String) async throws -> String {
        let prompt = """
        \(customPrompt)

        Original file name: \(originalFileName)

        Document text (first 4000 characters):
        \(String(documentText.prefix(4000)))
        """

        let request = ClaudeRequest(
            model: model,
            max_tokens: 200,
            messages: [ClaudeRequest.Message(role: "user", content: prompt)]
        )

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        urlRequest.httpBody = try JSONEncoder().encode(request)
        urlRequest.timeoutInterval = 60

        let (data, response) = try await URLSession.shared.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw RenamerError.apiError("Invalid response from Claude API")
        }

        guard httpResponse.statusCode == 200 else {
            if let errorResponse = try? JSONDecoder().decode(ClaudeErrorResponse.self, from: data) {
                throw RenamerError.apiError("Claude API error (\(httpResponse.statusCode)): \(errorResponse.error?.message ?? "Unknown error")")
            }
            throw RenamerError.apiError("Claude API returned status \(httpResponse.statusCode)")
        }

        let claudeResponse = try JSONDecoder().decode(ClaudeResponse.self, from: data)

        guard let text = claudeResponse.content.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            throw RenamerError.apiError("Empty response from Claude API")
        }

        return sanitizeFileName(text)
    }

    // MARK: - Private Helpers

    /// Strips characters that are illegal in macOS/Windows file names.
    private func sanitizeFileName(_ name: String) -> String {
        let invalidChars = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let sanitized = name.components(separatedBy: invalidChars).joined(separator: "")
        let trimmed = sanitized.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return trimmed.isEmpty ? "Unnamed Document" : trimmed
    }
}

// MARK: - Error Types

/// Errors that can occur during the rename pipeline.
enum RenamerError: LocalizedError {
    /// An error communicating with or returned by the Claude API.
    case apiError(String)
    /// An error reading or parsing a document file.
    case fileReadError(String)

    var errorDescription: String? {
        switch self {
        case .apiError(let msg): return msg
        case .fileReadError(let msg): return msg
        }
    }
}
