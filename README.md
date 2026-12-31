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

<!-- README-MEDIA:START -->
## Screenshots

Actual macOS screenshots from 26 December 2026. Image previews open the full-size originals. The screenshots will be replaced as the UI is updated.

_macOS 0.1.0 · synthetic example data (50 agents); current installed UI._

<p align="center">
  <a href="assets/readme/media/agentauthority-01-overview.png" title="Overview"><img src="assets/readme/media/agentauthority-01-overview.png" alt="Overview" width="220"></a>
  <a href="assets/readme/media/agentauthority-02-actions.png" title="Actions"><img src="assets/readme/media/agentauthority-02-actions.png" alt="Actions" width="220"></a>
  <a href="assets/readme/media/agentauthority-03-evidence.png" title="Evidence"><img src="assets/readme/media/agentauthority-03-evidence.png" alt="Evidence" width="220"></a>
  <a href="assets/readme/media/agentauthority-04-graph.png" title="Graph"><img src="assets/readme/media/agentauthority-04-graph.png" alt="Graph" width="220"></a>
</p>

<!-- README-MEDIA:END -->


<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/design/wordmarks/AgentAuthority-dark.svg"><img src="assets/design/wordmarks/AgentAuthority-light.svg" alt="Agent Authority" width="352"></picture></p>

<!-- AUTO-DOWNLOADS:START -->
<p align="center">
  <a href="https://github.com/landjunge/AgentAuthority/releases/download/aa-pkg-v0.1.0-build5-arm64-81ad393dada9-70849b08/Agent-Authority-0.1.0-build5-macOS-arm64.pkg" title="macOS Apple Silicon · PKG aa-pkg-v0.1.0-build5-arm64-81ad393dada9-70849b08"><img src="assets/readme/download-macos-apple-silicon-pkg.svg" alt="Download macOS Apple Silicon · PKG" width="190" height="52"></a>
  &nbsp;
  <a href="https://github.com/landjunge/AgentAuthority/releases/download/aa-pkg-v0.1.0-build5-x86_64-81ad393dada9-04582c6f/Agent-Authority-0.1.0-build5-macOS-x86_64.pkg" title="macOS Intel · PKG aa-pkg-v0.1.0-build5-x86_64-81ad393dada9-04582c6f"><img src="assets/readme/download-macos-intel-pkg.svg" alt="Download macOS Intel · PKG" width="190" height="52"></a>
  &nbsp;
  <img src="assets/readme/download-windows.svg" alt="Windows: In Vorbereitung / Coming soon" width="190" height="52">
  &nbsp;
  <img src="assets/readme/download-linux-desktop.svg" alt="Linux Desktop: In Vorbereitung / Coming soon" width="190" height="52">
  &nbsp;
  <img src="assets/readme/download-debian-server.svg" alt="Debian Server: In Vorbereitung / Coming soon" width="190" height="52">
</p>
<p align="center"><a href="https://github.com/landjunge/AgentAuthority/archive/refs/heads/master.zip">Quellcode herunterladen / Download source ZIP</a></p>
<p>Open the PKG for your Mac and follow the installation steps. The app installs in <code>/Applications</code>.</p>
<p>Unsigned PKG with an ad hoc signed app and no Apple notarization. macOS may block installation or launch.</p>
<!-- AUTO-DOWNLOADS:END -->

### How to get started

**Agent Authority is experimental.** Preview installers for Intel and Apple Silicon Macs are linked above. They are not approved for production use, and installation and app launch have not yet been verified on the target systems. You can use KiraBridge or ThreadDesk without installing anything here.

To run your own review from source, follow the [installation instructions](#installation).

<p align="center"><strong>Understand what your AI agents report.</strong></p>

<!-- family-discovery-v1 -->
## Start here

**Can individually authorized, seemingly harmless actions by different AI agents combine into a dangerous or forbidden outcome? How little information is needed to recognize that outcome?**

Agent Authority began with this research question, not with the idea of building a monitoring dashboard. The research took the reverse approach: start with minimal information about actions and their relationships, then investigate which additional information is actually needed to detect a dangerous combination. Unlike conventional observability, which often starts with collecting traces and telemetry, this approach puts data minimization and cumulative effects at the center. The experimental composition monitor used deterministic rules without a language model in its trusted decision core.

Monitoring emerged later as a practical application of the research. Today Agent Authority is a read-only observer: it reads selected metadata, relationships and evidence references to make reported actions and task outcomes reviewable. It does not execute commands, grant access, set budgets or guarantee that dangerous actions will be prevented.

**What is known so far?** In one modeled laboratory series, the experimental monitor detected nine of ten target cases, with no false alarms in 28 control cases. These are limited experimental results, not proof of effectiveness in production. Whether the approach works reliably across real, heterogeneous multi-agent workflows remains an open question.

[Original research question and technical reference](docs/README-REFERENCE-20261130.md#research-question) · [Convergence battery results](docs/CONVERGENCE-BATTERY-v1-RESULTS.md) · [Research method](docs/RESEARCH-METHOD.md)

In the Family, it's meant to connect evidence to the same task and session that the other tools know about. You can try the read-only local preview with example data now. The end-to-end integration is still in development.

[KiraBridge Family overview](https://github.com/landjunge/KiraBridge#the-kirabridge-family)

**Contribute:** [See open tasks and report issues](https://github.com/landjunge/AgentAuthority/issues).

**Good first issues:** [Generate the first sample report](https://github.com/landjunge/AgentAuthority/issues/75) · [Distinguish source preview and development build](https://github.com/landjunge/AgentAuthority/issues/76).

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

The source preview is **0.3.0a2**. Mac downloads above are versioned separately.

For Debian, there is a [preview of the browser view as a Python zipapp](https://github.com/landjunge/AgentAuthority/releases/tag/linux-aa-browser-v0.3.0a2-234b7d46d206). It is not a Debian package and is not approved for production use. It carries the older notice that permits viewing and referencing only, not the current license.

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

This public repository uses the **Netzwerkpunkt Personal Use License 1.0**. See [LICENSE](LICENSE) for the license text.

Private, non-business use is free, including installation, private modifications and private self-hosting. Internal business or professional use, resale and paid services require prior written permission or a separate license from the rightsholder. No general redistribution permission is granted.

The German text governs. This is not a standard open-source license and has not undergone legal review. Rights already granted remain intact: early revisions were published under the MIT License, later ones under a source-available notice with all rights reserved. Existing downloads may retain their original terms.
