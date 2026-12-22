# Leaf

[![Build and test](https://github.com/SalehMuAm/Leaf/actions/workflows/ci.yml/badge.svg)](https://github.com/SalehMuAm/Leaf/actions/workflows/ci.yml)

A lightweight native macOS PDF reader and annotation editor. Built with Swift, AppKit, SwiftUI, and Apple's PDFKit, with no third-party dependencies.

An open document is the page and nothing else. Move the pointer to an edge of the window and the controls arrive: the strip at the top, the cover with contents, pages and find on the left, and every page as a leaf on the right. Move away and they go.

![Leaf with its cover open over a page, showing the contents and the strip of controls](docs/images/reading.png)

Recent documents wait on a shelf, each as a cloth-bound book that is thicker the more pages it has.

![Leaf's shelf: recent PDFs standing as cloth-bound books of different colors and thicknesses](docs/images/shelf.png)

**Early public beta.** The deployment target is macOS 14 or newer. The app has been tested locally on Apple silicon with macOS 26.6.2 and Xcode 26.6 (Swift 6.3.3, SDK 26.5). Compatibility with Intel Macs and older macOS versions still needs hands-on testing.

## Features

- Open PDFs, including from Finder or drag and drop.
- Navigate with arrow buttons, left/right arrow keys, or a page number.
- Fit the page, width, or height; zoom freely; read vertically, horizontally, one page at a time, or in two-page spreads.
- Browse thumbnails and document outlines; search selectable text.
- Highlight selected text, add notes, fill PDF forms, rotate, insert, and delete pages, with undo and redo.
- Add text boxes, place them anywhere on a page, drag to move, and double-click to edit. Text size and all edits support undo.
- Draw with a freehand pen or add rectangles, ellipses, lines, and arrows. Choose a stroke color and width; each gesture supports undo and saves as a standard PDF annotation.
- Extract page ranges into a separate PDF while keeping the original document intact.
- A shelf of recent documents, each bound in its own cloth colour. Cloth, warm, light, or dark ground around the page.
- Keep Controls in View, for anyone who prefers them always on screen. VoiceOver turns this on by itself.
- Save annotations or save a separate copy; print with the native macOS dialog.
- Includes a five-page welcome PDF for trying the reading and annotation tools.

Leaf is an annotation editor. It does not rewrite or reflow a PDF's existing text.

Find **Add Text Box…** and **Extract Pages…** in the **…** menu at the top of the window. Text boxes also live in **Annotate**; extraction is available in **File**. Extraction accepts entries such as `1–3, 5` and saves selected pages in document order, including their annotations.

Choose **Tools** at the top of the window (or use **Annotate**) for highlights, text boxes, notes, the pen, and shapes. A tray appears at the foot of the page with every tool named; pick the pen or a shape and drag on the page to add a mark. Choose **Done** or press Escape to return to reading. Right-click a drawing to delete it. Escape during a drag cancels the current mark without changing the PDF.

![A page with a highlight, a pen line, and a text box, above Leaf's tool tray: highlight, text box, note, pen, rectangle, ellipse, line, and arrow, with colors and line widths](docs/images/drawing-tools.png)

## Install

Download the Apple silicon (`arm64`) disk image (`.dmg`) from [Releases](https://github.com/SalehMuAm/Leaf/releases), open it, and drag **Leaf** onto the **Applications** shortcut. A ZIP is there too, if you prefer one. Release assets include SHA-256 checksum files.

To open PDFs in Leaf by default, select a PDF in Finder, press Command-I, choose **Leaf** under **Open with**, then click **Change All…**. Install Leaf in Applications first: that is where Finder's app chooser looks.

The initial beta uses an ad hoc signature and is **not notarized by Apple**. macOS may block the downloaded app; building from source is available below. Developer ID signing and notarization remain release follow-ups. See Apple's [guidance for opening apps from outside the App Store](https://support.apple.com/en-us/102445).

## Build and run

Requires macOS 14 or newer and Apple's Swift toolchain (Xcode or Command Line Tools). Xcode 26.6 is the locally tested toolchain; the language manifest uses Swift tools 5.9.

```bash
git clone https://github.com/SalehMuAm/Leaf.git
cd Leaf
./scripts/install-app.sh
open /Applications/Leaf.app
```

`install-app.sh` builds Leaf, puts it in Applications, and registers it with Finder as a PDF app. To build without installing, run `./scripts/build-app.sh`; the app is left in `dist/Leaf.app`.

For a faster development build, use `./scripts/build-app.sh --debug`. The app is signed locally with an ad hoc signature.

```bash
swift run Leaf
```

You can also open `Package.swift` in Xcode. The welcome PDF and icon resources are bundled by SwiftPM, so launching from another working directory works. See [release instructions](docs/RELEASING.md) to create disk images, ZIPs, and checksums or configure Developer ID signing.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Open PDF | Command-O |
| Save / Save As | Command-S / Command-Shift-S |
| Search | Command-F |
| Previous / next page | Left / right arrow |
| Zoom in / out | Command-Plus / Command-Minus |
| Actual size | Command-3 |
| Fit page / width / height | Command-0 / Command-1 / Command-2 |
| Rotate page | Command-Shift-R |
| Highlight selection | Command-Shift-H |
| Add note | Command-Shift-N |
| Add text box | Command-Shift-T |
| Draw with pen | Command-Shift-D |
| Extract pages | Command-Shift-E |
| Keep controls in view | Command-Shift-F |
| Keep the cover open | Command-Control-S |
| Back to the shelf | Command-Shift-W |

Press Escape to cancel text placement. Double-click a text box to edit or delete it; drag it to move it.

## Verification

Run `swift test` for document and PDFKit integration tests. Tests that render PDF pages need access to macOS graphics services; a restrictive headless sandbox may prevent PDFKit from creating its rendering surfaces.

GitHub Actions builds, tests, and packages the app on macOS. See [Actions](https://github.com/SalehMuAm/Leaf/actions) for the actual runner results and [CONTRIBUTING.md](CONTRIBUTING.md) for development and manual checks.

## Limits and privacy

- Leaf adds annotations and rearranges pages. It does not edit existing PDF text, run OCR, redact sensitive content, or create digital signatures. Drawing over text does not remove the underlying content.
- There is no automatic crash recovery. Save your work regularly; use **Save As** when you want to keep an original copy.
- Complex forms, unusual fonts, and PDF features depend on PDFKit and need broader real-document testing.
- Documents stay on your Mac. Leaf has no analytics, telemetry, accounts, or network requests. Recent document locations and reading preferences are stored locally.

For bugs and feature requests, [open an issue](https://github.com/SalehMuAm/Leaf/issues). Please use a sanitized sample PDF when reporting a problem. Report vulnerabilities using the [security policy](SECURITY.md).

## Assets

The icon and welcome PDF are generated locally with macOS frameworks. To regenerate them:

```bash
swift scripts/generate-assets.swift
```

The generated app assets and welcome guide are included in the project license. See [CHANGELOG.md](CHANGELOG.md) for release notes.

## License

Leaf's code, documentation, generated assets, and welcome PDF are available under the [MIT License](LICENSE).
