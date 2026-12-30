# Agent Authority UI schema

This contract covers the SwiftUI application and the separate Intel Tauri candidate. [Native macOS guide](../native/macos/README.md) covers the SwiftUI app, and [Product preview](PRODUCT-PREVIEW.md) covers the local report path. Agent Authority displays observations and their provenance. Action approval, budgets and secret release belong to the respective tools.

## SwiftUI file boundaries

Source and report pickers start at the existing user evidence directory or home.
Only an explicit choice loads data. The demo remains separate. Saving requires a
new JSON filename directly in ~/Documents/Agent Authority Exports (0700).
If the real, user-owned Documents parent is group- or world-writable, the
panel shows ~/Agent Authority Exports (0700) instead. Existing files stay put.
Files are private (0600). Existing files, symlinks, Git worktrees and the legacy
Family development folder cannot be export targets. Unsafe profiles stop launch.

## Current surfaces and ownership

| Surface | Current contract |
| --- | --- |
| macOS window | AppKit hosts the titled window, toolbar and magnet. SwiftUI owns the Family header, workspace, settings and test host. The version below the wordmark comes from CFBundleShortVersionString. The minimum window is 820 × 640 points (the 100-point family header, design d08b73529010, #810). Startup size follows the visible screen. `--size` allows an explicit fixture size. The 100-point family header contains six centered 44-point targets (the five bundled icons plus the KirOS icon; all six are switch targets, KirOS once it is registered with the window broker) with 4-point spacing, a six-name row below them and a 28-point wordmark. Language selection lives in Settings. Below 893 points both panels initially fold. The toolbar can reveal either side independently. Agent colors in Theme.swift use FamilyIdentity v1 (FNV-1a 32, UTF-8 agent key). Edge color follows source then target. Dashes and status dots retain proof semantics. Sidebar and inspector have one fixed width of 292 points. Product switching accepts a catalog ID through the existing broker. [App entry](../native/macos/Sources/AgentAuthorityMac/main.swift#L27) · [Family header](../native/macos/Sources/AgentAuthorityMac/FamilyHeader.swift) · [Product buttons](../native/macos/Sources/AgentAuthorityMac/ProductHeader.swift) |
| Native navigation | `AppState` starts in Graph. The sidebar opens Overview, Graph, Agents, Delegations, Actions, Evidence and Findings inside the same window. System Host and Settings open separate native windows. Source/report selection and report export use native panels. [Workspace](../native/macos/Sources/AgentAuthorityMac/Workspace.swift) · [Menus and routes](../native/macos/Sources/AgentAuthorityMac/main.swift#L91) |
| Layout | SwiftUI fixes each side at 292 points. Below 1256 points only one side appears at a time. Below 893 both initially fold. Toolbar commands can select either side. The graph retains its native drawing and keyboard handling through NSViewRepresentable. [Workspace](../native/macos/Sources/AgentAuthorityMac/Workspace.swift) |
| Selected context | The graph, activity table and related inspector links update one selected node. The right inspector shows node or group facts, evidence, warnings and raw values for that selection. The graph supports chain, agent overview and clusters, with Back restoring navigation context. [Workspace](../native/macos/Sources/AgentAuthorityMac/Workspace.swift) · [Graph history](../native/macos/Sources/AuthorityCore/GraphNavigation.swift) |
| Workflow evidence | On a matching workflow entry, `workflow.work_id` shows the reported KiraBridge work ID as plain text, separate from `entry_id`, `bridge_task_id` and `attempt_id`. The native importer checks source, event-derived entry key and file hash. Missing, malformed or ambiguous references produce no work fact. No link, action, grouping or trust change. |
| Offline HTML | The CLI renders a standalone report using `inspect --format html` on an explicitly selected source or optional ThreadDesk input. It makes the reported/proven distinction visible in the output. This surface has its own renderer and opens as an HTML document. [Product preview](PRODUCT-PREVIEW.md) · [Observation renderer](../agent_authority/html_report.py) · [Workflow renderer](../agent_authority/workflow_present.py) |

## Controls and accessibility

| Role | Interaction and dimensions |
| --- | --- |
| Toolbar and sidebar | Native toolbar items cover left/right panes, System Host and Settings. Sidebar navigation uses labelled native buttons, scrollable rows with a selection treatment. View menu commands include `⌘I` for the inspector and `⌘F` for graph search. [Menu definitions](../native/macos/Sources/AgentAuthorityMac/main.swift#L91) · [Sidebar](../native/macos/Sources/AgentAuthorityMac/Workspace.swift) |
| Work area | Four cards summarize the active source. Graph and Overview display the graph controls. The other pages give the activity table the available height. Theme roles provide system font, adaptive light/dark surfaces, muted text and separate proof and warning colors. [Layout and controls](../native/macos/Sources/AgentAuthorityMac/Workspace.swift) · [Theme](../native/macos/Sources/AgentAuthorityMac/Theme.swift) |
| Graph and inspector | Arrows move between graph nodes, Return/Space activate selection, and `+`, `−`, `0` control zoom/fit. Visible graph nodes are represented as labelled accessibility buttons. System Reduce Motion suppresses warning pulses. The native inspector scrolls independently and its evidence remains selectable. [Canvas](../native/macos/Sources/AgentAuthorityMac/GraphCanvas.swift) · [Inspector](../native/macos/Sources/AgentAuthorityMac/Inspector.swift) |
| Language and appearance | Owned labels use the DE/EN catalog. Settings also offers system/light/dark appearance. macOS owns its privacy prompts and system Settings. [Native guide](../native/macos/README.md#localization) · [Strings](../native/macos/Sources/AuthorityCore/Resources/Strings.json) |

## Family reference and evidence

After a family icon is activated, Agent Authority gives the broker 30.5 seconds
to return a verified window-switch receipt. An expired request remains
unconfirmed without automatic replay.

The [dated AppKit capture](native-macos-20261012/native-dark.png) establishes the visual reference. The later reference revision `0b27b01df5a6f0da19e5ad4424449a8134b26aac` supplies the family shell and control measurements used in ThreadDesk decisions `cd7aae5362cd` and `eb87628ca009`. Its `Workspace.swift`, `FamilyHeader.swift`, `ProductHeader.swift`, `Theme.swift` and `main.swift` match default-branch baseline `628ad1856c770ed9aace552fc9015e5b4280d0bd`. Record the actual tested Git revision and dimensions for future family comparisons. A saved capture establishes behavior only for the recorded scenario and environment.

## Intel Tauri candidate

The Tauri host requests a 1440 × 900 webview. Stage keeps an 820 × 620 content minimum. The product uses the outer window limits described below.
Its [native Family menu](../native/macos/tauri/src/family_menu.rs) is available
only to the canonical product. Stage has its own identity and status menu.
Only the local product feature links the native Test Host. The Swift targets
for that adapter are separate from the SwiftUI executable.

The [broker catalog](../native/macos/tauri/src/family_broker.rs) supplies the
menu order and allowed targets. KirOS (`kiros`) follows Agent Authority.
Its original 128 × 128 RGBA header PNG is embedded at compile time. The
five-icon manifest remains unchanged. Each selection checks the live caller,
local window and absence of modal dialogs before sending the native PID.
A successful receipt must identify the selected product and one visible
family window with valid bounds. Uncertain outcomes disable further switches
for the session. No renderer command selects a target.

The product joins Magnet mode independently of Family menu switching.
The native switch receipt and the shared geometry state have separate roles.
Visual acceptance of the icon, switching and window behavior remains pending.

## Verification

Use synthetic graph data and compare matching wide and compact widths, including the 1260-point family-width transition. Check both pane toggles/dividers, selection from the graph and the activity table, inspector content and Back, native focus, DE/EN, adaptive appearance and Reduce Motion. Cover reported, missing, empty and error states. Preserve the labels for sample and observed data.

```sh
swift test --package-path native/macos --filter 'FamilyDesignTests|StartupTests|InspectorFilterTests|NavigationWarningTests'
python3.12 native/macos/scripts/check_sources.py
```

The [native visual regression runner](../native/macos/scripts/check_ui_regressions.py) accepts an isolated candidate executable and output directory. The [verification guide](../native/macos/README.md#verification) documents invocation and the distinction between synthetic UI checks and privileged collector qualification. [Recorded fixture evidence](evidence/seven-tools-20261018/native-captures.json)

## Native Family header

The 28-point wordmark and its 11-point version share a left edge. The second line
uses the running bundle's `CFBundleShortVersionString` with a v prefix. It stays
hidden when metadata is missing. The magnet alone occupies the centered toolbar
item. Both panel toggles sit together on the right. The window title carries
no version or source revision.

## Magnet mode (shared family window frame)

Work plan `7bb627e45ec3`, design `d08b73529010`. `FamilyWindowMagnet.swift` is the KiraBridge Magnet
implementation (protocol in KiraBridge `docs/UI-SCHEMA.md`): shared outer frame in
`…/KiraBridge Family/Window Magnet/state.json` (v1, AppKit points, origin lower left), flock on
`state.lock`, atomic replace; join at start with the window's own frame (adopt the shared frame
when family peers run), publish moves while foreground, follow foreign changes. The SwiftUI host keeps its larger 820 × 640 minimum. The Tauri product uses
the Family minimum of 820 × 640 outer points. Its native toolbar is installed
on the admitted main window before showing it. A cold start uses a centered
frame limited to the visible area. A running peer with a valid shared frame
takes precedence. No peer window is manipulated directly.

The centered button (`toolbar.magnet`) uses the shared template icon and
localized help and accessibility values. Green indicates enabled (default).
Disabling clears the shared frame. Re-enabling publishes the clicked window’s
outer frame, allowing other participants to overlap it. Only a visible, key
foreground window publishes moves and resizes. Changes arrive through a
directory watcher. Minimized and full-screen windows skip frame application,
as do frames outside all connected work areas. An unreadable or unsupported
state disables the control. Stage and auxiliary windows remain independent.

[Isolated tests](../native/macos/tauri/tests/test_window_magnet.py) exercise
the shared Swift controller with synthetic windows. The native toolbar, actual
screen overlap and Tauri linkage still require separate product acceptance.

## Showbox tabs in the side columns

SwiftUI creates the selected player only while the column is present. Both sides share a story cursor and a single playback clock. Selecting a node returns the right column to Details. The View menu controls each tab row independently. An empty or invalid `AGENT_AUTHORITY_SHOWBOX_BASE_URL` hides the tabs. Only HTTPS feeds are accepted.

The adaptation of ThreadDesk #189 (4a255db) uses JavaScriptCore for bundled drawing programs and Core Graphics for film frames. No WebKit view is loaded. Help, chapter packs and campaigns use the Agent Authority product ID. Story completion continues to BlockDesign. News links are limited to the Family GitHub namespace. The source of observations remains AuthorityCore and the existing engine or collector.

### Family device identity

On activation the native Mac host asks the registered local KiraBridge process for this app’s confirmed account and device IDs. The application menu shows the short account ID only on success. Its tooltip contains both IDs. Focus loss discards the binding. This is display context only. Each privileged operation still requires a server-side grant. No separate pairing or provider login.
