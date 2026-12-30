# NCE — New Coding Environment

A structured visual block coding editor plugin for **Godot 4** that compiles directly to clean, idiomatic, self-contained **GDScript 2.0**—with zero runtime dependency on the plugin.

## Features
- **142+ built-in blocks** covering GDScript control flow, declarations, annotations, types (`Vector3` labeled `Coordinate (x, y, z)`), math/utility helpers, operators, lifecycle hats, and composable game actions.
- **Typed socket snapping & C-block nesting** with color-coded socket pills, glowing cyan drop indicators, and pan/zoom dot-grid canvas.
- **Quick-Add fuzzy search** (`Space` or right-click on the canvas) with keyboard navigation (`↑↓`, `Enter`, `Esc`).
- **Live read-only GDScript preview** with syntax highlighting, 0.1s debounced updates, **Copy Code**, and **Open .gd** in Godot's Script Editor.
- **Custom Functions** with a dedicated **Function Editor** sub-canvas, typed parameters, smart dropdown call blocks (`+ New Function...`), and inline editing.
- **Local & Global reusable block libraries** with JSON export/import for sharing individual blocks across projects.
- **Godot Undo/Redo integration** (`Ctrl+Z` / `Ctrl+Shift+Z`) for adding, deleting, moving/reparenting blocks, and clearing the canvas.

## Installation
1. Copy the `addons/nce/` folder into your Godot 4 project at `res://addons/nce/`.
2. Open **Project → Project Settings → Plugins**.
3. Enable **NCE**.
4. Switch to the **NCE** tab at the top center of the editor.

## Quick Workflow
1. Select a node in the Scene tree and click **Attach to Selected Node** (or start with **New Script**).
2. Add blocks from the left **Block Palette** (click or drag) or press **`Space`** / right-click on the canvas for **Quick Add**.
3. Nest statements inside C-blocks (`Always`, `If`, `For Each`, `While`, `Function`) and plug value blocks (like **`Coordinate (x, y, z)`**) into compatible typed sockets.
4. Inspect live output in the **GDScript Preview** pane (**Show GDScript** toggle).
5. Click **Save & Compile** to write both the `.nce` source JSON and compiled `.gd` script (defaulting to `res://nce_scripts/`).

## Custom Functions & Block Libraries
- Drop a **Call Custom Function** block and pick **`+ New Function...`** (or click the **Function Editor** tab).
- Choose where to save the function:
  - **This Script Only** — embedded directly in the current `.nce` graph.
  - **Local Project Library** — `res://nce_library/` (shared across this project).
  - **Global Library (All Projects)** — `user://nce_global_library/` (shared across all Godot projects using NCE).
- Referenced library functions are automatically inlined into the compiled `.gd` file so exported games never depend on NCE at runtime.
- Open the **Library** manager from the top toolbar to **Edit**, **Export**, **Import**, or **Delete** reusable JSON blocks.

## Packaging for Godot Asset Store / AssetLib
When creating a release `.zip`, include **only** `addons/nce/`:
- Include: `addons/nce/` (`plugin.cfg`, `plugin.gd`, `core/`, `ui/`, `LICENSE`, `README.md`, `.gitattributes`).
- Exclude: project root files (`project.godot`, `icon.svg`), test scenes, `res://nce_scripts/`, and `res://nce_library/`.

## License
MIT License — Copyright (c) 2026 Penworks Studios. See [LICENSE](LICENSE).
