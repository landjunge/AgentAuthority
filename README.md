<!-- readme-header-v1: Kopf nach ThreadDesk docs/contracts/readme-header-v1.md. Nicht von Hand umgestalten; scripts/readme_header.py apply/check verwenden. -->

<!-- README-LANGUAGES -->
<p align="center"><strong>English</strong> &nbsp;|&nbsp; <a href="README.de.md">Deutsch</a></p>

<p align="center">
  <img src="assets/readme/normalized/Agent-Authority-large.svg" alt="Agent Authority" width="256" height="256">
</p>

<p align="center">
  <a href="https://github.com/landjunge/KiraBridge#readme" title="KiraBridge"><img src="assets/readme/normalized/KiraBridge-small.svg" alt="KiraBridge" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/ThreadDesk#readme" title="ThreadDesk"><img src="assets/readme/normalized/ThreadDesk-small.svg" alt="ThreadDesk" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/4AllPass#readme" title="4AllPass"><img src="assets/readme/normalized/4AllPass-small.svg" alt="4AllPass" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/TollGate#readme" title="TollGate"><img src="assets/readme/normalized/TollGate-small.svg" alt="TollGate" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/BlockDesign#readme" title="BlockDesign"><img src="assets/readme/normalized/BlockDesign-small.svg" alt="BlockDesign" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/KirOS#readme" title="KirOS"><img src="assets/readme/normalized/KirOS-small.svg" alt="KirOS" width="48" height="48"></a>
</p>

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/design/wordmarks/AgentAuthority-dark.svg"><img src="assets/design/wordmarks/AgentAuthority-light.svg" alt="Agent Authority" width="352"></picture></p>

<!-- AUTO-DOWNLOADS:START -->
<p align="center">
  <img src="assets/readme/download-macos-apple-silicon.svg" alt="macOS Apple Silicon: In Vorbereitung / Coming soon" width="190" height="52">
  &nbsp;
  <img src="assets/readme/download-macos-intel.svg" alt="macOS Intel: In Vorbereitung / Coming soon" width="190" height="52">
  &nbsp;
  <img src="assets/readme/download-windows.svg" alt="Windows: In Vorbereitung / Coming soon" width="190" height="52">
  &nbsp;
  <img src="assets/readme/download-linux-desktop.svg" alt="Linux Desktop: In Vorbereitung / Coming soon" width="190" height="52">
  &nbsp;
  <img src="assets/readme/download-debian-server.svg" alt="Debian Server: In Vorbereitung / Coming soon" width="190" height="52">
</p>
<p align="center"><a href="https://github.com/landjunge/AgentAuthority/archive/refs/heads/master.zip">Quellcode herunterladen / Download source ZIP</a></p>
<!-- AUTO-DOWNLOADS:END -->

### How to get started

**Agent Authority does not yet have a ready-to-use installer.** The download above contains source code. You can use KiraBridge or ThreadDesk without installing anything here.

To set up your own review, follow the [installation instructions](#installation).

<p align="center"><strong>Understand what your AI agents report.</strong></p>

## What Agent Authority does

Agent Authority reads selected local observations and reports task activity, warnings and evidence references for review. It is a read-only observer. Approvals, actions, credentials, budgets and stops stay with the responsible tools and people. An agent's reported result still needs evidence before it can be treated as independently verified.

## Features and status

| Status | Scope |
| --- | --- |
| Available from source | Read selected JSON observations or explicitly opt into the ThreadDesk adapter. Produce text, JSON or an offline HTML report. |
| Experimental | The local macOS development app displays a dashboard, Authority Graph and evidence inspector. Workflow reports surface missing or conflicting metadata. Live Endpoint Security needs separately approved signing and permissions. |
| Planned | Independently verified integration and production rollout. The historical research lab provides evidence only for its modeled experiments. |

### Intel macOS source candidate

The [Tauri host](native/macos/tauri/README.md) runs alongside the AppKit source in this tree. Its native Family menu offers KiraBridge, ThreadDesk, 4AllPass, TollGate, Agent Authority and KirOS. KirOS uses the original header icon. Switching requires a registered product and a confirmed broker receipt. An uncertain result locks further switches for that session.

The [window magnet](docs/UI-SCHEMA.md#magnet-mode-shared-family-window-frame) is shared by AppKit and the Intel Tauri product. Its centered title-bar button is green when enabled (the default). Participating windows overlap at the same outer frame. Switch it off for independent positions, then back on to share the current window’s position and size. The stage and auxiliary windows stay independent.

Inspect an extracted Intel bundle on macOS with `python3 native/macos/tauri/verify_intel.py "/path/to/Agent Authority.app"`. The command reads the main executable and embedded Mach-O files without launching them. Each JSON entry includes the relative path, architectures and SHA-256. A successful scan shows that the detected binaries support x86_64. Bundle completeness, signing and release approval require separate checks.

The stage and local product have separate identities. The release checks still block product distribution. Native runtime verification remains pending.

### KiraBridge work references

For an existing audit event, the exporter can pass an explicit `work_id` in the binding to `project_bridge_task`. In [workflow reports](docs/WORKFLOW-OBSERVATIONS.md), `workflow-inspect` shows this reported reference separately from the evidence ID and attempt. Only `tw-` followed by exactly 32 lowercase hexadecimal digits is valid. Older records remain readable. A name match never supplies a reference. The reference grants no rights and triggers no action.

**Reviewing a retry.** In this source version, compare the reported work reference across attempts, then inspect each attempt’s evidence separately. A shared ID alone cannot establish that the intended session received or completed the work.

<details>
<summary>Download and setup details</summary>

## Downloads

The source preview is **0.3.0a2**. The source ZIP is available above. GitHub currently has no published installer. The Intel macOS bundle described in the development documentation requires its own build and verification.

</details>

## Installation

The local CLI needs Python 3.12+. From the source checkout:

```sh
python3.12 -m venv .venv
.venv/bin/python -m pip install .
.venv/bin/agent-authority inspect --source json-directory --input /path/observations --source-id local-run
```

## Documentation

[Local preview](docs/PRODUCT-PREVIEW.md) · [Observation contract](docs/PRODUCT-OBSERVATION-CONTRACT.md) · [Workflow observations](docs/WORKFLOW-OBSERVATIONS.md) · [macOS development app](native/macos/README.md) · [Research and technical reference](docs/README-REFERENCE-20261130.md)

## License

**Deutsch:** Dieses öffentliche Repository verwendet die **Netzwerkpunkt Personal Use License 1.0**. Der Lizenztext steht in [LICENSE](LICENSE).

**English:** This public repository uses the **Netzwerkpunkt Personal Use License 1.0**. See [LICENSE](LICENSE) for the license text.

Historical revisions published before the license-change commit remain available under the MIT License that applied to them.
