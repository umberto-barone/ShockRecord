# shockrecord

Introduzione
Questa app deve gestire codice arduino eseguito su esp32 (da ora in poi firmware) al quale si collega normalmente tramite BLE e, all’occorrenza tramite wifi AP creato su esp32 per ricevere file csv presenti su una scheda SD, la ESP32 espone un server Web (HTTP GET/POST). Questa APP deve quindi salvare e gestire sia dei setting sia dei file.
Questa APP deve eseguire dei calcoli sui dati presenti sui file csv e presentare i risultati tramite grafici o presentando i valori calcolati.
Un file csv si chiamerà RideX dove X è un numero progressivo; le prime righe del file contengono dei metadati da leggere e estrarre info, alcune necessarie per il calcolo, mentre il resto delle righe contiene i dati campionati dal firmware; possiamo avere anche 120000 righe.
Assicurati di includere il pacchetto permission_handler e gestire la richiesta dei permessi per Bluetooth Scan, Bluetooth Connect e Fine Location all'avvio dell'app.

STORAGE

TIPO DI DATO    -   TECNOLOGIA FLUTTER  -   SCOPO

Settings Generali   -   shared_preferences  -   Valori di soglia e frequenza

Setup Bici  -   sqflite -   Gestione di profili multipli (Save, Load, Delete).

Dati Telemetria -   path_provider   -   Salvataggio dei file RideX.csv nella memoria interna.

PACKAGES

FUNZIONALITA'    -   PACKAGE    -   MOTIVAZIONE TECNICA

Grafici -   fl_chart    -   Rendering tecnico di grandi dataset di telemetria.


Download WiFi   -   wifi_iot / dio  -   Gestione efficiente del trasferimento file CSV dall'AP.

Lettura CSV -   csv -   Estrazione metadati e campionamenti

Persistenza Dati    -   sqflite / shared_preferences    -   Salvataggio di setup bici e opzioni app


3/3/26 CONFIGURAZIONI
Prevedere un file un file di Configurazione Centrale chiamato app_config.dart nella cartella lib/services/. 
Questo file conterrà una classe con variabili statiche (costanti). 
In questo modo:
1. Unico punto di modifica: Se decidi che il "Bottom Out" deve essere al 92% invece che al 95%, cambi un solo numero.
2. Codice pulito: I tuoi file di logica non avranno numeri "magici" (hardcoded) sparsi qua e là.
3. Facilità di manutenzione: Puoi separare i parametri tecnici (fisica) da quelli grafici (UI).


FILE CSV
I file csv vengono generati dal firmware e salvati su SD, frequenza di campionamento attuale 200 Hz.
Struttura del CSV
METADATA
FileName:Ride21.csv
Date:20-01-26
Config:{...}
Duration:00m 12s
ENDMETADATA
us,Fork_mm,shock_mm

I dati sono presenti in 3 colonne separati da una ,
us,Fork_mm,shock_mm
123760,43.0,5.0

Per ogni riga nella prima colonna c’è il timestamp in microsecondi, 
nella seconda colonna c’è lo spostamento in mm che corrisponde alla posizione di affondamento attuale della forcella, nella terza c’è lo spostamento in mm che corrisponde alla posizione di affondamento attuale dello shock. Un valore positivo delle velocità indica che la sospensione si sta comprimendo, un valore negativo delle velocità indica che la sospensione si sta estendendo. I calcoli saranno eseguiti su questi dati.

GRAFICA e UI
La grafica della UI deve essere chiara, tecnica ed accattivante; il tema principale dei colori è:
• Sfondo grigio chiaro
• Elementi grigio scuro
• Testo di titoli, pulsanti e bottoni arancione
• Altro testo nero
• Il font dei testi deve essere chiaro, tecnico, es. JetBrains Mono
• Lo sfondo della barra del titolo e bottom bar nero
• Le icone presenti nelle barre superiori ed inferiori bianche con sfondo nero, arancione quando seelzionate
Le schermate dell’app sono:
1. Splash screen
2. Setting
3. Bike setup
4. Manager
5. Analysis
Le schermate da 2 a 5 devono essere raggiungibili da menu laterale a scomparsa oltre che dalle icone in basso.
   Le schermate da 2 a 5 hanno delle impostazioni comuni:
   • Barra del titolo in alto; al centro il nome della schermata, in alto a sinistra il pulsante per aprire il menu, a destra un’icona di uscita alla cui pressione compare un notifier con la domanda EXIT? E due pulsanti, yes e no; yes fa uscire dall’app, no chiude il notifier
   • Bottom bar in basso con le icone delle 4 schermate app setting-bike-setup-manager-analysis
   • Il menu laterale a scomparsa, oltre al collegamento alle schermate ha altri collegamenti:
   ◦ About
   ◦ Help
   
Splash Screen
La schermata 1 splash screen è di avvio, durata 2 secondi; mostra il logo al centro (logo.jpg), in alto come titolo
il nome dell’app “SHOCK RECORD”,
sotto al titolo in piccolo la versione dell’app, cominciamo da “V2.00.1” e la versione del firmware “V2.00.1”; 
in questa schermata in basso in piccolo mettiamo il copyright “Umberto Barone © 2026”. 
versione dell'app e versione del firmware vanno inserite come variabili in app_config.dart

SHCERMO ANALYSIS
La schermata analysis gestisce i fil csv scaricati su app ed elabora i dati mostrandoli sotto forma di grafici o valori calcolati; 
innanzitutto deve mostrare la tabella dei file presenti su app uguale a quella della schermata manager.
Devono esserci tre icone, una per condividere il file una per  analizzare il file ed un'altra per cancellare dal telefono un file Ride.
Quando viene analizzato un file Ride d la tabella ed i pulsanti scompaiono e vengono mostrati i risultati dei calcoli ed nella top bar il nome del file
senza estensione, in piccolo il nome del setup bici memorizzato nel file e a sinistra un pulsante per tornare alla visualizzazione iniziale di questa schermata.

Calcoli
Il sistema riceve un file CSV con campionamento a 200 Hz e tre colonne:
genera una classe Dart chiamata ShockAnalyzer che implementi la seguente logica:
1. Parametri e Variabili Dinamiche:
   • Il costruttore deve accettare: maxTravel (es. 170.0), bottom Out Threshold (95%) e travel Length Threshold (es. 5.0). 
   maxTravel è un metadato del file csv 3/3/26 se aggiunto considerare anche il filtro sulla durata
   • Calcola internamente la variabile bottomOutLimit = maxTravel * bottom Out Threshold.
2. Analisi per Cicli (Stroke Analysis):
   Identifica ogni 'ciclo' di compressione. Un ciclo inizia quando la velocità diventa positiva (> 0) e termina quando la velocità diventa negativa (< 0).
   Per ogni ciclo di compressione, individua il valore massimo di spostamento raggiunto (peakDisplacement) ed il valore massimo di velocitè (maxSpeedCompression).
   Identifica ogni 'ciclo' di estensione. Un ciclo inizia quando la velocità diventa negativa (< 0) e termina quando la velocità diventa positiva (> 0).
   Per ogni ciclo di estensione, individua il valore massimo di spostamento raggiunto (peakDisplacement) che in questo caso sarà negativo 
   e individua il valore minimo di velocità (maxSpeedExtension).
   quando chiudi un ciclo, calcoliamo la lunghezza usando lo spostamento del punto precedente records[i - 1].displacement (il vero picco o fondo corsa) 
   invece del punto corrente
   Filtro Rumore: Se il valore assoluto del peakDisplacement di un ciclo è inferiore a travelLengthThreshold (5mm), scarta l'intero ciclo. 3/3/26 se aggiunto considerare anche il filtro sulla durata
   Ignora tutti i dati iniziali finché la velocità non passa da un valore <= 0 a un valore > 0 (questo garantisce di iniziare l'analisi dal primo ciclo completo di compressione). 
   Solo dopo questo primo passaggio inizia a processare i cicli e i Bottom Out come definito in precedenza. Applica la stessa logica alla fine del file: scarta l'ultimo ciclo incompleto.
3. Conteggio Bottom Out (basato sui cicli):
      Per ogni ciclo di compressione valido identificato:
      Se peakDisplacement è compreso tra bottomOutLimit e maxTravel, incrementa di 1 il contatore bottomOutCount.
      Se peakDisplacement è superiore a maxTravel, incrementa di 1 il contatore fullBottomOutCount.
4. Calcolo Ride Height (Sag Dinamico):
Media della posizione di tutti i campioni di spostamento, escludendo i valori in cui lo spostamento è 0.
5. C/R speed ratio
  calcola i valori medi delle velocità di compressione e velocità di estensione, ed il loro rapporto C/R
5. Travel Distribution:
   Calcola la percentuale di tempo totale trascorsa nelle 4 zone: Extension (<15% di maxTravel), Sag (15-35%), Active (35-80%), Deep (>80%).
   Requisiti di Output:
   • Crea un metodo analyze(String csvData) che restituisca un oggetto AnalysisResult.
   • Poiché il file può contenere decine di migliaia di righe, ottimizza il ciclo di analisi e suggerisci come usare compute() o un Isolate per non bloccare la UI di Flutter."
   Suggerimenti per l'implementazione in Android Studio
   1. Modello Dati: Chiedi a Gemini di creare anche una classe TelemetryRecord per mappare ogni riga del CSV in modo tipizzato (int, double, double).
   2. Performance: Dato che lavori a 200 Hz, un'uscita di 20 minuti genera 240.000 righe. È fondamentale che il parsing del CSV sia efficiente. Ti consiglio di usare il pacchetto csv con l'opzione converter.
6. Grafico Tempo-Posizione
   Ho bisogno di una funzione Dart per il down-sampling dei dati di telemetria (200 Hz) per plottare un grafico LineChart (Time vs Position) usando fl_chart.
   Algoritmo: Non usare un semplice campionamento ogni N punti (che perderebbe i picchi di fondo corsa). Usa una logica di 'Largest Triangle Three Buckets' (LTTB).
   9/3/26 alogritmo LTTB con ampiezza lttbThreshold = 2000 (da impostare in app_config.dart
   Output: Una lista ridotta di oggetti FlSpot pronti per essere passati al widget LineChart.
   Ottimizzazione: La funzione deve essere asincrona per non bloccare il thread principale (UI).