# Leaf: design direction

## Brief (self-authored from the request)

- **What:** a macOS PDF viewer first, a PDF editor second.
- **First ten seconds:** open a file and read it. Nothing else is on screen.
- **Feel:** direct, bare, bookish without being quaint.
- **Exists already:** a working SwiftUI/PDFKit app, name, icon, welcome PDF.
- **Needs:** the redesign built into the app.

## Before

Cream ground, sage accent, serif headlines, three stacked bars (toolbar, reading
bar, status bar) and a permanent sidebar: the "calm wellness" look around a
standard editor skeleton. The page got about 40% of the window.

## Concept

**Leaf is a cloth-bound book whose cover stays out of sight until you reach for it.**

| Explored | Source | Result |
|---|---|---|
| A. Cloth-bound book | object | **Chosen.** At rest it is only the page; when it appears it could not be another app |
| B. Projection booth | place | Lost: a mood, not a behaviour, and the black surround is still chrome |
| C. Loose sheet with index tabs | desk | Lost: tabs need room outside the window, and each needs its own colour |

See [exploration.png](exploration.png).

**Category default refused:** grey toolbars, icon ribbons, a permanent thumbnail
rail, PDF red, and (for an app called Leaf) sage green and cream.

## Behaviour

| Reach | What arrives | Leaves when |
|---|---|---|
| Nothing | The page, edge to edge. The window takes the page's shape. No title, no traffic lights | |
| Top edge | The strip: window buttons, title, page number, find, view, Tools, more | the pointer moves away |
| Left edge | The cover board: title, contents, pages, find | the pointer moves away, unless kept open |
| Right edge | The fore-edge: every page as a leaf, swelling under the pointer. Click or drag to riffle | the pointer moves away |
| Select text | Highlight, Note, Copy beside the selection | the selection goes |
| Tools | The tray at the foot of the page, every tool named. Colour and width appear with the pen and shapes | Done or Escape |

Rules: a short dwell before arriving, so crossing the edge does not flash; a
longer one before leaving; never leave while a menu is open or a field is being
typed in. "Keep Controls in View" and VoiceOver pin everything.

## Tokens

- **Cloth** (one per document, picked from its file name, never at random):
  ultramarine `#1F3FA8`, bottle `#0F5B4A`, oxblood `#8E1F2F`, aubergine `#5B2A55`,
  petrol `#155E75`, vermilion `#B93C1A`, soot `#2B2624`, bone `#E9E2D2`.
  Stamped in `#F6F1E6` (bone cloth in `#1D1609`).
  A document has exactly one: strip, board, tray, surround and marks all use it.
- **Shelf ground:** marigold `#F2B531`, ink `#1D1609`; dark mode swaps the two.
- **Type:** SF Pro Compressed Black for anything stamped (spines 13 to 30, board
  title 38, shelf headline 58); SF Pro Text 11 to 13 for controls and lists.
  Compressed because a spine is narrow: that is why book spines use it.
- **Shape:** book corners. Radius 3 on spines, 4 on controls, 10 on the tray.
- **Richness:** colour and material, the weave drawn in code, never a texture photo.

## Signature

**The cover closes over the page.** Trigger: pointer reaches the left edge.
The board slides out from the spine in 340 ms, its shadow falling on the page, and
the strip comes down with it as one movement. It leaves in 300 ms and can turn
round partway. Reduced motion: a cross-fade.
An earlier version swung the board open in 3D. It covered most of its width in two
frames and then crawled, so it read as a jump.
The riffle on the right edge gives one alignment tap per page while dragging.

## Keep / change

Kept: open, recent, drag and drop, save, save as, print, page entry, previous and
next, fit page / width / height / actual, zoom, four layouts, reading background,
thumbnails, contents, search, highlight, note, text box, pen and shapes, colour,
width, rotate, insert, extract, delete, forms, undo, all shortcuts.

Changed, for the owner to confirm:

1. Focus mode is gone because it is now the default. Shift-Command-F is
   "Keep Controls in View", its opposite.
2. The status bar is gone. "Edited" sits beside the title, page count in the strip.
3. Opening a file reshapes the window to the page.
4. New welcome PDF, and a new icon: a green leaf lying on a stack of leaf-shaped
   pages, so it shows both things the name means.
