# Agent Authority UI schema

This contract describes the source on the default `master` branch. [Native macOS guide](../native/macos/README.md) covers the AppKit app, and [Product preview](PRODUCT-PREVIEW.md) covers the local report path. Agent Authority displays observations and their provenance. Action approval, budgets and secret release belong to the respective tools.

## Current surfaces and ownership

| Surface | Current contract |
| --- | --- |
| macOS window | AppKit starts on the usable display area. The centered green magnet is active by default and shares the outer frame while enabled. Re-enabling from Agent Authority publishes its current frame. The 100-point header has six centered 44-point targets and the DE/EN control. Product icons bring the matching app forward. `--size` still selects a diagnostic content size. [App entry](../native/macos/Sources/AgentAuthorityMac/main.swift) · [Family header](../native/macos/Sources/AgentAuthorityMac/FamilyHeader.swift) |
| Native navigation | `AppState` starts in Graph. The sidebar opens Overview, Graph, Agents, Delegations, Actions, Evidence and Findings inside the same window. System Host and Settings open separate native windows. Source/report selection and report export use native panels. [Controllers](../native/macos/Sources/AgentAuthorityMac/Controllers.swift#L13) · [Menus and routes](../native/macos/Sources/AgentAuthorityMac/main.swift#L91) |
| Layout | Three AppKit split items own navigation, work and selection, with both sides 240 points wide. The toolbar toggles either side. When the center and both sides cannot fit, the right side collapses. The two sides can be opened alternately at compact widths. Manual selections survive a width change. [Split controller](../native/macos/Sources/AgentAuthorityMac/Controllers.swift) |
| Selected context | The graph, activity table and related inspector links update one selected node. The right inspector shows node or group facts, evidence, warnings and raw values for that selection. The graph supports chain, agent overview and clusters, with Back restoring navigation context. [Controllers](../native/macos/Sources/AgentAuthorityMac/Controllers.swift) · [Graph history](../native/macos/Sources/AuthorityCore/GraphNavigation.swift) |
| Offline HTML | The CLI renders a standalone report using `inspect --format html` on an explicitly selected source or optional ThreadDesk input. It makes the reported/proven distinction visible in the output. This surface has its own renderer and opens as an HTML document. [Product preview](PRODUCT-PREVIEW.md) · [Observation renderer](../agent_authority/html_report.py) · [Workflow renderer](../agent_authority/workflow_present.py) |

## Controls and accessibility

| Role | Interaction and dimensions |
| --- | --- |
| Toolbar and sidebar | Native toolbar items cover left/right panes, System Host and Settings. Sidebar navigation uses labelled native buttons, 29-point rows at a 34-point pitch with a selection treatment. View menu commands include `⌘I` for the inspector and `⌘F` for graph search. [Menu definitions](../native/macos/Sources/AgentAuthorityMac/main.swift#L91) · [Sidebar](../native/macos/Sources/AgentAuthorityMac/Controllers.swift#L23) |
| Work area | Four metric cards are 66 points high. View mode, filter and search use 25-point segmented, popup and search controls. Activity rows are 24 points. Theme roles provide system font, adaptive light/dark surfaces, muted text and separate proof and warning colors. [Layout and controls](../native/macos/Sources/AgentAuthorityMac/Controllers.swift#L89) · [Theme](../native/macos/Sources/AgentAuthorityMac/Theme.swift) |
| Graph and inspector | Arrows move between graph nodes, Return/Space activate selection, and `+`, `−`, `0` control zoom/fit. Visible graph nodes are represented as labelled accessibility buttons. System Reduce Motion suppresses warning pulses. The native inspector scrolls independently and its evidence remains selectable. [Canvas](../native/macos/Sources/AgentAuthorityMac/GraphCanvas.swift) · [Inspector](../native/macos/Sources/AgentAuthorityMac/Controllers.swift#L252) |
| Language and appearance | Owned labels use the DE/EN catalog. Settings also offers system/light/dark appearance. macOS owns its privacy prompts and system Settings. [Native guide](../native/macos/README.md#localization) · [Strings](../native/macos/Sources/AuthorityCore/Resources/Strings.json) |

## Family reference and evidence

After a product icon is activated, the native host checks the corresponding bundle
identity and brings the app forward via Launch Services. Each participating app
applies the [shared geometry](https://github.com/landjunge/KiraBridge/blob/aa36f3de/docs/UI-SCHEMA.md)
to its own primary window.

The [dated AppKit capture](native-macos-20261012/native-dark.png) establishes the visual reference. The later reference revision `0b27b01df5a6f0da19e5ad4424449a8134b26aac` supplies the family shell and control measurements used in ThreadDesk decisions `cd7aae5362cd` and `eb87628ca009`. Its `Controllers.swift`, `FamilyHeader.swift`, `ProductHeader.swift`, `Theme.swift` and `main.swift` match default-branch baseline `628ad1856c770ed9aace552fc9015e5b4280d0bd`. Record the actual tested Git revision and dimensions for future family comparisons. A saved capture establishes behavior only for the recorded scenario and environment.

## Verification

Use synthetic graph data and compare matching wide and compact widths, including the point where both 240-point sides and the 670-point center fit. Check both pane toggles, selection from the graph and the activity table, inspector content and Back, native focus, DE/EN, adaptive appearance and Reduce Motion. Cover reported, missing, empty and error states. Preserve the labels for sample and observed data.

```sh
swift test --package-path native/macos --filter 'FamilyDesignTests|StartupTests|InspectorFilterTests|NavigationWarningTests'
python3.12 native/macos/scripts/check_sources.py
```

The [native visual regression runner](../native/macos/scripts/check_ui_regressions.py) accepts an isolated candidate executable and output directory. The [verification guide](../native/macos/README.md#verification) documents invocation and the distinction between synthetic UI checks and privileged collector qualification. [Recorded fixture evidence](evidence/seven-tools-20261018/native-captures.json)
