

<IMG SRC="./assets/scooby.png" width="450" alt="Keenan rips the silly titles off the filenames">
	
I found the following post on LinkedIn from stand-up recruiter John Keenan, and realized -- on a cold Saturday morning -- this is kind of a prompt, ain't it?

<a target="_new" href="https://www.linkedin.com/posts/johnkeenan_pleasetakecareofthis-share-7425597415967129600-jKOg?utm_source=share&utm_medium=member_desktop&rcm=ACoAAABwTj4B9YIlXJ81p8tOpPrIyLb4jpsg0s4">
<IMG SRC="./assets/li.png" width=350 alt="pleasetakecareofthis">
</A>

What John's complaining about is real -- having a pile of candiate resumes with stupid names is a pain in the ass.  I've long taken to instructing people that it's *your name* that goes out as the PDF name, not the job title, not your own homemade dewey decimal system, not "best_candidate_near_me.pdf" (although maybe that one could be good).

Interpreting what John was saying into -- nothing near code, and nothing even close to a spec -- I did this:

```
create a MacOS native app, in swift, where what the app does it look at a directory, list all the files, and, if it can open them, opens the file then renames the files based on what's in the file. If it's a image, name it based on the image; if it's a PDF, look at it and give it a good name -- if it's a resume, put the person's name and title (last name, first name, title); if it's document, read it and name it. Keep track of the changes and also put a "changes.txt" doc in the same directory and list the original name and the new name. Don't change the timestamp on the file! How are you going to tell what to rename the file -- ask an LLM -- use Claude to do it. The UI should mostly just be a folder/file picker, followed by a simple loading screen that shows the name of the file being loaded/renamed, then when complete a final "done!" screen. Ask me anything and we can refine before we code.
```

After some back and forth (not much!) and more fussing with trying to make an icon out of John's face, and the nano-banana-ing my way to a remix of Fred from Scooby Doo ripping of the mask of those pesky masked criminals, but with Keenan as Fred and the mask as the bad PDF titles (shoutout to https://recraft.ai, my fave AI image tool), this is where we are (below).  Grab the source and run it if you want - or grab the release (on the right side of the page).  Obvs, no warranty, no guarantee, no anything cuz I'm not going to support this.  I mean, I support Keenan and his complaint, but this app is as free Nelly Furtado's bird.


## About the App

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
