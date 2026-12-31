<!-- readme-header-v1: Kopf nach ThreadDesk docs/contracts/readme-header-v1.md. Nicht von Hand umgestalten; scripts/readme_header.py apply/check verwenden. -->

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
<p>Öffne das PKG für deinen Mac und folge den Schritten im Installationsprogramm. Die App wird unter <code>/Applications</code> installiert.</p>
<p>Unsigniertes PKG mit Ad-hoc-signierter App ohne Apple-Notarisierung. macOS kann die Installation oder den Start blockieren.</p>
<!-- AUTO-DOWNLOADS:END -->

### So startest du

**Agent Authority ist experimentell.** Oben findest du Vorabversionen zum Installieren für Intel-Macs und Apple Silicon. Sie sind nicht für den Produktivbetrieb freigegeben. Installation und Programmstart sind auf den Zielsystemen noch nicht geprüft. Für KiraBridge oder ThreadDesk musst du hier nichts installieren.

Wenn du eine Auswertung aus dem Quellcode einrichten möchtest, findest du die Schritte unter [Installation](#installation).

<p align="center"><strong>Nachvollziehen, was KI-Agenten melden.</strong></p>

<!-- family-discovery-v1 -->
## Einstieg

**Können einzeln erlaubte, für sich harmlos wirkende Handlungen verschiedener KI-Agenten gemeinsam zu einem gefährlichen oder verbotenen Ergebnis führen? Und mit wie wenig Information lässt sich das erkennen?**

Agent Authority entstand aus dieser Forschungsfrage, nicht aus der Idee, ein Monitoring-Dashboard zu bauen. Die Forschung ging den umgekehrten Weg: mit möglichst wenigen Informationen über Handlungen und ihre Zusammenhänge beginnen und untersuchen, welche zusätzlichen Informationen tatsächlich notwendig sind, um eine gefährliche Kombination zu erkennen. Während herkömmliches Monitoring häufig mit dem Sammeln von Ablaufdaten und Telemetrie beginnt, stehen hier Datensparsamkeit und die gemeinsame Wirkung mehrerer Handlungen im Mittelpunkt. Der experimentelle Kompositionsmonitor arbeitete mit deterministischen Regeln, ohne Sprachmodell im vertrauenswürdigen Entscheidungskern.

Erst im Verlauf der Forschung entwickelte sich daraus Monitoring als praktische Anwendung. Heute ist Agent Authority ein rein lesender Beobachter: Ausgewählte Metadaten, Zusammenhänge und Belegreferenzen machen gemeldete Handlungen und Ergebnisse überprüfbar. Das Programm führt keine Befehle aus, erteilt keine Rechte, entscheidet nicht über Budgets und garantiert nicht, dass gefährliche Handlungen verhindert werden.

**Was wissen wir bisher?** In einer modellierten Laborreihe erkannte der experimentelle Monitor neun von zehn Zielfällen, ohne Fehlalarm in 28 Kontrollfällen. Das sind begrenzte Versuchsergebnisse, kein Nachweis für die Wirksamkeit im produktiven Einsatz. Ob der Ansatz in realen, unterschiedlichen Multi-Agenten-Abläufen zuverlässig funktioniert, ist noch offen.

[Ursprüngliche Forschungsfrage und Technikreferenz](docs/README-REFERENCE-20261130.md#research-question) · [Ergebnisse der Konvergenz-Testreihe](docs/CONVERGENCE-BATTERY-v1-RESULTS.md) · [Forschungsmethode](docs/RESEARCH-METHOD.md)

In der Family sollen die Belege zum selben Auftrag und zur selben Sitzung gehören, die auch die anderen Tools kennen. Die lokale Vorschau kannst du heute mit Beispieldaten ausprobieren. Der durchgängige Einsatz mit den anderen Tools ist noch in Entwicklung.

[KiraBridge Family: Übersicht](https://github.com/landjunge/KiraBridge-Family#readme)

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

### Quellstand für Intel-Macs

Der [Tauri-Host](native/macos/tauri/README.md) ergänzt die bestehende AppKit-Variante. Im nativen Familienmenü stehen KiraBridge, ThreadDesk, 4AllPass, TollGate, Agent Authority und KirOS mit dem ursprünglichen KirOS-Icon zur Wahl. Der Wechsel setzt die registrierte Produktinstallation und eine Bestätigung des Brokers voraus. Bei unklarem Ausgang bleiben weitere Wechsel für diese Sitzung gesperrt.

AppKit und das Intel-Tauri-Produkt verwenden denselben [Fenstermagneten](docs/UI-SCHEMA.md#magnet-mode-shared-family-window-frame). Der grüne Knopf in der Mitte der Titelleiste zeigt den aktiven Standardzustand. Die teilnehmenden Fenster liegen mit demselben Außenrahmen übereinander. Ausschalten erlaubt getrennte Positionen. Beim Einschalten übernimmt die Familie Position und Größe des angeklickten Fensters. Stage und Hilfsfenster bleiben unabhängig.

Prüfe ein entpacktes Intel-Paket unter macOS mit `python3 native/macos/tauri/verify_intel.py "/Pfad/zu/Agent Authority.app"`. Der Befehl liest das Hauptprogramm und eingebettete Mach-O-Dateien, ohne sie zu starten. Jeder JSON-Eintrag enthält den relativen Pfad, die Architekturen und die SHA-256-Prüfsumme. Ein erfolgreicher Lauf belegt die x86_64-Unterstützung der erkannten Programme und Bibliotheken. Vollständigkeit, Signatur und Freigabe sind separat zu prüfen.

Stage und lokales Produkt haben getrennte Kennungen. Die Freigabeprüfungen sperren weiterhin die Produktverteilung. Die native Laufzeitprüfung steht aus.

### KiraBridge-Auftragsbezug

Für ein vorhandenes Audit-Ereignis kann der Exporter die `work_id` ausdrücklich im Parameter `binding` an `project_bridge_task` übergeben. Im [Workflow-Bericht](docs/WORKFLOW-OBSERVATIONS.md) zeigt `workflow-inspect` diesen gemeldeten Bezug getrennt von Beleg-ID und Versuch. Gültig ist nur `tw-` gefolgt von genau 32 Hexziffern (0–9, a–f). Alte Belege bleiben lesbar. Gleiche Namen erzeugen keine Zuordnung. Der Bezug erteilt keine Rechte und löst keine Aktion aus.

**Wiederholungen prüfen.** Vergleiche in diesem Quellstand zuerst die gemeldete Auftragskennung über mehrere Versuche hinweg und prüfe dann die Belege jedes Versuchs einzeln. Eine übereinstimmende ID allein belegt weder die Zustellung an die vorgesehene Sitzung noch den Abschluss.

<details>
<summary>Hinweise zu Downloads und Einrichtung</summary>

## Downloads

Die Quellcode-Vorschau ist **0.3.0a2**. Die macOS-Downloads oben sind separat versioniert.

Für Debian gibt es eine [Vorabversion der Browseransicht als Python-Zipapp](https://github.com/landjunge/AgentAuthority/releases/tag/linux-aa-browser-v0.3.0a2-234b7d46d206). Sie ist kein Debian-Paket und nicht für den Produktivbetrieb freigegeben. Für sie gilt noch der ältere Hinweis, der nur Einsicht und Referenzierung erlaubt, nicht die aktuelle Lizenz.

</details>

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

Private, nicht geschäftliche Nutzung ist kostenlos erlaubt, einschließlich Installation, eigener privater Anpassungen und privatem Self-Hosting. Interner Firmeneinsatz, berufliche Nutzung, Weiterverkauf und kostenpflichtige Dienste benötigen eine vorherige schriftliche Erlaubnis beziehungsweise gesonderte Lizenz des Rechteinhabers. Es gibt keine allgemeine Weiterverteilungserlaubnis.

Maßgeblich ist der deutsche Text. Dies ist keine Open-Source-Standardlizenz; eine anwaltliche Prüfung wurde nicht durchgeführt. Bereits eingeräumte Rechte bleiben bestehen: Frühe Fassungen erschienen unter der MIT-Lizenz, spätere unter einem Source-available-Hinweis mit vorbehaltenen Rechten. Vorhandene Downloads können noch unter ihren damaligen Bedingungen stehen.
