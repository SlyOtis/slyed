---
name: Slyed
description: A dark, quiet instrument panel: translucent panes over the desktop, one copper accent.
colors:
  accent: "rgb(180, 99, 47)"
  fg: "rgba(255, 255, 255, 0.92)"
  dim: "rgba(255, 255, 255, 0.62)"
  line: "rgba(255, 255, 255, 0.11)"
  hover: "rgba(255, 255, 255, 0.1)"
  pane: "rgba(0, 0, 0, 0.28)"
  tile: "rgba(255, 255, 255, 0.055)"
  well: "rgba(255, 255, 255, 0.08)"
  chosen: "rgba(180, 99, 47, 0.22)"
  lift: "rgb(43, 45, 48)"
  good: "rgb(107, 199, 143)"
  bad: "rgb(255, 125, 110)"
  warn: "rgb(235, 189, 84)"
  info: "rgb(87, 168, 245)"
  busy: "rgb(242, 166, 107)"
typography:
  title:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 600
  body:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 400
  label:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 500
  secondary:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "11px"
    fontWeight: 400
  caption:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "10px"
    fontWeight: 400
  chip:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "9.5px"
    fontWeight: 400
  section-head:
    fontFamily: "SF Pro, system-ui, sans-serif"
    fontSize: "10px"
    fontWeight: 500
    letterSpacing: "0.6px"
  code:
    fontFamily: "SF Mono, ui-monospace, monospace"
    fontSize: "12px"
    fontWeight: 400
rounded:
  chip: "4px"
  row: "6px"
  group: "8px"
  card: "10px"
  float: "14px"
spacing:
  page: "10px"
  header-gap: "7px"
  grid-gap: "8px"
  row-gap: "6px"
  rhythm: "4px"
  tile: "6px"
components:
  screen:
    backgroundColor: "{colors.pane}"
    textColor: "{colors.fg}"
    rounded: "{rounded.card}"
    padding: "10px"
  tile:
    backgroundColor: "{colors.tile}"
    textColor: "{colors.fg}"
    rounded: "{rounded.row}"
    padding: "6px"
  tile-description:
    textColor: "{colors.dim}"
    typography: "{typography.secondary}"
  field:
    backgroundColor: "{colors.well}"
    textColor: "{colors.fg}"
    typography: "{typography.code}"
    rounded: "{rounded.row}"
    padding: "3px 6px"
  toggles:
    backgroundColor: "{colors.tile}"
    rounded: "{rounded.group}"
  icon:
    textColor: "{colors.dim}"
  icon-on:
    textColor: "{colors.accent}"
  icon-hover:
    textColor: "#ffffff"
  glass:
    textColor: "{colors.fg}"
    rounded: "{rounded.float}"
    padding: "10px"
---

# Design System: Slyed

## Overview

**Creative North Star: "A dark, quiet instrument panel: translucent panes over the desktop, one copper accent."**

Slyed is a native macOS editor and control surface, built in SwiftUI and AppKit, dark only. Its mode is Operate: dense, scannable and quiet. Every colour and radius is a token on `enum Ink` (`Sources/slyedapp/Ink.swift`), and a view never writes a raw colour or radius.

Pages are black-tinted panes laid over the desktop. Content sits in faint tiles on the pane, and the only colour that is not white or black at some opacity is copper, which marks what is on, chosen or the user's.

**Key Characteristics:**
- Dark only, system font, small type (9.5 to 13 pt).
- Tonal layering on pages, material only on floating panels.
- One accent, user-settable as `accent` in `~/.slycbar/settings.json`.
- Every control carries a tip.

## Colors

White and black at fixed opacities for structure, one copper accent, five state colours.

### Primary
- **Copper** (`accent`, rgb 0.706, 0.388, 0.184): what is on, chosen or the user's, and the icon at the head of a page. Default value; the user can change it. One accent only.

### Neutral
- **Text** (`fg`, white 92%): all primary text.
- **Dim Text** (`dim`, white 62%): descriptions, subtitles, section heads, idle icons.
- **Line** (`line`, white 11%): 1 pt borders and dividers.
- **Hover** (`hover`, white 10%): hover state.
- **Pane** (`pane`, black 28%): a page.
- **Tile** (`tile`, white 5.5%): a card or row on a page.
- **Well** (`well`, white 8%): an input field.
- **Chosen** (`chosen`, accent 22%): the fill of the selected row, chip or segment.
- **Lift** (`lift`, rgb 0.169, 0.176, 0.188): the opaque fill of the command palette.

### State
- **Good** (`good`): accepted, added.
- **Bad** (`bad`): rejected, removed, danger.
- **Warn** (`warn`): asked, waiting.
- **Info** (`info`): in work.
- **Busy** (`busy`): a busy session.

### Named Rules
**The One Accent Rule.** Copper is the only accent. A second accent is never introduced.

**The Colour Plus Rule.** State is colour plus a symbol or a word, never colour alone.

## Typography

**Body Font:** the system font (SF) everywhere.
**Label/Mono Font:** SF Mono for code, paths and shortcuts.

**Character:** small, even and quiet; hierarchy comes from weight, `dim` and case, not size jumps. Numbers use monospaced digits. Sidebar text is multiplied by the user's `scale`.

### Hierarchy
- **Title** (semibold, 13 pt): page title.
- **Body** (regular, 12 pt): body text and control labels; medium for a tile's label.
- **Secondary** (regular, 11 pt, `dim`): secondary text and descriptions.
- **Caption** (10 pt): captions and counts.
- **Chip** (9.5 pt): chips.
- **Section head** (medium, 10 pt, tracking 0.6, uppercase, `dim`): the head above a grid of tiles.

## Layout

A page is the `Screen` modifier (`Sources/slyedapp/Screen.swift`): padding 10, `pane` fill, `card` radius, 1 pt `line` border, content aligned top leading.

A page reached from the View menu is titled by the top bar and carries no title row of its own; its content starts with a section head or its first rack. Its controls sit in the top bar. The project panel and floating panels have no top bar title, so their first row is the header, spacing 7: accent SF Symbol at 12 pt, title, a `dim` 11 pt subtitle, a spacer, the controls, and the close `xmark` `Icon` last.

Below is one ScrollView. In it, each section is a section head followed by an adaptive grid of tiles (minimum 240 pt, spacing 8 across and 6 down). A tile is padding 6, `tile` fill, `row` radius: the label, a `dim` description, and the control at the trailing edge. Vertical rhythm is 4 to 6. Head rows that sit side by side in split columns are 24 pt high, so their baselines meet. An empty page says why in one `dim` sentence, centred.

A bottom input area is the `Dock` modifier: 1 pt `line` on its top edge and 6 pt top padding.

Settings (`Tuning.swift`) and the project page (`ProjectSection.swift`) are the reference pages.

## Elevation & Depth

Flat tonal layering on pages: `pane` under `tile` under `well`, separated by 1 pt `line`, no shadows. Only floating panels (`Glass`, the git and request sheets) use material: `ultraThinMaterial`, `float` radius, a gradient hairline border and one shadow (black 35 to 45%, radius 16 to 28).

### Named Rules
**The Flat Page Rule.** A page never carries a shadow. Shadow and material mark a floating panel and nothing else.

## Shapes

Radii are the `Ink` scale: `chip` 4, `row` 6, `group` 8, `card` 10, `float` 14. A page is `card`, a tile or field is `row`, a segmented group is `group`, a floating panel is `float`, a colour swatch is `chip`. Borders are 1 pt `line`.

## Components

### Icon
A plain symbol button: `dim`, white on a `hover` fill when hovered, accent on a 22% fill of its tint when on, and always with a tip.

### Toggles
A segmented group: `tile` fill, `group` radius, 1 pt `line` border.

### Pill, Badge
Compact chips for counts and state, 9.5 pt. A Pill that is on has the `chosen` fill, an accent border and `fg` text.

### Verdict
Accept in `good`, reject in `bad`.

### Switches and fields
Booleans are mini switches. Text fields are plain, in a `well` with a 1 pt `line` border, SF Mono at 12 pt.

### Tile
Label, a `dim` description, the control at the trailing edge; see Layout.

### Selected row
The selected row, card or segment is filled `chosen`; hover is `hover`. A card at rest is `tile` with a `line` border.

### Lamp
`Lamp`: a 6 pt dot in the state colour, with a 12 pt halo at 22% when lit. An idle lamp is `dim` without a halo. A word beside it names the state. The halo is a fill, not a shadow.

### Switchboard
The live picture of the work, the first foldable section of the Process page (`Switchboard.swift`), open until folded. It follows the page's project and range, and holds only what no other section says.

- **Ends:** Sessions, You, Knowledge, Build and tests and Git, a row of one-line modules a signal travels to or from. They name a state, never a count another section holds, and a click goes to that fact's home.
- **Lanes:** one column per domain under a sub-head, its tasks in work or waiting as modules. **Integration:** the tasks landed in the range, in one row. The diagram scrolls sideways; it never stretches a module.
- **Module:** a 220 pt tile that hugs its content: a `Lamp`, the state word, the title and, where there is one, a note line. A lit module takes its state colour at 35% as border.
- **Wire:** a 1 pt `line` over a 4 pt `well` stroke between the ends, the lanes and the rail (`Wires.swift`). It leaves and enters at the middle of an edge and runs square along a bus 10 pt off a row, so it passes under no module or text; on the Board's order it runs left to right, its bus 10 pt before the target. A signal lights its wire in its own colour, 1 pt over a 5 pt glow, and travels it as a dot. Nothing moves when no signal flies or `Governor` is still.
- **What is happening:** the last 8 signals as rows, the legend beside the sub-head.

### Board
The tasks and the live work of every agent (`Board.swift`). Two icons over the upper part switch it between the lanes and the order, and the choice is kept.

- **Lanes:** one column per status, its cards by focus, priority, domain, bugs first, then number. The lanes are draft, doing, review, blocked and done, and no other status makes a lane: an open card stands in draft, a building card in doing, a staged or testing card in review, any other in draft, and the card says its status. A card's head fits its lane: the labels fall back to their signs, then the project name leaves, then the labels take a row of their own; the number and the age never wrap.
- **Order:** the open tasks as modules (`BoardGraph.swift`), one column per wave from left to right, the highest priority on top; a task with no wave stands in a last column, "unplaced". A module says the status, `blocked` when it waits, the domain, the priority and what it waits on. A wire runs from a task to each task that depends on it. A click opens the task as a card does. It scrolls both ways and nothing in it moves until the data changes.

### Design page
The boards of inspiration, screenshots and wireframe pages (`DesignSection.swift`).

- **Top bar:** three things. The panel menu (`DesignBar.swift`): the boards, Make It a Wireframe or a Mood Board, New Wireframe, New Mood Board, and New Round on a wireframe. The tabs Wireframe, Concepts and Design. The view toggle group (`DesignTools.swift`): grid, board, gallery and findings, then the board's zoom slider and fit or the grid's zoom, selection count and trash, and a `+` menu with image files, paste, image url, page and new concept. A new wireframe, mood board or concept, an image url and a page ask for their text in a prompt; a page prompt left empty opens the file picker.
- **Search:** the legend's field is the one search of the page, over names, actions, tags and comment text. The magnifier opens the legend and focuses it, and return opens the first screen.
- **Groups:** a frame is the box around all the group's screens with an even inset, its heading directly on the base screen. Dragging the base screen or the heading moves the whole group and saves each screen's place; dragging a state moves only that state; a state with no saved place follows its base. A group dropped on another group's frame lands at the nearest free place, so frames do not lie over each other after a drop, and the other groups stay where they are. Lay Out Again on the heading's context menu clears the group's saved places. Escape in a rename field, of a screen, a group heading or a legend flow or group, ends the rename only.
- **Flow:** every page of the board, and every linked image, as a frame with its name, run live and laid in columns from where the links start (`Flow.swift`). A link is a wire with an arrow and its label. A drag from a frame's handle to another frame links them, a click on the link labels it, and the frame's context menu unlinks. A double click opens the frame.
- **Gallery:** one screen of the panel at a time, in the board's order: groups by number, each base before its states (`Flow.swift`). It shows the screen's name, group, flows, tags and comments, with the board's comment, box, tag and rename tools. ← and → or the side buttons step, without wrapping. The selection carries between board and gallery, and an isolated flow or tag limits what it walks.
- **Tags:** any word on a screen, a group or a flow, a flag being one. Tags… on a context menu, or the tag icon over the selected screen, opens a small field at the thing or in its legend row (`Tagger.swift`): return adds, a held tag's pill removes it, and the tags in use, `flag`, `todo`, `question` and `blocker` are offered. They show as chips on screens, group headings and legend rows; the legend's Tags section, first above Flows and Groups, lists them with counts, a click isolates and ⌘-click adds.
- **Board comment:** on the whole selected screen or a box dragged on it. The board has no docked field: one floats at the screen or box only while a comment is written, with the paperplane to the project's session, Comment, a pin with no task (⌘↩), and AI Comment, a pin stored as a task, which needs tasks on. A comment with a task reads `n · #task state`, and the state follows the task.
- **Compare:** once `slyed design capture <task>` has produced an image for a comment's task, Compare opens the screen as commented, with its box, beside that image (`Compare.swift`). For a live page the commented side is the picture kept with the comment, the page as loaded at its stored size; with none kept it says so.
- **Open image or page:** two icons pick the mark, a dashed region or a `warn` marker box; a page has a third that hands clicks to the page. The comment in the field is saved on the mark as a task, and its badge shows the finding and task numbers.

### Tunnel
The section of Settings that serves this Mac to the Android app (`UplinkSection.swift`): tiles for the switch with its `Lamp`, a fault in `bad`, one address per way in ("On this network", "From outside"), the pairing code with its QR, the paired devices, and last the ngrok authtoken, which is optional and never an error state. The QR holds `url`, `local` and `code`.

### Cursors
Every interactive view says its cursor with `.cursor(_:)`: a pointing hand on what a click acts on, and only there, the arrow where the click does nothing or the control is disabled, an I-beam on fields and selectable text, resize on splitters, an open hand on what is dragged and a closed one while it is, a crosshair on a region that is drawn. An `NSView` that draws its own targets sets the cursor on mouse move, and only where it is `topmost`. Nothing pushes or pops a cursor.

## Do's and Don'ts

### Do:
- **Do** build every page with `Screen`, titled by the top bar.
- **Do** give every control a tip.
- **Do** show state as colour plus a symbol or a word.
- **Do** take every colour and radius from `Ink`.

### Don't:
- **Don't** write a raw `Color(red:…)` or a numeric `cornerRadius` in a view.
- **Don't** add a second accent.
- **Don't** put a shadow on a page.
- **Don't** use a side stripe as an accent.
- **Don't** use a floating sheet for what is a page; Settings is a page.
