# CV Studio

CV Studio is a local macOS app for editing CVs and exporting them as PDFs. It supports multiple CVs, English and Russian section labels, JSON import, and a live PDF preview.

## Screenshots

The editor with a live PDF preview:

![CV Studio editor and PDF preview](screenshots/editor.jpg)

The CV context menu:

![CV Studio context menu](screenshots/menu.jpg)

## Features

- Edit CV sections and reorder them.
- Preview and export PDFs using the same rendering code.
- Import JSON from a file or pasted text.
- Add clickable LinkedIn, GitHub, and Telegram links.
- Save each CV locally as a JSON file.
- Rename CVs or move them to the macOS Trash.

## Implementation notes

- **PDF layout:** [Core Text](https://developer.apple.com/documentation/coretext) lays out text across pages. [Core Graphics](https://developer.apple.com/documentation/coregraphics/cgcontext/seturl%28_%3Afor%3A%29) adds clickable link areas to the PDF.
- **Live preview:** [PDFKit](https://developer.apple.com/documentation/pdfkit) displays the PDF generated from the current document.
- **Local persistence:** Changes are saved after a short delay, and files are written atomically. [Foundation](https://developer.apple.com/documentation/foundation/filemanager) handles file operations and moving CVs to the Trash.
- **JSON compatibility:** The importer fills missing optional fields and accepts documents created before language and social-link fields were added.
- **Language selection:** Default section titles change between English and Russian. User-written text and custom titles are preserved.

## Technology

- [Swift](https://www.swift.org/) and [SwiftUI](https://developer.apple.com/documentation/swiftui) for the application and editor.
- [AppKit](https://developer.apple.com/documentation/appkit) for native macOS dialogs, clipboard access, and application integration.
- [Core Text](https://developer.apple.com/documentation/coretext), [Core Graphics](https://developer.apple.com/documentation/coregraphics), and [PDFKit](https://developer.apple.com/documentation/pdfkit) for PDF generation and preview.
- [Times New Roman](https://learn.microsoft.com/en-us/typography/font-list/times-new-roman) for PDF text, with a system-font fallback.

The project uses macOS frameworks and does not require third-party packages.

## Project structure

```text
.
├── Examples/
├── Resources/
├── Sources/
├── Tests/
├── scripts/
├── screenshots/
├── .gitignore
└── README.md
```

- [Examples/](./Examples/) contains English and Russian JSON examples.
- [Resources/](./Resources/) contains the app icon and bundle configuration.
- [Sources/](./Sources/) contains the SwiftUI editor, data model, storage, and PDF rendering code.
- [Tests/](./Tests/) contains checks for JSON compatibility, Russian PDF text, and link annotations.
- [scripts/](./scripts/) contains the macOS build script.
- [screenshots/](./screenshots/) contains the interface images.

## Build

On a Mac with Xcode, run `./scripts/build.sh`. The script creates `build/CV Studio.app` and signs it locally. The output is built for the host Mac's architecture.
