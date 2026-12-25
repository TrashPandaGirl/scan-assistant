SCAN ASSISTANT 1.1 – Windows 11
================================
Konfiguriert für C:\Firma\xScan

UPDATE VON 1.0
Falls ein altes Diagnose-Fenster offen ist: schließen. Dann neues ZIP
entpacken und Installieren.cmd doppelklicken. Vorher deinstallieren ist nicht
nötig. Den alten entpackten Ordner danach löschen.

INSTALLATION
1. ZIP herunterladen und im Explorer mit "Alle extrahieren" entpacken.
2. Am Computer mit dem normalen Windows-Konto anmelden, das künftig scannt.
   Nicht als Administrator und nicht als Scan-Dienstbenutzer anmelden.
3. Im entpackten Ordner Installieren.cmd doppelklicken.
4. Die Erfolgsmeldung abwarten. Neben der Windows-Uhr erscheint ein Symbol
   (ggf. ausgeblendete Symbole über den Pfeil anzeigen).
5. Ein neues Dokument am Kyocera scannen. Nach wenigen Sekunden erscheint
   das Fenster. Das bestehende Adressbuch des Druckers bleibt unverändert.

BEDIENUNG
- PDF öffnen: zeigt das Dokument im Standard-PDF-Programm.
- Dateiname eingeben (mit oder ohne .pdf), Enter oder Umbenennen drücken.
- Das Fenster bleibt im Vordergrund. Nach "PDF öffnen" rückt es in die Ecke
  rechts unten, damit PDF und Eingabefeld gleichzeitig sichtbar sind.
- Überspringen: Datei bleibt endgültig so benannt wie vom Drucker.
- X: nur zurückgestellt. Das Fenster kommt nach 5 Minuten wieder oder sofort
  über Rechtsklick auf das Symbol > Zurückgestellte Scans jetzt anzeigen.
- Warten mehrere Scans, erscheint zusätzlich "Alle überspringen".
- Ist der Name bereits vorhanden, wird nichts überschrieben. Anderen Namen wählen.
- Bei gesperrter PDF ggf. PDF-Programm schließen und erneut umbenennen.
- Weitere Scans werden währenddessen erkannt und einzeln angeboten.
- Das Symbol neben der Uhr öffnet per Doppelklick den Scanordner; per
  Rechtsklick kann das Programm nach Rückfrage beendet werden. Zum Neustart
  Diagnose.cmd doppelklicken.

AUTOSTART UND DATEIEN
Das Programm installiert sich nur für das aktuelle Windows-Konto in
%LOCALAPPDATA%\FirmaScanAssistant und startet mit Windows-Anmeldung.
Windows PowerShell 5.1, Windows Forms und Windows Script Host (JScript) sind
Windows-Bordmittel. Keine Internetverbindung, keine BMD-Anbindung.
Die Ausführungsrichtlinie wird nur für die einzelnen Programmprozesse
umgangen; keine systemweite Änderung. Unternehmensrichtlinien können den
Start trotzdem verhindern. IT-Richtlinien nicht umgehen.
Stürzt das Programm ab oder wird es abgeschossen, startet es sich nach
spätestens etwa 30 Sekunden selbst neu.
Bekannt.txt merkt sich die Namen der bereits behandelten Dateien.
Es werden weder Dateien hochgeladen noch Scan-Inhalte gespeichert.

WICHTIG
- Bei der ersten Installation gelten alle vorhandenen PDFs als erledigt.
  Danach werden auch Scans angeboten, die eingingen, während der Assistent
  nicht lief (zum Beispiel vor der Anmeldung).
- Es werden nur PDF-Dateien erkannt, auch wenn sie von anderen Programmen
  stammen.
- Nur der oberste Ordner wird überwacht, keine Unterordner.
- Das Fenster erscheint, sobald die PDF 3 Sekunden unverändert und vollständig
  ist. Fehlt die Abschlussmarkierung, erscheint es nach 30 Sekunden trotzdem.
- Der Scan-PC muss eingeschaltet und das normale Konto angemeldet sein.
- Bestehende Scan-Dateien werden niemals gelöscht oder überschrieben.
- Bei gleicher Schreibweise bis auf Groß-/Kleinschreibung bleibt der Name
  unverändert. Neue Namen können maximal 180 Zeichen haben.
- Die Dateiberechtigungen des normalen Windows-Kontos müssen das Lesen,
  Umbenennen und Löschen erlauben. Die Installer-Prüfung testet das mit
  einer temporären Datei; vorhandene Scanner-PDFs können abweichende
  Berechtigungen haben.

DEINSTALLATION
Im entpackten ZIP Deinstallieren.cmd doppelklicken, mit demselben Konto
wie bei der Installation. Autostart und lokale Programmdateien werden
entfernt. C:\Firma\xScan und alle gescannten Dateien bleiben erhalten.

FEHLERSUCHE
- Kein Popup? Prüfe zuerst, ob eine neu gescannte PDF im Scanordner liegt
  und ob das Symbol des Assistenten neben der Uhr erscheint.
- Diagnose.cmd starten. Es prüft Installation, Ordner und Autostart, startet
  das Programm bei Bedarf und kann eine Testdatei ablegen. Das Fenster darf
  jederzeit geschlossen werden, der Assistent läuft unabhängig davon weiter.
- Protokoll: %LOCALAPPDATA%\FirmaScanAssistant\Protokoll.log
- Falls Umbenennen an Berechtigungen scheitert, muss der normale
  Windows-Benutzer Änderungsrechte am Ordner und an dessen Dateien erhalten.
- Selbsttest.cmd im entpackten Ordner doppelklicken.
  Er nutzt nur temporäre Testdateien, keine echten Scans.

TESTSTATUS
Erkennung, Warteschlange, Umbenennen und Neustart sind mit PowerShell auf
einem Mac getestet, die Fenster dort nur nachgebildet. Auf echtem Windows
noch zu prüfen: Testscan, X, Überspringen, danach neu anmelden und noch ein
Testscan.
