// AppViewModel.swift
// ResumeRenamer
//
// Main view model that drives the app's three-screen flow (setup → processing
// → done). Manages user configuration (API key, prompt, model), persists
// settings via UserDefaults, and orchestrates the file-rename pipeline.

import SwiftUI

/// The three screens the app can display.
enum AppScreen {
    case setup
    case processing
    case done
}

/// Observable state for the entire app. Bound to SwiftUI views and marked
/// `@MainActor` so all published property updates happen on the main thread.
@MainActor
class AppViewModel: ObservableObject {

    // MARK: - Published State

    @Published var currentScreen: AppScreen = .setup
    @Published var apiKey: String = ""
    @Published var selectedDirectory: URL?
    @Published var currentFileName: String = ""
    @Published var processedCount: Int = 0
    @Published var totalCount: Int = 0
    @Published var results: [RenameResult] = []
    @Published var errors: [String] = []
    @Published var renamingPrompt: String = ClaudeAPIClient.defaultPrompt
    @Published var promptIsDefault: Bool = true
    @Published var modelName: String = ClaudeAPIClient.defaultModel

    // MARK: - UserDefaults Keys

    private let apiKeyDefaultsKey = "claude_api_key"
    private let lastDirectoryDefaultsKey = "last_selected_directory"
    private let promptDefaultsKey = "renaming_prompt"
    private let modelDefaultsKey = "claude_model"

    // MARK: - Init

    init() {
        self.apiKey = UserDefaults.standard.string(forKey: apiKeyDefaultsKey) ?? ""
        if let savedPrompt = UserDefaults.standard.string(forKey: promptDefaultsKey) {
            self.renamingPrompt = savedPrompt
            self.promptIsDefault = savedPrompt == ClaudeAPIClient.defaultPrompt
        }
        if let savedModel = UserDefaults.standard.string(forKey: modelDefaultsKey), !savedModel.isEmpty {
            self.modelName = savedModel
        }
        if let savedPath = UserDefaults.standard.string(forKey: lastDirectoryDefaultsKey) {
            if FileManager.default.fileExists(atPath: savedPath) {
                self.selectedDirectory = URL(fileURLWithPath: savedPath)
            }
        }
    }

    // MARK: - Config Persistence

    /// Saves API key, prompt, and model to UserDefaults.
    func saveAllConfig() {
        UserDefaults.standard.set(apiKey, forKey: apiKeyDefaultsKey)
        UserDefaults.standard.set(renamingPrompt, forKey: promptDefaultsKey)
        UserDefaults.standard.set(modelName, forKey: modelDefaultsKey)
        promptIsDefault = renamingPrompt == ClaudeAPIClient.defaultPrompt
    }

    /// Resets prompt and model to factory defaults (preserves API key).
    func resetToDefaults() {
        renamingPrompt = ClaudeAPIClient.defaultPrompt
        modelName = ClaudeAPIClient.defaultModel
        saveAllConfig()
    }

    /// True when either the prompt or model differs from the factory default.
    var hasNonDefaultConfig: Bool {
        renamingPrompt != ClaudeAPIClient.defaultPrompt || modelName != ClaudeAPIClient.defaultModel
    }

    // MARK: - Folder Selection

    /// Opens a native macOS folder picker and saves the selection.
    func selectDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a folder containing documents to rename"
        panel.prompt = "Select Folder"

        if panel.runModal() == .OK {
            selectedDirectory = panel.url
            if let path = panel.url?.path {
                UserDefaults.standard.set(path, forKey: lastDirectoryDefaultsKey)
            }
        }
    }

    /// True when we have both an API key and a selected folder.
    var canStart: Bool {
        !apiKey.trimmingCharacters(in: .whitespaces).isEmpty && selectedDirectory != nil
    }

    // MARK: - Processing

    /// Kicks off the rename pipeline. Saves config, transitions to the
    /// processing screen, and launches the async work.
    func startProcessing() {
        guard canStart, let directory = selectedDirectory else { return }

        saveAllConfig()
        currentScreen = .processing
        results = []
        errors = []
        processedCount = 0

        Task {
            await processDirectory(directory)
        }
    }

    /// Iterates over every supported file in `directory`, extracts text,
    /// asks Claude for a name, and renames the file. Errors are captured
    /// per-file so one failure doesn't stop the batch.
    private func processDirectory(_ directory: URL) async {
        let client = ClaudeAPIClient(
            apiKey: apiKey.trimmingCharacters(in: .whitespaces),
            customPrompt: renamingPrompt,
            model: modelName.trimmingCharacters(in: .whitespaces)
        )
        let renamer = FileRenamer(directoryURL: directory, apiClient: client)

        do {
            let files = try renamer.discoverFiles()
            totalCount = files.count

            if files.isEmpty {
                errors.append("No supported files found in the selected folder.")
                currentScreen = .done
                return
            }

            for file in files {
                currentFileName = file.lastPathComponent

                do {
                    let result = try await renamer.processFile(file)
                    results.append(result)
                } catch {
                    let failResult = RenameResult(
                        originalName: file.lastPathComponent,
                        newName: "",
                        success: false,
                        error: error.localizedDescription
                    )
                    results.append(failResult)
                    errors.append("\(file.lastPathComponent): \(error.localizedDescription)")
                }

                processedCount += 1
            }

            do {
                try renamer.writeChangesLog(results)
            } catch {
                errors.append("Could not write changes.txt: \(error.localizedDescription)")
            }

        } catch {
            errors.append("Could not read directory: \(error.localizedDescription)")
        }

        currentScreen = .done
    }

    // MARK: - Reset

    /// Returns the app to the setup screen with a clean slate.
    func reset() {
        currentScreen = .setup
        selectedDirectory = nil
        currentFileName = ""
        processedCount = 0
        totalCount = 0
        results = []
        errors = []
    }

    // MARK: - Computed

    var successCount: Int {
        results.filter(\.success).count
    }

    var failureCount: Int {
        results.filter { !$0.success }.count
    }
}
