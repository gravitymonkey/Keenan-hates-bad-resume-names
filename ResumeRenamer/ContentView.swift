// ContentView.swift
// ResumeRenamer
//
// All SwiftUI views for the app:
//   - ContentView: top-level router (setup / processing / done)
//   - SetupView:   tabbed container with Rename and Config tabs
//   - RenameTab:   folder picker + start button
//   - ConfigTab:   API key, model, prompt, save/reset
//   - ProcessingView: progress bar + current file name
//   - DoneView:    results list + "rename another" button

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = AppViewModel()

    var body: some View {
        switch viewModel.currentScreen {
        case .setup:
            SetupView(viewModel: viewModel)
        case .processing:
            ProcessingView(viewModel: viewModel)
        case .done:
            DoneView(viewModel: viewModel)
        }
    }
}

// MARK: - Setup View (Tabbed)

struct SetupView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
                RenameTab(viewModel: viewModel)
                    .tabItem { Label("Rename", systemImage: "doc.text") }
                    .tag(0)

                ConfigTab(viewModel: viewModel)
                    .tabItem { Label("Config", systemImage: "gearshape") }
                    .tag(1)
            }
            .frame(width: 600, height: 500)
    }
}

// MARK: - Rename Tab

struct RenameTab: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                Image(nsImage: NSImage(named: "keenan") ?? NSImage())
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                Text("Why did you name it 2026.pdf?")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Text("Intelligently batch rename documents")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 30)
            .padding(.bottom, 20)

            Spacer()

            VStack(alignment: .leading, spacing: 6) {
                Text("Folder")
                    .font(.headline)

                HStack {
                    if let dir = viewModel.selectedDirectory {
                        Image(systemName: "folder.fill")
                            .foregroundColor(.accentColor)
                        Text(dir.path)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundColor(.primary)
                    } else {
                        Text("No folder selected")
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button("Browse...") {
                        viewModel.selectDirectory()
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))

                Text("Supported files: PDF, TXT, RTF, MD, DOCX")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 40)

            Spacer()

            if viewModel.apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text("Set your Claude API key in the Config tab before starting.")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                .padding(.bottom, 8)
            }

            Button(action: viewModel.startProcessing) {
                Text("Start Renaming")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!viewModel.canStart)
            .padding(.horizontal, 40)
            .padding(.bottom, 20)
        }
    }
}

// MARK: - Config Tab

struct ConfigTab: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showAPIKey = false
    @State private var configSaved = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // API Key
                VStack(alignment: .leading, spacing: 6) {
                    Text("Claude API Key")
                        .font(.headline)

                    HStack {
                        if showAPIKey {
                            TextField("sk-ant-...", text: $viewModel.apiKey)
                                .textFieldStyle(.roundedBorder)
                        } else {
                            SecureField("sk-ant-...", text: $viewModel.apiKey)
                                .textFieldStyle(.roundedBorder)
                        }

                        Button {
                            showAPIKey.toggle()
                        } label: {
                            Image(systemName: showAPIKey ? "eye.slash" : "eye")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.borderless)
                    }

                    Text("Your key is stored locally and only sent to the Anthropic API.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Divider()

                // Model
                VStack(alignment: .leading, spacing: 6) {
                    Text("Model")
                        .font(.headline)

                    TextField("claude-sonnet-4-20250514", text: $viewModel.modelName)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))

                    Text("e.g. claude-sonnet-4-20250514, claude-haiku-35-20241022, claude-opus-4-20250514")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Divider()

                // Prompt
                VStack(alignment: .leading, spacing: 6) {
                    Text("Renaming Prompt")
                        .font(.headline)

                    TextEditor(text: $viewModel.renamingPrompt)
                        .font(.system(.caption, design: .monospaced))
                        .frame(height: 140)
                        .border(Color.secondary.opacity(0.3))

                    Text("This prompt is sent to Claude along with each file's text to determine the new name.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                // Buttons
                HStack {
                    Button("Reset to Defaults") {
                        viewModel.resetToDefaults()
                    }
                    .disabled(!viewModel.hasNonDefaultConfig)

                    Spacer()

                    if configSaved {
                        Text("Saved!")
                            .font(.caption)
                            .foregroundColor(.green)
                            .transition(.opacity)
                    }

                    Button("Save") {
                        viewModel.saveAllConfig()
                        withAnimation { configSaved = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            withAnimation { configSaved = false }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
        }
    }
}

// MARK: - Processing View

struct ProcessingView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ProgressView()
                .scaleEffect(1.5)
                .padding(.bottom, 8)

            Text("Analyzing Documents...")
                .font(.title2)
                .fontWeight(.semibold)

            if viewModel.totalCount > 0 {
                Text("\(viewModel.processedCount) of \(viewModel.totalCount)")
                    .font(.title3)
                    .foregroundColor(.secondary)

                ProgressView(value: Double(viewModel.processedCount), total: Double(viewModel.totalCount))
                    .padding(.horizontal, 80)
            }

            VStack(spacing: 4) {
                Text("Current file:")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(viewModel.currentFileName)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 40)

            Spacer()
        }
        .frame(width: 600, height: 500)
    }
}

// MARK: - Done View

struct DoneView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 12) {
                Image(systemName: viewModel.failureCount == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 56))
                    .foregroundColor(viewModel.failureCount == 0 ? .green : .orange)

                Text("Done!")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                HStack(spacing: 16) {
                    Label("\(viewModel.successCount) renamed", systemImage: "checkmark.circle")
                        .foregroundColor(.green)
                    if viewModel.failureCount > 0 {
                        Label("\(viewModel.failureCount) failed", systemImage: "xmark.circle")
                            .foregroundColor(.red)
                    }
                }
                .font(.headline)
            }
            .padding(.top, 30)
            .padding(.bottom, 20)

            // Results list
            if !viewModel.results.isEmpty {
                List {
                    Section("Renamed Files") {
                        ForEach(viewModel.results.filter(\.success), id: \.originalName) { result in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.originalName)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .strikethrough()
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.right")
                                        .font(.caption2)
                                        .foregroundColor(.green)
                                    Text(result.newName)
                                        .font(.system(.body, design: .monospaced))
                                        .fontWeight(.medium)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    if !viewModel.errors.isEmpty {
                        Section("Errors") {
                            ForEach(viewModel.errors, id: \.self) { error in
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }

            Button("Rename Another Folder") {
                viewModel.reset()
            }
            .buttonStyle(.borderedProminent)
            .padding(.vertical, 20)
        }
        .frame(width: 600, height: 500)
    }
}
