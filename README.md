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

<p align="center"><strong>Understand what your AI agents report.</strong></p>

<!-- family-discovery-v1 -->
## Start here

**See what an AI reports doing and what evidence supports it.**

Think of Agent Authority as an inspection log for AI work. If an agent says a task is done, you can review its report and the evidence referenced there. A report alone is not proof that the work succeeded. Agent Authority observes; it does not run commands, grant access or set budgets.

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

## Downloads

The source preview is **0.3.0a2**. The source ZIP is available above. GitHub currently has no published installer. The Intel macOS bundle described in the development documentation requires its own build and verification.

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
