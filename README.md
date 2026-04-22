# cuUrl

A desktop HTTP client that's basically a GUI on top of `curl`. Requests live as files
in a workspace on disk, every run is cached, and the whole thing is meant to be
fast, keyboard-driven, and play nicely with `.env` files and version control.

Built with Flutter. Runs on macOS, Linux, and Windows.

## Why cuUrl

- **Your workspace is just a folder.** Each request is a one-entry `.har` file. Folders
  are folders. Nothing lives in a proprietary database, so `git add`, `grep`,
  `rsync`, and your editor all work.
- **Every response is cached.** Every run of a request is saved to a sidecar
  `<request>.har.runs/` directory — you can scrub past executions, diff runs, or
  pull up the body from last Tuesday without replaying.
- **Variables from `.env` — anywhere in the tree.** `{{TOKEN}}` tokens resolve from
  the nearest `.env` file walking up the workspace, so different environments
  are just different folders.
- **Runs `curl` for real.** No reimplementation of HTTP — we shell out, so TLS,
  proxies, auth, whatever curl does on your machine, cuUrl does.

## Features

### Workspace

- Tree-shaped workspace with folders, requests (`.har`), `.env` files, and `.md` notes.
- Right-click anywhere: new request / folder / `.env` / `.md`, rename, duplicate,
  reveal in Finder / Explorer / file manager, delete.
- **Delete is safe**: files move to `<workspace>/.deleted/` preserving the relative path, not unlinked.
- Refresh the tree from disk at any time (`⇧⌘R`).
- Command-line workspace: `cuurl ~/requests/myproject` — if the path doesn't exist,
  falls back to the last-used workspace, then to `~/Documents/cuurl`.
- Change the storage directory from the sidebar footer. Legacy single-file history
  (`cuurl_history.har`) auto-migrates into per-request files on first open.

### Requests

- Full editor: method, URL, headers (with name completion), body, resolution root.
- **Import**: paste a `curl` command (Import cURL… / `⇧⌘V` pastes from clipboard), or
  import a HAR file.
- **Export**: copy as cURL with variables either resolved or unresolved.
- Streaming curl runs with a live byte counter and progress bar when
  `Content-Length` is advertised (toggleable).
- Status chip shows the code; status message appears on hover.

### Response viewer

- Body / Headers / Runs / Console tabs.
- JSON and XML get syntax highlighting and a Pretty / Raw toggle.
  Non-JSON/XML responses show their real mime type as the format badge.
- **Large responses**: display is capped; Copy and Save-to-file actions give you
  the full body. An inline banner shows how much is shown vs. total.
- **Runs tab**: every execution is listed (newest first) with status, duration,
  size, and mime type. Click any past run to view its body and headers as they
  were — the current tab flips into a "cached run" mode until you click Latest.
- Global **Request history** (`⇧⌘H`) lists runs across the whole workspace,
  filterable; clicking jumps to the request and loads that specific run.

### Search

- Body search bar in both the request editor and the response viewer.
  Modes are context-aware:
  - **Text** / **Regex** — always available; filters to matching lines with line numbers.
  - **JSONPath** — when the body is JSON (`$..name`, `$.store.book[*]`, …); results are path-annotated pretty-printed values.
  - **XPath** — when the body is XML.

### Tabs

- Drag to reorder within a pane.
- Right-click a tab: close, close others, close tabs to the right/left,
  **Split left**, **Split right** (moves the tab to an adjacent pane, creating one if
  needed — capped at two panes).
- The focused pane gets a subtle accent underline.
- `⌘T` new request, `⌘W` close tab, `⌘⏎` run the active request.

### Markdown

- `.md` files open in a tab with Edit / Split / Preview modes.
- Autosaves on change; dirty marker on the tab label until the write lands.

### Cache & history

- Response body externalizes to a sidecar file when it exceeds the configured
  threshold (default **8 KB**, changeable in Preferences). Smaller bodies stay
  inline in the `.har` so files remain grep-friendly.
- `<request>.har.runs/<timestamp>.meta.json` + `<timestamp>.body` per run.
- Pruning: oldest runs drop when the per-request cap is exceeded (default **50**).

### Desktop niceties

- Light, dark, and system themes.
- Collapsible sidebar (narrow rail with expand / refresh / history buttons).
- **macOS native menu bar** by default (toggle in Preferences). Cmd+Q, Cmd+,, and
  the rest are wired to standard shortcuts.
- Centered window title on macOS.

## Getting started

Requirements:
- Flutter (stable, 3.22 or newer)
- A local `curl` binary on `$PATH`

```bash
git clone <repo-url>
cd cuurl
flutter pub get
flutter run -d macos          # or -d linux / -d windows
```

Point it at a workspace directory:

```bash
flutter run -d macos --dart-entrypoint-args ~/requests/myproject
# or, once built:
open /Applications/cuUrl.app --args ~/requests/myproject
```

### Packaging (macOS)

To produce a distributable `.app` bundle and `.dmg`:

```bash
./scripts/build-macos.sh
```

Outputs land in `dist/`:

- `dist/cuUrl.app` — ad-hoc-signed app bundle.
- `dist/cuUrl-<version>.dmg` — compressed disk image with an `/Applications`
  drag-target.

The ad-hoc signature works on the build machine. For distribution to others,
set `CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"` before
running, and notarize the resulting `.dmg` separately with `xcrun notarytool`.

## Keyboard shortcuts

| Action                         | macOS       | Other         |
|--------------------------------|-------------|---------------|
| New request                    | `⌘T`        | `Ctrl+T`      |
| Close tab                      | `⌘W`        | `Ctrl+W`      |
| Run active request             | `⌘⏎`        | `Ctrl+⏎`      |
| Paste cURL from clipboard      | `⇧⌘V`       | `Ctrl+Shift+V`|
| Refresh workspace              | `⇧⌘R`       | `Ctrl+Shift+R`|
| Request history                | `⇧⌘H`       | `Ctrl+Shift+H`|
| Preferences                    | `⌘,`        | `Ctrl+,`      |
| Quit                           | `⌘Q`        | `Ctrl+Q`      |

## Preferences

Open with `⌘,`. Covers:

- **Show request progress** — live progress bar while a request runs.
- **Use platform menu bar** — native macOS menu vs. the in-app menu bar (default on for macOS).
- **Externalize response body over N KB** — bodies bigger than this are stored in a separate run file; smaller stay inline.
- **Max runs kept per request** — older runs are pruned beyond this count.

## Workspace layout

A typical workspace looks like:

```
~/requests/myproject/
├─ .env                             # TOKEN=abc, BASE_URL=...
├─ auth/
│  ├─ login.har
│  └─ login.har.runs/
│     ├─ 20260422-121500-000-a1b2.meta.json
│     └─ 20260422-121500-000-a1b2.body
├─ notes.md
├─ users/
│  ├─ .env                          # overrides the root .env
│  ├─ list-users.har
│  └─ create-user.har
└─ .deleted/                        # trash, same relative layout as above
```

Anything here you can version-control, sync, or diff with normal tools.

## License

See repo.
