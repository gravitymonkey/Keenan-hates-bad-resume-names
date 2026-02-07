# ResumeRenamer

A native macOS app that intelligently renames documents using Claude AI. Point it at a folder of resumes, reports, or other documents and it will read each file, send the text to Claude, and rename the file based on its contents.

**Resumes** get named as `LastName, FirstName, Title.pdf`
**Other documents** get named as `Category - Descriptive Title.ext`

Original file timestamps (creation and modification dates) are preserved. A `changes.txt` log is written to the folder with a record of every rename.

## Features

- **Supported formats**: PDF, DOCX, TXT, RTF, Markdown
- **Batch processing**: Processes all supported files in a selected folder
- **Timestamp preservation**: Original creation and modification dates are restored after renaming
- **Conflict resolution**: Automatically appends `-1`, `-2`, etc. when names collide
- **Change log**: Writes `changes.txt` to the target folder listing all renames
- **Configurable prompt**: Edit the prompt sent to Claude to customize naming behavior
- **Configurable model**: Switch between Claude Sonnet, Haiku, Opus, or any Anthropic model
- **Persistent settings**: API key, last folder, prompt, and model are saved between sessions

## Requirements

- macOS 13.0 (Ventura) or later
- Xcode 15.0 or later (to build)
- A [Claude API key](https://console.anthropic.com/) from Anthropic

## Build & Run

1. Clone the repository:
   ```bash
   git clone https://github.com/your-org/ResumeRenamer.git
   cd ResumeRenamer
   ```

2. Open the Xcode project:
   ```bash
   open ResumeRenamer.xcodeproj
   ```

3. Select the **ResumeRenamer** scheme and press **Cmd+R** to build and run.

Alternatively, build from the command line:
```bash
xcodebuild -project ResumeRenamer.xcodeproj -scheme ResumeRenamer -configuration Release build
```

The built app will be in `~/Library/Developer/Xcode/DerivedData/ResumeRenamer-*/Build/Products/Release/ResumeRenamer.app`.

## Usage

1. **Config tab**: Paste your Claude API key. Optionally change the model or editing the renaming prompt.
2. **Rename tab**: Click "Browse..." to select a folder containing documents.
3. Click **Start Renaming**.
4. Watch the progress screen as each file is analyzed and renamed.
5. Review the results on the Done screen.

## Configuration

All settings are on the **Config** tab:

| Setting | Default | Description |
|---------|---------|-------------|
| **API Key** | (none) | Your Anthropic API key (`sk-ant-...`) |
| **Model** | `claude-sonnet-4-20250514` | Any Anthropic model ID |
| **Prompt** | See below | Instructions sent to Claude with each file |

Click **Save** to persist changes. Click **Reset to Defaults** to restore the prompt and model to their factory values (the API key is preserved).

### Default Prompt

The built-in prompt instructs Claude to:
- Name resumes as `LastName, FirstName, Title`
- Name other documents as `Category - Descriptive Title`
- Keep names under 80 characters
- Avoid invalid filename characters

You can edit this to any naming scheme you like.

## Project Structure

```
ResumeRenamer/
  ResumeRenamer.xcodeproj/     # Xcode project
  ResumeRenamer/
    ResumeRenamerApp.swift      # App entry point
    ContentView.swift           # All SwiftUI views (setup, processing, done)
    AppViewModel.swift          # State management and processing orchestration
    ClaudeAPIClient.swift       # Anthropic Messages API client
    DocumentTextExtractor.swift # Text extraction (PDF, DOCX, TXT, RTF, MD)
    FileRenamer.swift           # Rename engine, conflict resolution, change log
    ResumeRenamer.entitlements  # Sandbox + network + file access permissions
    Assets.xcassets/            # App icon
    keenan.png                  # In-app logo
```

## How It Works

1. **Discover** — Scans the selected folder for files with supported extensions (top-level only, hidden files excluded).
2. **Extract** — Reads text from each file using PDFKit (PDF), NSAttributedString (RTF), /usr/bin/unzip + XML parsing (DOCX), or direct string reading (TXT/MD).
3. **Analyze** — Sends the first 4,000 characters of extracted text to the Claude API along with the configurable prompt.
4. **Rename** — Sanitizes Claude's response (strips illegal filename characters), resolves conflicts, and renames the file.
5. **Preserve** — Restores the original creation and modification timestamps.
6. **Log** — Appends all renames to `changes.txt` in the target folder.

## Security Notes

- Your API key is stored in macOS UserDefaults (local to your machine). It is only transmitted to `api.anthropic.com` over HTTPS.
- Document text is sent to the Anthropic API for analysis. Do not use this on documents containing information you wouldn't want sent to a cloud API.
- The app runs in the macOS App Sandbox with only user-selected file access and outgoing network permissions.

## License

MIT
