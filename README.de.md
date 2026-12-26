<!-- README-LANGUAGES -->
<p align="center"><a href="README.md">English</a> &nbsp;|&nbsp; <strong>Deutsch</strong></p>

<p align="center">
  <img src="assets/readme/normalized/Agent-Authority-large.svg" alt="Agent Authority" width="256" height="256">
</p>

<p align="center">
  <a href="https://github.com/landjunge/KiraBridge/blob/main/README.de.md" title="KiraBridge"><img src="assets/readme/normalized/KiraBridge-small.svg" alt="KiraBridge" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/ThreadDesk/blob/main/README.de.md" title="ThreadDesk"><img src="assets/readme/normalized/ThreadDesk-small.svg" alt="ThreadDesk" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/4AllPass/blob/main/README.de.md" title="4AllPass"><img src="assets/readme/normalized/4AllPass-small.svg" alt="4AllPass" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/TollGate/blob/main/README.de.md" title="TollGate"><img src="assets/readme/normalized/TollGate-small.svg" alt="TollGate" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/BlockDesign/blob/main/README.de.md" title="BlockDesign"><img src="assets/readme/normalized/BlockDesign-small.svg" alt="BlockDesign" width="48" height="48"></a>
  &nbsp;
  <a href="https://github.com/landjunge/KirOS/blob/main/README.de.md" title="KirOS"><img src="assets/readme/normalized/KirOS-small.svg" alt="KirOS" width="48" height="48"></a>
</p>

<!-- README-MEDIA:START -->
## Einblicke

Echte macOS-Aufnahmen vom 26. Dezember 2026. Ein Klick öffnet das Original in voller Größe. Die Bilder werden bei UI-Updates ersetzt.

_macOS 0.1.0 · synthetische Beispieldaten (50 Agenten); aktueller installierter Iststand._

<p align="center">
  <a href="assets/readme/media/agentauthority-01-overview.png" title="Übersicht"><img src="assets/readme/media/agentauthority-01-overview.png" alt="Übersicht" width="220"></a>
  <a href="assets/readme/media/agentauthority-02-actions.png" title="Aktionen"><img src="assets/readme/media/agentauthority-02-actions.png" alt="Aktionen" width="220"></a>
  <a href="assets/readme/media/agentauthority-03-evidence.png" title="Nachweise"><img src="assets/readme/media/agentauthority-03-evidence.png" alt="Nachweise" width="220"></a>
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

<p align="center"><strong>Nachvollziehen, was KI-Agenten melden.</strong></p>

<!-- family-discovery-v1 -->
## Einstieg

**Sieh nach, was eine KI getan haben will und welche Belege es dafür gibt.**

Agent Authority ist wie ein Prüfprotokoll für KI-Arbeit. Wenn ein Agent meldet, dass ein Auftrag fertig ist, kannst du seine Meldung und die verlinkten Belege prüfen. Die Meldung allein beweist noch nicht, dass die Arbeit erfolgreich war. Agent Authority beobachtet nur. Es führt keine Befehle aus, erteilt keine Freigaben und entscheidet nicht über Kosten.

In der Family sollen die Belege zum selben Auftrag und zur selben Sitzung gehören, die auch die anderen Tools kennen. Die lokale Vorschau kannst du heute mit Beispieldaten ausprobieren. Der durchgängige Einsatz mit den anderen Tools ist noch in Entwicklung.

[KiraBridge Family: Übersicht](https://github.com/landjunge/KiraBridge#the-kirabridge-family)

**Mitmachen:** [Offene Aufgaben und Fehler ansehen](https://github.com/landjunge/AgentAuthority/issues).

**Erste Aufgaben zum Mitmachen:** [Ersten Beispielbericht erzeugen](https://github.com/landjunge/AgentAuthority/issues/75) · [Vorschau und Entwicklungsbuild unterscheiden](https://github.com/landjunge/AgentAuthority/issues/76).

## Nutzen

Agent Authority liest ausgewählte lokale Beobachtungen und macht gemeldete Aufgabenaktivität, Warnungen und Belegreferenzen prüfbar. Rechte, Aktionen, Zugangsdaten, Budgets und Stopps bleiben bei den zuständigen Werkzeugen und Menschen. Ein gemeldetes Ergebnis wird erst durch unabhängige Belege bestätigt.

## Funktionen und Stand

| Stand | Umfang |
| --- | --- |
| Im Quellcode verfügbar | Ausgewählte JSON-Beobachtungen lesen oder den ThreadDesk-Adapter ausdrücklich wählen. Text-, JSON- und offline lesbare HTML-Berichte erzeugen. |
| Experimentell | Die lokale macOS-Entwicklungsapp zeigt Dashboard, Authority Graph und Belegdetails. Workflow-Berichte zeigen fehlende oder widersprüchliche Metadaten. Live Endpoint Security benötigt separat freigegebene Signierung und Berechtigungen. |
| Geplant | Unabhängig geprüfte Integration und produktive Einführung. Das historische Forschungslabor belegt seine modellierten Experimente. |

## Downloads

Die Quellcode-Vorschau ist **0.3.0a2**. Oben steht das Quellcode-ZIP bereit. Auf GitHub gibt es derzeit keinen veröffentlichten Installer. Für das beschriebene Intel-macOS-Paket gelten die eigenen Build- und Prüfschritte der Entwicklungsdokumentation.

## Installation

Die lokale CLI benötigt Python 3.12+. Im Quellordner ausführen:

```sh
python3.12 -m venv .venv
.venv/bin/python -m pip install .
.venv/bin/agent-authority inspect --source json-directory --input /pfad/beobachtungen --source-id lokaler-lauf
```

## Dokumentation

[Lokale Vorschau](docs/PRODUCT-PREVIEW.md) · [Beobachtungsvertrag](docs/PRODUCT-OBSERVATION-CONTRACT.md) · [Workflow-Beobachtung](docs/WORKFLOW-OBSERVATIONS.md) · [macOS-Entwicklungsapp](native/macos/README.md) · [Forschungs- und Technikreferenz](docs/README-REFERENCE-20261130.md)

## Lizenz

Dieses öffentliche Repository verwendet die **Netzwerkpunkt Personal Use License 1.0**. Der Lizenztext steht in [LICENSE](LICENSE).

Frühere Revisionen, die vor dem Lizenzwechsel veröffentlicht wurden, bleiben unter der MIT-Lizenz verfügbar, die für sie galt.
