# Changelog

## [2.1.1] - 01-12-26
### Added
 - La definizione di "Active basso" è cambiata: non si usa più la soglia fissa activeLowPct (25%), ma il confronto tra le zone Travel del canale: Active ≤ Sag (tempo in zona Active minore o uguale al tempo in zona Sag). Il parametro activeLowPct viene eliminato.
### Changed
### Fixed

## [2.1.0] - 27-11-26
### Added
 - importazione file csv (da testare)
 - metriche median peak e p95 del travel + differenze nel canale combined
 - ID delle regole e note
### Changed
 - rule priority: 1: Spring, 2: Spacer, 3: Rebound, 4: Compression.
### Fixed

## [2.0.3] - 23-11-26
### Added
### Changed
### Fixed
- riconnessione automatica BLE dopo download csv
- miglioramento cimunicazione BLE

## [2.0.2] - 19-11-26
### Added
### Changed
- Nel balance combinato compressionRatio (CSR) e reboundRatio (RSR) come  m_fork / m_shock (numeratore sempre la forcella)
- In _buildDampingView: Titolo "SPEED VS TRAVEL", sottotitolo "Peak speed by position in the stroke".
- formato data 20-01-26 08:00
- massimi assi speed balance VP95
### Fixed

## [2.0.1] - 16-11-26
### Added
### Changed
### Fixed
 - grafico travel distribution combined non ricalcolato ma con i valori già calcoalti dai singoli canali, e con calcolo su finestra attiva

## [2.0.0] - 14-11-26
### Added
- aggiunto motore di regole
### Changed
### Fixed

## [1.5.4] - 13-11-26
### Added
 - rilevamento pause con warnings e ricalcolo metriche basate sul tempo
### Changed
### Fixed
- eliminato dynamic sag per canale combined
- pulizia parametri inutilizzati

## [1.5.3] - 11-11-26
### Added
- Tab "Travel" nel canale Combined con istogramma comparativo Fork/Rear (visibile in modalità Basic).
### Changed
- dimensione bucket per travel distribution e stroke lenght distribution = 2.5%; aggiunto parametro travelBucketPct in app_config.
- rimosse etichette asse Y nei grafici di distribuzione corsa per maggiore pulizia visiva.
- rinominata tab "Travel" in "Summary 2" nel canale Combined.
### Fixed

## [1.5.2] - 09-11-26
### Added
### Changed
### Fixed
- cambiare i grafici travel distribution e stroke lenght distribution, usando i dati dello shock e non della ruota.

## [1.4.2] - 07-11-26
### Added
- analysis widget per gedtire testi ed etichette in analysis screen
### Changed
### Fixed

## [1.4.1] - 03-11-26
### Added
- aggiunto swithc in setting screen per vista basci e vista advanced (i sotto schermi damping ed extra per i canali fork e shock;
i sotto schermi travel cloud e speed del canale combined.)
### Changed
### Fixed
 
## [1.3.1] - 19-10-26
### Added
### Changed
### Fixed
- LRsag al 30%

## [1.3.0] - 9-10-26
### Added
- gestione delle micro-inversione con ampiezza minima e N campioni
- contatore di eventi di compressone e estensione nella tab extra
### Changed
### Fixed

## [1.2.0] - 8-10-26
### Added
- metriche combined (in progress)
### Changed
### Fixed

## [1.1.3] - 7-10-26
### Added
- Funzione di trim file CSV con precisione microsecondi e anteprima della nuova durata.
- Funzione di rinomina file CSV con validazione dei caratteri e conferma.
- pulsante default setting
### Changed
- Layout lista sessioni in Analysis Screen: icone spostate sotto i testi per ottimizzare lo spazio.
- Etichette grafico SUMMARY rinominate in "DYNAMIC SAG" e spostate sul lato sinistro.
### Fixed
- Allineamento verticale degli assi nei grafici di analisi.
- applicazione immediata setting

## [1.1.2] - 5-10-26
### Added
### Changed
metriche extra: dettagli aggiuntivi a scomparsa
### Fixed
preview csv in analysis screen a 500 righe
app option screen 100% dell'altezza schermo
bike setup screen 100% dell'altezza schermo
allineamento asse spostamento nel grafico in summary

## [1.1.1] - 4-9-26
### Added
### Changed
refactoring download singolo file csv
### Fixed
