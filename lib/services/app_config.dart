/*
  * SCOPO: Gestione centralizzata delle configurazioni e preferenze dell'applicazione.
  * COSA FA: Carica e salva le impostazioni utente e i parametri tecnici tramite SharedPreferences.
  *         Definisce costanti globali per l'analisi telemetrica, soglie per le regole e parametri UI.
  * COLLEGATO A: Utilizzato da quasi tutti i servizi di analisi (ShockAnalyzer, RuleEngine) e dalle schermate di impostazione.
  */

import 'package:shared_preferences/shared_preferences.dart';

/// Servizio centralizzato per la gestione delle impostazioni dell'applicazione.
/// Utilizza il pattern Singleton per garantire un'unica istanza a livello globale.
class AppConfig {
  // --- SINGLETON PATTERN ---
  static final AppConfig instance = AppConfig._internal();

  AppConfig._internal();

  late SharedPreferences _prefs;

  // --- VALORI DI DEFAULT ---
  
  // Escursione massima della forcella in mm.
  static const double _defaultMaxForkTravel = 170.0;
  
  // Escursione massima dell'ammortizzatore (corsa dello stelo) in mm.
  static const double _defaultMaxShockTravel = 65.0;
  
  // Soglia percentuale oltre la quale un evento è considerato "Bottom Out" (fondocorsa).
  static const double _defaultBottomOutThreshold = 95.0;
  
  // Tempo minimo (ms) tra due fondocorsa per non contarli come un unico evento duplicato.
  static const int _defaultBottomOutMinGapMs = 80;
  
  // Soglia percentuale per considerare un ciclo di lavoro valido (rispetto alla corsa nominale).
  static const double _defaultCycleLengthThresholdPct = 3.0;
  
  // Durata minima (ms) di un movimento per essere analizzato.
  static const double _defaultTimeThresholdMs = 30.0;
  
  // Valori minimi assoluti di Amin (mm).
  static const double _defaultAMinForkMm = 0.20;
  static const double _defaultAMinShockMm = 0.05;

  // Velocità (mm/s) che separa le basse velocità (LSC/LSR) dalle alte (HSC/HSR).
  static const double _defaultSpeedThreshold = 200.0;
  
  // Se mostrare o meno la griglia di sfondo nei grafici.
  static const bool _defaultShowChartGrid = true;
  
  // Indirizzo IP del modulo Wi-Fi dell'ESP32.
  static const String _defaultDeviceIp = "192.168.4.1";
  
  // Numero massimo di punti da disegnare nel grafico (riduce il carico sulla CPU).
  static const int _defaultMaxChartPoints = 3000;
  
  // Zoom orizzontale: quanti pixel occupa 1 secondo di dati.
  static const double _defaultPixelsPerSecond = 10.0;
  
  // Dimensione dei quadrati nella griglia statistica per l'analisi della velocità.
  static const double _defaultGridSize = 20.0; 
  
  // Precisione del grafico Damping (Velocità vs Posizione).
  static const double _defaultDampingGridSizeMm = 2.0;
  static const double _defaultDampingGridSizeV = 50.0;
  static const bool _defaultDampingShowEnvelope = true;
  static const bool _defaultDampingUseMm = false;
  
  // Parametri Dynamic Balance
  static const double _defaultBalanceTimeTolerancePct = 20.0;
  
  // Parametri Speed Balance (Vcomp vs Vreb)
  static const double _defaultSpeedBalanceTargetRatio = 1.0;
  static const double _defaultSpeedBalanceScoreDMax = 0.5;
  static const double _defaultSpeedBalanceBandPct = 10.0;
  static const int _defaultMinCyclesForBalance = 30;
  static const double _defaultSpeedZoneDeltaM = 0.10;
  
  // Percentile per il calcolo dell'asse Speed Balance (95%).
  static const double _defaultSpeedAxisPercentile = 0.95;
  
  // Soglie per la classificazione del Bias
  static const List<double> _defaultSpeedBiasLevelsPct = [10.0, 25.0, 40.0];

  // Numero di bucket per la media mobile del picco di distribuzione.
  static const int _defaultTravelSmoothingBuckets = 1;

  // --- PARAMETRI METRICHE EXTRA ---

  // Costanti per calcoli interni (centralizzate in AppConfig)
  static const double harshnessMaxAmplitudePct = 20.0;
  static const int harshnessMinEvents = 100;
  static const double packDownRefTolerancePct = 2.0;
  static const double activityThresholdMmS = 10.0;

  // Tempo massimo (ms) tra due urti per analizzare il recupero (Pack-down).
  static const int _defaultPackDownMaxGapMs = 800;
  
  // Percentuale minima di ritorno attesa tra due urti ravvicinati.
  static const double _defaultPackDownRecoveryThreshold = 0.80;

  // Ampiezza minima (%) rispetto al travel per considerare una compressione per il pack-down.
  static const double _defaultPackDownMinAmplitudePct = 10.0;

  // Ampiezza massima (%) rispetto al travel per chiudere una sequenza di pack-down.
  static const double _defaultPackDownMaxAmplitudePct = 25.0;
  
  // Numero di ripetizioni critiche necessarie per identificare una sequenza di Pack-down.
  static const int _defaultPackDownMinSequencePairs = 2;

  // Numero totale di eventi necessari per rendere disponibile la metrica Pack-down.
  static const int _defaultPackDownMinEvents = 20;

  // --- PARAMETRI PAUSA ---
  static const double _defaultPauseMinSeconds = 5.0;
  static const bool _defaultExcludePausesFromMetrics = true;
  // Quota di tempo in pausa oltre la quale l'avviso "calcoli poco accurati" scatta.
  static const double _defaultPauseTotalWarnPct = 30.0;
  // Pausa più lunga, in % della durata totale, oltre la quale scatta l'avviso.
  static const double _defaultPauseLongestWarnPct = 15.0;
  // Numero di pause oltre il quale scatta l'avviso.
  static const int _defaultPauseCountWarn = 6;
  // Durata minima della finestra attiva per mostrare balance e regole (secondi).
  static const double _defaultMinActiveSeconds = 20.0;

  // --- PARAMETRI FILTRO CICLI ---
  
  // Numero di campioni necessari per confermare un cambio di direzione (comp/ext).
  static const int _defaultCycleMinSamples = 2;

  // Risoluzione bucket istogrammi corsa (%)
  static const double _defaultTravelBucketPct = 2.5;

  // Modalità di visualizzazione dell'app (BASIC vs ADVANCED)
  static const bool _defaultIsAdvancedMode = false;

  static const double bottomOutThresholdMinPct = 80.0;
  static const double bottomOutThresholdMaxPct = 97.0;

  // --- PARAMETRI FONDOCORSA ---
  static const double fullBottomOutEntryRatio = 0.99;
  static const double fullBottomOutExitRatio = 0.985;
  static const double bottomOutHysteresisRatio = 0.02;

  // --- PARAMETRI DYNAMIC BALANCE (CSR / RSR) ---
  static const double balanceWeakR2Ratio = 0.3;
  static const double balanceMinExpectedPctPerS = 10.0;
  
  /// Soglia superiore per il bilanciamento compressione (CSR > 1.15 -> Rear Fast).
  static const double balanceCsrHigh = 1.15;
  /// Soglia inferiore per il bilanciamento compressione (CSR < 0.85 -> Front Fast).
  static const double balanceCsrLow = 0.85;
  /// Soglia superiore per il bilanciamento ritorno (RSR > 1.15 -> Rear Fast).
  static const double balanceRsrHigh = 1.15;
  /// Soglia inferiore per il bilanciamento ritorno (RSR < 0.85 -> Front Fast).
  static const double balanceRsrLow = 0.85;

  // --- DISTRIBUZIONE E REGOLE ---
  // Percentuale minima di escursione per forcella (avviso travel scarso).
  static const double maxTravelLowPctFork = 75.0;
  // Percentuale minima di escursione per ammortizzatore (avviso travel scarso).
  static const double maxTravelLowPctShock = 80.0;
  // Soglia per travel elevato (vicino al fondocorsa).
  static const double maxTravelHighPct = 90.0;
  // Tempo massimo ammesso nel deep travel (zona p95) in percentuale (R14).
  static const double r14DeepTimeMaxPct = 1.0;
  /// Percentuale minima di tempo in zona profonda per segnalare un setup troppo morbido.
  static const double minDeepTimePct = 5.0;
  // Esposizione al fondocorsa oltre la quale mostrare un avviso (percentuale).
  static const double bottomOutExposureWarnPct = 1.0;
  // Sag massimo consigliato per la forcella.
  static const double sagHighPctFork = 30.0;
  // Sag minimo consigliato per la forcella.
  static const double sagLowPctFork = 15.0;
  // Sag massimo consigliato per l'ammortizzatore.
  static const double sagHighPctShock = 35.0;
  // Sag minimo consigliato per l'ammortizzatore.
  static const double sagLowPctShock = 20.0;
  // Gap mediano ammesso nella distribuzione travel.
  static const double medianGapPct = 5.0;
  // R5 (picchi; da validare)
  static const double peakGapPct = 5.0;
  // Soglia minima per il picco della distribuzione travel.
  static const double peakLowPct = 20.0;
  // Soglia massima per il picco della distribuzione travel.
  static const double peakHighPct = 50.0;
  // Percentuale minima di tempo attivo nel sag per la nota F1.
  static const double f1SagActiveMinPct = 80.0;
  // Skewness ammessa nella zona profonda.
  static const double skewDeepPct = 5.0;
  // Skewness ammessa nella zona superficiale.
  static const double skewShallowPct = 5.0;
  // Larghezza minima della distribuzione travel.
  static const double widthLowPct = 20.0;
  // Larghezza massima della distribuzione travel.
  static const double widthHighPct = 45.0;
  // Rapporto per forma della distribuzione attiva (graduale).
  static const double activeShapeGradualRatio = 0.35;
  // Rapporto per forma della distribuzione attiva (appuntita).
  static const double activeShapeSharpRatio = 0.20;
  // Inizio finestra spalla distribuzione (rispetto al picco).
  static const double shoulderFromPct = 35.0;
  // Fine finestra spalla distribuzione (rispetto al picco).
  static const double shoulderToPct = 40.0;
  // Lunghezza minima della coda della distribuzione.
  static const double tailMinLenPct = 15.0;
  // Rapporto minimo del secondo picco rispetto al principale.
  static const double secondPeakMinRatio = 0.5;
  // Rapporto della valle tra due picchi rispetto al secondario.
  static const double secondPeakValleyRatio = 0.7;
  // Differenza massima ammessa nel p95 dell'escursione.
  static const double travelDeltaP95Pct = 10.0;
  // Differenza massima ammessa nell'escursione attiva.
  static const double travelDeltaActivePct = 10.0;
  // Rapporto minimo mediana ritorno.
  static const double crossRebMedianRatioMin = 0.80;
  // Percentuale di travel considerata "profonda" per analisi lunghezze urti.
  static const double lengthDeepPct = 80.0;
  // Percentuale di urti profondi oltre la quale avvisare.
  static const double lengthDeepWarnPct = 5.0;
  // Rapporto simmetria lunghezze (comp/est) minimo.
  static const double lengthSymmetryLow = 0.7;
  // Percentuale travel considerata "piccola" per analisi urti.
  static const double lengthSmallPct = 10.0;
  // Quota di urti piccoli oltre la quale avvisare.
  static const double lengthSmallShareWarnPct = 75.0;
  // Inizio finestra spalla per urti piccoli.
  static const double lengthSmallShoulderFromPct = 10.0;
  // Fine finestra spalla per urti piccoli.
  static const double lengthSmallShoulderToPct = 15.0;
  // Rapporto massimo spalla per urti piccoli.
  static const double lengthSmallShoulderRatioMax = 0.35;
  // Sovrapposizione minima per analisi L2.
  static const double lengthOverlapMin = 0.7;
  // Tolleranza pendenza regressioni velocità.
  static const double slopeTolPct = 0.25;
  // Tolleranza fuori diagonale per bilanciamento velocità.
  static const double speedOffDiagTol = 0.25;
  // Quota velocità alte (HS) oltre la quale avvisare.
  static const double speedHsShareWarnPct = 75.0;
  // Differenza massima ammessa tra rapporti LSC/HSC.
  static const double crLsHsDiffWarn = 0.35;
  // Cicli minimi per banda di velocità per validità statistica.
  static const int minCyclesPerSpeedBand = 5;
  // Velocità di riferimento p95 per ritorno (mm/s).
  static const double rebP95RefMmS = 1000.0;
  // Velocità di riferimento p95 per compressione (mm/s).
  static const double compP95RefMmS = 2000.0;
  // Percentuale avviso pack-down.
  static const double packDownWarnPct = 40.0;
  // Pendenza massima ammessa per regola R11.
  static const double r11SlopeMax = 0.75;
  // Punteggio minimo di bilanciamento per evitare avvisi.
  static const double balanceScoreWarn = 60.0;
  // Velocità p95 compressione per terreno facile (mm/s/100%).
  static const double terrainEasyP95CompPctPerS = 500.0;
  // Tempo attivo minimo per analisi forma distribuzione (secondi).
  static const double shapeMinActiveSeconds = 120.0;
  // Mezza ampiezza zona sag per analisi damping.
  static const double dampingZoneSagHalfWidthPct = 10.0;
  // Percentuale minima per zona damping dominante.
  static const double dampingDominantMinPct = 40.0;
  // Inizio zona intermedia travel (damping).
  static const double dampingZoneMidFromPct = 40.0;
  // Fine zona intermedia travel (damping).
  static const double dampingZoneMidToPct = 60.0;
  // Inizio zona profonda travel (damping).
  static const double dampingZoneDeepFromPct = 70.0;
  // Fine zona profonda travel (damping).
  static const double dampingZoneDeepToPct = 100.0;
  // Massimo numero di azioni/consigli per regola.
  static const int ruleMaxActions = 4;
  // Se true, RuleEngine limita le azioni a ruleMaxActions e converte le altre in note. Per ora disattivato: si mostrano tutte le regole.
  static const bool ruleLimitActions = false;

  // --- PARAMETRI DYNAMIC SAG E QUALITÀ ---
  double pauseMinSeconds = _defaultPauseMinSeconds;
  bool excludePausesFromMetrics = _defaultExcludePausesFromMetrics;
  double pauseTotalWarnPct = _defaultPauseTotalWarnPct;
  double pauseLongestWarnPct = _defaultPauseLongestWarnPct;
  int pauseCountWarn = _defaultPauseCountWarn;
  double minActiveSeconds = _defaultMinActiveSeconds;

  // --- PARAMETRI TRAVEL/SPEED CLOUD ---
  static const double _defaultDeadBandOnForkMmS = 12.0;
  static const double _defaultDeadBandOnShockMmS = 4.0;
  static const double _defaultDeadBandOffFactor = 0.5;
  static const int _defaultCloudMaxPoints = 5000;

  // --- TITOLI DEI GRAFICI (UI) ---
  static const String _titleTimeChart = "TRAVEL AND VELOCITY OVER TIME";
  static const String _titleTravelDist = "TRAVEL DISTRIBUTION";
  static const String _titleStrokeLength = "STROKE LENGTH DISTRIBUTION";
  static const String _titleSpeedDist = "SPEED DISTRIBUTION";
  static const String _titleDampingBalance = "SPEED BALANCE";
  static const String _titleDampingChart = "DAMPING: VELOCITY VS POSITION";

  double deadBandOnForkMmS = _defaultDeadBandOnForkMmS;
  double deadBandOnShockMmS = _defaultDeadBandOnShockMmS;
  double deadBandOffFactor = _defaultDeadBandOffFactor;
  int cloudMaxPoints = _defaultCloudMaxPoints;

  // --- RISOLUZIONE ISTOGRAMMI ---
  double travelBucketPct = _defaultTravelBucketPct;

  // --- MODALITÀ UI ---
  bool isAdvancedMode = _defaultIsAdvancedMode;

  // --- VARIABILI IN MEMORIA ---
  double maxForkTravel = _defaultMaxForkTravel;
  double maxShockTravel = _defaultMaxShockTravel;
  double bottomOutThreshold = _defaultBottomOutThreshold;
  int bottomOutMinGapMs = _defaultBottomOutMinGapMs;
  double cycleLengthThresholdPct = _defaultCycleLengthThresholdPct;
  double timeThresholdMs = _defaultTimeThresholdMs;
  double aMinForkMm = _defaultAMinForkMm;
  double aMinShockMm = _defaultAMinShockMm;
  int nConfirm = _defaultCycleMinSamples;

  double speedThreshold = _defaultSpeedThreshold;
  bool showChartGrid = _defaultShowChartGrid;
  String deviceIp = _defaultDeviceIp;
  int maxChartPoints = _defaultMaxChartPoints;
  double pixelsPerSecond = _defaultPixelsPerSecond;
  double gridSize = _defaultGridSize;
  double dampingGridSizeMm = _defaultDampingGridSizeMm;
  double dampingGridSizeV = _defaultDampingGridSizeV;
  bool dampingShowEnvelope = _defaultDampingShowEnvelope;
  bool dampingUseMm = _defaultDampingUseMm;
  String dampingChartTitle = _titleDampingChart;
  
  // Balance
  double balanceTimeTolerancePct = _defaultBalanceTimeTolerancePct;
  
  // Speed Balance
  double speedBalanceTargetRatio = _defaultSpeedBalanceTargetRatio;
  double speedBalanceScoreDMax = _defaultSpeedBalanceScoreDMax;
  double speedBalanceBandPct = _defaultSpeedBalanceBandPct;
  int minCyclesForBalance = _defaultMinCyclesForBalance;
  double speedZoneDeltaM = _defaultSpeedZoneDeltaM;
  double speedAxisPercentile = _defaultSpeedAxisPercentile;
  List<double> speedBiasLevelsPct = _defaultSpeedBiasLevelsPct;

  int travelSmoothingBuckets = _defaultTravelSmoothingBuckets;

  // Pack-down
  int packDownMaxGapMs = _defaultPackDownMaxGapMs;
  double packDownRecoveryThreshold = _defaultPackDownRecoveryThreshold;
  double packDownMinAmplitudePct = _defaultPackDownMinAmplitudePct;
  double packDownMaxAmplitudePct = _defaultPackDownMaxAmplitudePct;
  int packDownMinSequencePairs = _defaultPackDownMinSequencePairs;
  int packDownMinEvents = _defaultPackDownMinEvents;

  // Getter pubblici per i titoli dei grafici
  String get titleTimeChart => _titleTimeChart;
  String get titleTravelDist => _titleTravelDist;
  String get titleStrokeLength => _titleStrokeLength;
  String get titleSpeedDist => _titleSpeedDist;
  String get titleDampingBalance => _titleDampingBalance;
  String get titleDampingChart => dampingChartTitle;

  double get maxTravel => maxForkTravel;

  /// Inizializza il servizio caricando i dati salvati nelle SharedPreferences.
  Future init() async {
    _prefs = await SharedPreferences.getInstance();

    double readDouble(String key, double defaultValue) {
      final raw = _prefs.get(key);
      if (raw is double) return raw;
      if (raw is int) return raw.toDouble();
      if (raw is String) return double.tryParse(raw) ?? defaultValue;
      return defaultValue;
    }

    deadBandOnForkMmS = readDouble('deadBandOnForkMmS', _defaultDeadBandOnForkMmS);
    deadBandOnShockMmS = readDouble('deadBandOnShockMmS', _defaultDeadBandOnShockMmS);
    deadBandOffFactor = readDouble('deadBandOffFactor', _defaultDeadBandOffFactor);
    cloudMaxPoints = _prefs.getInt('cloudMaxPoints') ?? _defaultCloudMaxPoints;

    maxForkTravel = readDouble(
      'maxForkTravel',
      readDouble('maxTravel', _defaultMaxForkTravel),
    );

    maxShockTravel = readDouble('maxShockTravel', _defaultMaxShockTravel);
    bottomOutThreshold = readDouble('bottomOutThreshold', _defaultBottomOutThreshold);
    bottomOutMinGapMs = _prefs.getInt('bottomOutMinGapMs') ?? _defaultBottomOutMinGapMs;
    cycleLengthThresholdPct = readDouble('cycleLengthThresholdPct', _defaultCycleLengthThresholdPct);
    timeThresholdMs = readDouble('timeThresholdMs', _defaultTimeThresholdMs);
    
    aMinForkMm = readDouble('aMinForkMm', readDouble('cycleMinAmplitudeFork', _defaultAMinForkMm));
    aMinShockMm = readDouble('aMinShockMm', readDouble('aMinMonoMm', readDouble('cycleMinAmplitudeMono', _defaultAMinShockMm)));
    nConfirm = _prefs.getInt('nConfirm') ?? _prefs.getInt('cycleMinSamples') ?? _defaultCycleMinSamples;

    speedThreshold = readDouble('speedThreshold', _defaultSpeedThreshold);
    showChartGrid = _prefs.getBool('showChartGrid') ?? _defaultShowChartGrid;
    deviceIp = _prefs.getString('deviceIp') ?? _defaultDeviceIp;
    maxChartPoints = _prefs.getInt('maxChartPoints') ?? _defaultMaxChartPoints;
    pixelsPerSecond = readDouble('pixelsPerSecond', _defaultPixelsPerSecond);
    gridSize = readDouble('gridSize', _defaultGridSize);
    dampingGridSizeMm = readDouble('dampingGridSizeMm', _defaultDampingGridSizeMm);
    dampingGridSizeV = readDouble('dampingGridSizeV', _defaultDampingGridSizeV);
    dampingShowEnvelope = _prefs.getBool('dampingShowEnvelope') ?? _defaultDampingShowEnvelope;
    dampingUseMm = _prefs.getBool('dampingUseMm') ?? _defaultDampingUseMm;
    dampingChartTitle = _prefs.getString('dampingChartTitle') ?? _titleDampingChart;
    
    balanceTimeTolerancePct = readDouble('balanceTimeTolerancePct', _defaultBalanceTimeTolerancePct);
    
    speedBalanceTargetRatio = readDouble('speedBalanceTargetRatio', _defaultSpeedBalanceTargetRatio);
    speedBalanceScoreDMax = readDouble('speedBalanceScoreDMax', _defaultSpeedBalanceScoreDMax);
    speedBalanceBandPct = readDouble('speedBalanceBandPct', _defaultSpeedBalanceBandPct);
    minCyclesForBalance = _prefs.getInt('minCyclesForBalance') ?? _defaultMinCyclesForBalance;
    speedZoneDeltaM = readDouble('speedZoneDeltaM', _defaultSpeedZoneDeltaM);
    speedAxisPercentile = readDouble('speedAxisPercentile', _defaultSpeedAxisPercentile);
    travelSmoothingBuckets = _prefs.getInt('travelSmoothingBuckets') ?? _defaultTravelSmoothingBuckets;

    pauseMinSeconds = readDouble('pauseMinSeconds', _defaultPauseMinSeconds).clamp(1.0, 60.0);
    excludePausesFromMetrics = _prefs.getBool('excludePausesFromMetrics') ?? _defaultExcludePausesFromMetrics;
    pauseTotalWarnPct = readDouble('pauseTotalWarnPct', _defaultPauseTotalWarnPct);
    pauseLongestWarnPct = readDouble('pauseLongestWarnPct', _defaultPauseLongestWarnPct);
    pauseCountWarn = _prefs.getInt('pauseCountWarn') ?? _defaultPauseCountWarn;
    minActiveSeconds = readDouble('minActiveSeconds', _defaultMinActiveSeconds);

    packDownMaxGapMs = _prefs.getInt('packDownMaxGapMs') ?? _defaultPackDownMaxGapMs;
    packDownRecoveryThreshold = readDouble('packDownRecoveryThreshold', _defaultPackDownRecoveryThreshold);
    packDownMinAmplitudePct = readDouble('packDownMinAmplitudePct', _defaultPackDownMinAmplitudePct);
    packDownMaxAmplitudePct = readDouble('packDownMaxAmplitudePct', _defaultPackDownMaxAmplitudePct);
    packDownMinSequencePairs = (_prefs.getInt('packDownMinSequencePairs') ?? _defaultPackDownMinSequencePairs).clamp(1, 10);
    packDownMinEvents = _prefs.getInt('packDownMinEvents') ?? _defaultPackDownMinEvents;
    
    travelBucketPct = readDouble('travelBucketPct', _defaultTravelBucketPct);

    isAdvancedMode = _prefs.getBool('isAdvancedMode') ?? _defaultIsAdvancedMode;
  }

  // --- METODI DI AGGIORNAMENTO (SETTERS) ---

  Future updateMaxForkTravel(double v) async {
    maxForkTravel = v;
    await _prefs.setDouble('maxForkTravel', v);
    await _prefs.setDouble('maxTravel', v);
  }

  Future updateMaxShockTravel(double v) async {
    maxShockTravel = v;
    await _prefs.setDouble('maxShockTravel', v);
  }

  Future updateBottomOutThreshold(double v) async {
    bottomOutThreshold = v.clamp(bottomOutThresholdMinPct, bottomOutThresholdMaxPct);
    await _prefs.setDouble('bottomOutThreshold', bottomOutThreshold);
  }

  Future updateBottomOutMinGapMs(int v) async {
    bottomOutMinGapMs = v;
    await _prefs.setInt('bottomOutMinGapMs', v);
  }

  Future updateCycleLengthThresholdPct(double v) async {
    cycleLengthThresholdPct = v;
    await _prefs.setDouble('cycleLengthThresholdPct', v);
  }

  Future updateTimeThresholdMs(double v) async {
    timeThresholdMs = v;
    await _prefs.setDouble('timeThresholdMs', v);
  }

  Future updateSpeedThreshold(double v) async {
    speedThreshold = v;
    await _prefs.setDouble('speedThreshold', v);
  }

  Future updateMinCyclesForBalance(int v) async {
    minCyclesForBalance = v;
    await _prefs.setInt('minCyclesForBalance', v);
  }

  Future updateSpeedZoneDeltaM(double v) async {
    speedZoneDeltaM = v;
    await _prefs.setDouble('speedZoneDeltaM', v);
  }

  Future updateTravelSmoothingBuckets(int v) async {
    travelSmoothingBuckets = v.clamp(1, 10);
    await _prefs.setInt('travelSmoothingBuckets', travelSmoothingBuckets);
  }

  Future updateBalanceTimeTolerancePct(double v) async {
    balanceTimeTolerancePct = v.clamp(5.0, 50.0);
    await _prefs.setDouble('balanceTimeTolerancePct', balanceTimeTolerancePct);
  }

  Future updatePixelsPerSecond(double v) async {
    pixelsPerSecond = v;
    await _prefs.setDouble('pixelsPerSecond', v);
  }

  Future updateGridSize(double v) async {
    gridSize = v;
    await _prefs.setDouble('gridSize', v);
  }

  Future updateAMinForkMm(double v) async {
    aMinForkMm = v;
    await _prefs.setDouble('aMinForkMm', v);
  }

  Future updateAMinShockMm(double v) async {
    aMinShockMm = v;
    await _prefs.setDouble('aMinShockMm', v);
  }

  Future updateNConfirm(int v) async {
    nConfirm = v.clamp(1, 10);
    await _prefs.setInt('nConfirm', nConfirm);
  }

  Future updatePauseMinSeconds(double v) async {
    pauseMinSeconds = v.clamp(1.0, 60.0);
    await _prefs.setDouble('pauseMinSeconds', pauseMinSeconds);
  }

  Future updateExcludePausesFromMetrics(bool v) async {
    excludePausesFromMetrics = v;
    await _prefs.setBool('excludePausesFromMetrics', v);
  }

  Future updatePauseTotalWarnPct(double v) async {
    pauseTotalWarnPct = v;
    await _prefs.setDouble('pauseTotalWarnPct', v);
  }

  Future updatePauseLongestWarnPct(double v) async {
    pauseLongestWarnPct = v;
    await _prefs.setDouble('pauseLongestWarnPct', v);
  }

  Future updatePauseCountWarn(int v) async {
    pauseCountWarn = v;
    await _prefs.setInt('pauseCountWarn', v);
  }

  Future updateMinActiveSeconds(double v) async {
    minActiveSeconds = v;
    await _prefs.setDouble('minActiveSeconds', v);
  }

  Future updatePackDownMaxGapMs(int v) async {
    packDownMaxGapMs = v;
    await _prefs.setInt('packDownMaxGapMs', v);
  }

  Future updatePackDownRecoveryThreshold(double v) async {
    packDownRecoveryThreshold = v.clamp(0.0, 1.0);
    await _prefs.setDouble('packDownRecoveryThreshold', v);
  }

  Future updatePackDownMinAmplitudePct(double v) async {
    packDownMinAmplitudePct = v;
    await _prefs.setDouble('packDownMinAmplitudePct', v);
  }

  Future updatePackDownMaxAmplitudePct(double v) async {
    packDownMaxAmplitudePct = v;
    await _prefs.setDouble('packDownMaxAmplitudePct', v);
  }

  Future updatePackDownMinSequencePairs(int v) async {
    packDownMinSequencePairs = v.clamp(1, 10);
    await _prefs.setInt('packDownMinSequencePairs', v);
  }

  Future updateDampingGridSizeMm(double v) async {
    dampingGridSizeMm = v;
    await _prefs.setDouble('dampingGridSizeMm', v);
  }

  Future updateDampingGridSizeV(double v) async {
    dampingGridSizeV = v;
    await _prefs.setDouble('dampingGridSizeV', v);
  }

  Future updateDampingShowEnvelope(bool v) async {
    dampingShowEnvelope = v;
    await _prefs.setBool('dampingShowEnvelope', v);
  }

  Future updateDampingUseMm(bool v) async {
    dampingUseMm = v;
    await _prefs.setBool('dampingUseMm', v);
  }

  Future updateTravelBucketPct(double v) async {
    travelBucketPct = v.clamp(0.1, 10.0);
    await _prefs.setDouble('travelBucketPct', travelBucketPct);
  }

  Future updateIsAdvancedMode(bool v) async {
    isAdvancedMode = v;
    await _prefs.setBool('isAdvancedMode', v);
  }
}
