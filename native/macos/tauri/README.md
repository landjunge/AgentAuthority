# Agent Authority auf Tauri

Dieser Kandidat verwendet die gemeinsame Oberfläche für den Graphen, den Inspector und die beiden Showboxen. „Bericht öffnen“ übergibt die Bytes einer ausgewählten JSON-Datei an den lokalen Prozess `AuthorityLocalProjection`. Dieser verwendet die bestehende `AuthorityCore`-Projektion und gibt bei Workflow-Berichten den minimierten Graphen zurück. „Quelle öffnen“ wählt einen Ordner über den macOS-Dialog und liest ihn mit dem gebündelten Python und der bestehenden Engine. Der reguläre Browser-Einstieg verwendet weiterhin den angemeldeten Browserdienst.

Der lokale Paketierer `../scripts/build_app.py` übernimmt einen separat gelinkten Produkt-Host nur mit vollständigem Quellcommit und SHA-256. Der Produktlink allein erteilt keine Freigabe. Die bestehenden Prüfungen zur Produktverpackung und Verteilung bleiben aktiv.

## Lokaler Intel-Build der Stage

Im Stammverzeichnis des Repositories ausführen. Für die Verpackung wird die Tauri-CLI benötigt.

```sh
swift build --package-path native/macos --product AuthorityLocalProjection
python3.12 native/macos/tauri/prepare_assets.py \
  --projection-program native/macos/.build/debug/AuthorityLocalProjection \
  --target x86_64-apple-darwin
python3.12 native/macos/scripts/fetch_runtime.py
python3.12 native/macos/tauri/prepare_folder_assets.py \
  --runtime-python native/macos/.runtime/standalone/python/bin/python3.12
cargo build --manifest-path native/macos/tauri/Cargo.toml --release --locked
cd native/macos/tauri
cargo tauri bundle --bundles app
```

Die Kennung `de.agentauthority.tauri-stage` hält die Testdaten vom regulären Mac-Programm getrennt. Die integrierte Demo wird beim Build aus `AuthorityCore` erzeugt. Zur vollständigen Mac-Abnahme gehören noch die sichtbare Datei- und Ordnerauswahl, vorhandene persönliche Daten und Einstellungen sowie der native Testhost mit seinen Plattformfunktionen.

## Prüfung vor der Produktverpackung

Die Tauri-Quellen unterstützen derzeit die Stage-Verpackung. Cargo und der Tauri-Packager prüfen die wirksame Bundle-Kennung vor dem Build beziehungsweise vor dem Schreiben des Bundles. Beim Start gleicht der ausführbare Host die Kennung des macOS-Bundles mit seiner kompilierten Kennung ab.

Die schreibgeschützten Prüfungen verwenden den gleichen festgeschriebenen Git-Quellsnapshot wie der bestehende AppKit-Packager. Der lokale Plan nennt die noch fehlenden Funktionen der regulär installierten App. Der Produktionsplan ergänzt die Voraussetzungen für aktive Endpoint Security und öffentliche Distribution. Solange die lokale Funktionsparität und Verpackung im Tauri-Host fehlen, enden beide Prüfungen mit Exit-Code 2.

```sh
python3.12 -B native/macos/tauri/release_preflight.py --local-product
python3.12 -B native/macos/tauri/release_preflight.py --production
```

Der lokale Ersatz muss den nativen TestHost samt Berechtigungsanzeige, Probe und Writer sowie den bestehenden Collector-Vertrag erhalten. Die gemeinsame Swift-Bibliothek enthält dafür die Berechtigungsfunktionen und eine lokale Prozessprobe ohne Endpoint-Security-Aufruf. AppKit behält seinen bisherigen TestHost, die Berechtigungslogik, die Endpoint-Security-Probe und den Collector. Die Tauri-Stage bindet die vollständige Bibliothek nicht ein.

Eine tatsächlich aktivierte Endpoint-Security-Erweiterung braucht passende Apple-Provisionierung und die Berechtigungen ihres eigenen Collectors. Die Developer-ID-Distributionssignatur und Notarisierung betreffen die öffentliche Verteilung. Für die spätere lokale Qualifizierung gilt die belegte Funktionsparität zur bestehenden AppKit-Installation. [Nativer TestHost und externe Voraussetzungen](../README.md#macos-test-host-and-real-external-prerequisites)

### Wiederverwendung des bestehenden TestHost-Fensters

`AuthorityTestHostUI` enthält den bestehenden nativen `NSViewController` mit denselben Zeilen, Beschriftungen und Layoutmaßen. Die Oberfläche erhält lokal übersetzte Texte, Statusschlüssel und einen festen Satz typisierter Aktionen. Ohne gebundene Aktionen bleiben die entsprechenden Bedienelemente deaktiviert. Der eigenständige AppKit-Host behält seine eigenen Bedienelemente. Die Tauri-Stage bindet dieses Modul nicht.

Der native Swift-Produktadapter für Tauri verwendet `AuthorityTestHostRuntime` für Fenster, PermissionHost, die bestehenden Aktionen und den unveränderten CollectorClient. Der Quelladapter exportiert `authority_open_product_test_host() -> Int32` als parametrierungsfreien Aufruf für den Hauptthread. Es meldet `1` für das angezeigte Fenster und `0` für einen nicht verfügbaren Aufruf. Der Adapter prüft Prozessbenutzer, Kennung, kanonischen Installationsort, laufende Binärdatei und Paketressourcen vor dem Aufbau des Fensters. Er vergleicht den CodeDirectory-Hash des laufenden Prozesses mit dem streng geprüften Bundle und gleicht die Signaturkennungen und Team-Metadaten von Host und Collector ab. Ein lokal ad hoc signiertes Produkt ohne Team bleibt möglich. Dieser Fall beansprucht keinen aktiven Endpoint-Security-Collector.

Der Adapter prüft den Produktumfang erneut vor jeder TestHost-Aktion. Die vorhandenen AppKit-Handler entscheiden weiterhin erst bei der jeweiligen Aktion über Freigaben, Probe, Writer und authentifizierten XPC. Die Tauri-Stage und andere Review-Rollen können den Adapter nicht öffnen. Der Swift-Produktadapter ist im Pfad des Stage-Builds nicht eingebunden und erzeugt keinen Renderer-Befehl.

### Nativer Produktmenü- und Linkplan

Das ausdrückliche Cargo-Feature `local-product-testhost` ist für die kanonische Kennung `de.agentauthority.observer`, den Produktnamen `Agent Authority` und das Tauri-Executable `agent-authority-desktop` vorgesehen. Es verlangt `bundle.active=false`. Das Overlay `local-product-testhost.config.json` enthält genau diese Einstellungen. Das Feature linkt das statische SwiftPM-Produkt `AuthorityTauriProductTestHost` und nimmt den nativen Menüpunkt „Testhost öffnen“ auf. Der Menühandler ruft ausschließlich den parameterlosen ABI auf dem Hauptthread auf. Er verlangt vorher das sichtbare lokale Hauptfenster und den live bestätigten kanonischen Prozess. Der anschließende Swift-Adapter prüft Signatur und Ressourcen erneut.

Der geplante Cargo-Link verwendet nach abgestimmter Freigabe den vorbereiteten normalen Tauri-Ressourcenstand und ein vom Stage-Zielverzeichnis getrenntes Ziel. Im Verzeichnis `native/macos/tauri` lautet die Buildform:

```sh
product_target=$(mktemp -d)
TAURI_CONFIG=$(cat local-product-testhost.config.json) CARGO_TARGET_DIR="$product_target" \
  cargo build --release --jobs 1 --offline --locked --features local-product-testhost
```

Der Standard-Build kompiliert und linkt weiterhin allein das Stage-Statusmenü und enthält den Produkt-ABI nicht. Stage und Review werden mit dem Produkt-Feature abgelehnt. Die Produktkennung ohne das Feature wird ebenfalls abgelehnt. Der unabhängige Tauri-Bundle-Hook und die Freigabeprüfungen sperren weiterhin die kanonische Produktverpackung. Dieser Linkplan erzeugt kein freigegebenes App-Bundle.

Bei einer gültig ad hoc signierten lokalen App darf `AAExpectedTeam` leer sein oder fehlen. Probe, Writer und eingebetteter Collector bleiben erforderlich. Fehlende Team-Metadaten dürfen keinen XPC-Peer qualifizieren. Die vorhandenen Prüfungen für System-Extension-Berechtigung, Team-Identität und authentifizierten XPC bleiben in den nativen Handlers aktiv.

Der Produktpfad übergibt das bestehende, begrenzte Writer-`GraphDocument` einseitig vom nativen TestHost an das bekannte lokale Hauptfenster. Die vorhandenen XPC- und Writer-Voraussetzungen bleiben Voraussetzung für einen echten Writer-Lauf. Die Projektion im ad-hoc-Entwicklungsstand wird ausschließlich mit synthetischen Ereignissen geprüft. Der erneute Tauri-Link und die Produktlaufzeit stehen aus.

## Systemstatus der Stage

Im nativen Menü „Systemstatus (Stage)“ liest „Status prüfen“ die macOS-Freigaben für Bedienungshilfen und Bildschirmaufnahme der laufenden Stage-App. Bis zur Auswahl bleiben beide Anzeigen ungeprüft. Der kleine native Adapter enthält nur die beiden Preflight-Funktionen. Die separate Prüfung der Stage-Verpackung und die Abnahme des vollständigen lokalen TestHosts stehen noch aus.

## Fensterverhalten

Ein Klick auf das Dock-Symbol holt das vorhandene Hauptfenster zurück, auch wenn es ausgeblendet oder minimiert ist. Die aktuelle Ansicht und Auswahl bleiben dabei erhalten. Schließen und Beenden folgen dem normalen Verhalten der Anwendung.

Startet die Stage erneut am selben Pfad, aktiviert sie die ältere exakt passende Instanz. Stage-Testkopien an anderen Pfaden haben ihre eigene Instanz. Das reguläre Tauri-Produkt lässt sich nur an einem der beiden kanonischen Installationsorte mit `Contents/MacOS/agent-authority-desktop` starten. Ein laufender AppKit-Produktprozess, eine andere registrierte Produktkopie oder eine unklare Instanz mit derselben Produktkennung blockiert vor dem ersten WebView, damit nicht zwei Prozesse das Produktprofil übernehmen. Eine erneute gleiche Produktinstanz übergibt an den älteren Owner.

Beim regulären Beenden räumt die Anwendung ihre laufenden Hilfsprozesse für Berichtsprojektion und Ordneranalyse auf.

## Familienwechsel

Der native Tauri-Host enthält ein Familienmenü mit KiraBridge, ThreadDesk, 4AllPass, TollGate, Agent Authority und KirOS. Es setzt die reguläre Kennung `de.agentauthority.observer` und die kanonische Installation unter `/Applications/Agent Authority.app` oder `~/Applications/Agent Authority.app` voraus. Beim Klick prüft der Host zusätzlich das eigene registrierte Hauptfenster und offene Systemdialoge. Der KiraBridge-Broker prüft die tatsächliche Registrierung und die lokale Freigabe mit der nativen Prozess-ID erneut.

KirOS verwendet das Originalbild `np-appbar-kiros-dark-128.png` aus den AppKit-Header-Ressourcen. Das Menü bettet es beim Kompilieren ein. Der Fenstermagnet ist im lokalen Produkt an das Hauptfenster gebunden.

Wenn der Broker den Fensterwechsel nicht eindeutig bestätigt, meldet das Menü einen unklaren Ausgang. Bis zum Beenden der App bleibt ein weiterer Wechsel gesperrt. Der Testkandidat behält seine eigene Bundle-Kennung. Die Abnahme mit der registrierten Tauri-App und den anderen Familienprogrammen steht noch aus.

## Fenstermagnet

Vor dem ersten Anzeigen setzt der native Host den zentrierten Magnetknopf in die Titelleiste. Das Fenster übernimmt bei laufenden Familienprogrammen deren gemeinsamen Außenrahmen. Ohne laufende Partner beginnt es zentriert im nutzbaren Bildschirmbereich. Nur das aktive Hauptfenster veröffentlicht Bewegungen und Größenänderungen. Grün bedeutet eingeschaltet. Ein Klick trennt die Fenster, der nächste legt sie auf den Rahmen des angeklickten Fensters. Der Zustand wird über dasselbe Swift-Modul wie in AppKit gespeichert. Ein unlesbarer oder unbekannter Zustand deaktiviert den Knopf und bleibt erhalten.

Stage, TestHost und Dialoge nehmen nicht teil. Es gibt keinen neuen WebView-Befehl. Die isolierten Tests laufen auf macOS über `python3.12 -IB -m unittest discover -s native/macos/tauri/tests -p test_window_magnet.py` aus dem Projektstamm. Sie verwenden ein temporäres Familienverzeichnis und simulierte Fenster.

## Persönliche Showboxen beim Wechsel übernehmen

Das regulär installierte Programm mit Kennung `de.agentauthority.observer` übernimmt beim Start je Seite die alten Kampagnen, Medien, Auswahl und Aktivierungseinstellung. Es liest den alten WebKit-Speicher schreibgeschützt. Erst nach vollständiger Prüfung wird der jeweilige Kanal in den neuen Speicher übernommen. Vorhandene Daten und Einstellungen im neuen Speicher haben Vorrang. Der Testkandidat bleibt mit seiner eigenen Kennung vom alten Speicher getrennt.

```sh
node --test native/macos/tauri/tests/legacy-showbox.test.mjs
```
