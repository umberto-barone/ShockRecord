/// SCOPO: Analizzare i dati di telemetria per estrarre metriche prestazionali delle sospensioni.
/// COSA FA: Calcola sag dinamico, velocità, bilanciamento, fine corsa (bottom-out), ruvidità (harshness) e pack-down. Segmenta i dati in cicli di compressione ed estensione.
/// COLLEGATO A: TelemetryRecord, AnalysisResult, AppConfig, RearWheelCalculator, StatsUtils.
import 'dart:math';
import 'dart:math' as math;
import '../models/telemetry_record.dart';
import '../models/analysis_result.dart';
import '../services/app_config.dart';
import 'rear_wheel_calculator.dart';
import 'stats_utils.dart';

class _RawDataResult {
  final List<TelemetryRecord> records;
  final int discardedRows;
  _RawDataResult(this.records, this.discardedRows);
}

class _CloudResult {
  final CloudMetrics metrics;
  final List<int> forkStates;
  final List<int> rearStates;
  _CloudResult(this.metrics, this.forkStates, this.rearStates);
}

class _EnvelopesResult {
  final List<Point<double>> p95;
  final List<Point<double>> median;
  _EnvelopesResult(this.p95, this.median);
}

class _PauseResult {
  final List<PauseInterval> pauses;
  final List<bool> isPaused;
  final double totalPauseSec;
  final double activeDurationSec;
  final int dropoutCount;
  _PauseResult({
    required this.pauses,
    required this.isPaused,
    required this.totalPauseSec,
    required this.activeDurationSec,
    this.dropoutCount = 0,
  });
}

class ShockAnalyzer {
  final double gridSize;
  final double bottomOutPercentage;
  final double cycleLengthThresholdPct;
  final double timeThresholdMs;
  final int bottomOutMinGapMs;
  
  final double aMinForkMm;
  final double aMinShockMm;
  final int nConfirm;

  final int packDownMaxGapMs;
  final double packDownRecoveryThreshold;
  final double packDownMinAmplitudePct;
  final double packDownMaxAmplitudePct;
  final int packDownMinSequencePairs;
  final int packDownMinEvents;
  final double speedBalanceTargetSlope;
  final double speedBalanceScoreDMax;
  final double balanceWeakR2Ratio;
  final int minCyclesForBalance;
  final double deadBandOnForkMmS;
  final double deadBandOnShockMmS;
  final double deadBandOffFactor;
  final double dampingGridSizeMm;
  final double dampingGridSizeV;
  final double balanceCycleThreshold;
  final double pauseMinSeconds;
  final bool excludePausesFromMetrics;

  final BikeSetupAnalysisContext? setup;

  ShockAnalyzer({
    this.gridSize = 20.0,
    this.bottomOutPercentage = 0.95,
    this.cycleLengthThresholdPct = 3.0,
    this.timeThresholdMs = 30.0,
    this.bottomOutMinGapMs = 80,
    this.aMinForkMm = 0.20,
    this.aMinShockMm = 0.05,
    this.nConfirm = 2,
    this.packDownMaxGapMs = 800,
    this.packDownRecoveryThreshold = 0.8,
    this.packDownMinAmplitudePct = 10.0,
    this.packDownMaxAmplitudePct = 25.0,
    this.packDownMinSequencePairs = 2,
    this.packDownMinEvents = 20,
    this.speedBalanceTargetSlope = 1.0,
    this.speedBalanceScoreDMax = 0.5,
    this.balanceWeakR2Ratio = 0.3,
    this.minCyclesForBalance = 30,
    this.deadBandOnForkMmS = 12.0,
    this.deadBandOnShockMmS = 4.0,
    this.deadBandOffFactor = 0.5,
    this.dampingGridSizeMm = 2.0,
    this.dampingGridSizeV = 50.0,
    this.balanceCycleThreshold = 0.20,
    this.pauseMinSeconds = 5.0,
    this.excludePausesFromMetrics = true,
    this.setup,
  });

  Map<TelemetryChannel, AnalysisResult> analyzeAll(
      String csvData,
      BikeSetupAnalysisContext setupContext
      ) {
    final rawData = _buildRawRecords(csvData);
    final List<TelemetryRecord> rawRecords = rawData.records;
    if (rawRecords.isEmpty) throw Exception("No valid data found.");

    final rwResult = RearWheelCalculator.process(rawRecords, setupContext);
    final finalRecords = _calculatePhysicalVelocities(rwResult.records, rwResult.velocityUndefined);

    final double lrAvg = setupContext.lrAvg;
    final double forkMax = setupContext.maxForkTravel;
    final double wheelMax = setupContext.wheelTravel;

    // 1. Rileviamo le pause. Usiamo velocityUndefined per gestire i campioni "neutri".
    final pauseResult = _detectPauses(finalRecords, rwResult.velocityUndefined, rwResult.isIntervalGap);

    // 2. Definiamo la maschera per le metriche temporali (Dynamic Sag, Travel Stats, Cloud, Balance Time, End Stroke)
    // Include le pause (se richiesto) e i campioni dove la velocità non è definita (vicino ai gap).
    final temporalMask = List.generate(finalRecords.length, (i) => 
      (excludePausesFromMetrics && pauseResult.isPaused[i]) || rwResult.velocityUndefined[i]
    );

    final sessionWarnings = <String>[];
    final balanceWarnings = <String>[];
    if (rwResult.travelMismatchWarning != null) {
      sessionWarnings.add(rwResult.travelMismatchWarning!);
    }
    
    if (pauseResult.pauses.isNotEmpty) {
      final int n = pauseResult.pauses.length;
      final double total = pauseResult.totalPauseSec;
      
      String msg = "Recording contains $n pause(s) totalling ${total.toStringAsFixed(1)} s. ";
      if (excludePausesFromMetrics) {
        msg += "Time-based metrics are computed on the active part only. Consider trimming the session.";
      } else {
        msg += "Time-based metrics include the paused time. Consider trimming the session.";
      }
      sessionWarnings.add(msg);
    }
    
    // Segmentazione
    final forkCycles = _segmentTelemetry(
      records: finalRecords,
      channel: TelemetryChannel.fork,
      maxTravel: forkMax,
      maxShockTravel: setupContext.maxShockTravel,
      aMin: aMinForkMm,
      isIntervalGap: rwResult.isIntervalGap,
      isPaused: pauseResult.isPaused,
    );
    final shockCycles = _segmentTelemetry(
      records: finalRecords,
      channel: TelemetryChannel.shock,
      maxTravel: wheelMax,
      maxShockTravel: setupContext.maxShockTravel,
      aMin: aMinShockMm * lrAvg,
      isIntervalGap: rwResult.isIntervalGap,
      isPaused: pauseResult.isPaused,
    );

    // Global Metrics
    final balanceMetrics = _calculateBalanceMetrics(
      forkCycles, 
      shockCycles, 
      forkMax, 
      wheelMax, 
      setupContext.maxShockTravel,
    );

    if (balanceMetrics.isCompressionAvailable && 
        (balanceMetrics.forkCompR2 < balanceWeakR2Ratio || balanceMetrics.rearCompR2 < balanceWeakR2Ratio)) {
      balanceWarnings.add("Compression Balance accuracy might be low due to high data variance (Low R2).");
    }
    if (balanceMetrics.isReboundAvailable && 
        (balanceMetrics.forkRebR2 < balanceWeakR2Ratio || balanceMetrics.rearRebR2 < balanceWeakR2Ratio)) {
      balanceWarnings.add("Rebound Balance accuracy might be low due to high data variance (Low R2).");
    }
    final balanceTime = calculateBalanceTimeMetrics(
      records: finalRecords, 
      forkMax: forkMax, 
      wheelMax: wheelMax, 
      threshold: balanceCycleThreshold, 
      setup: setupContext,
      mask: temporalMask,
    );
    final bbi = calculateBikeBalanceIndex(
      records: finalRecords, 
      forkMax: forkMax, 
      wheelMax: wheelMax, 
      setup: setupContext,
      mask: temporalMask,
      isIntervalGap: rwResult.isIntervalGap,
    );
    final cloud = _calculateCloudMetrics(
      records: finalRecords, 
      forkOn: deadBandOnForkMmS, 
      shockOn: deadBandOnShockMmS, 
      offFactor: deadBandOffFactor,
      mask: temporalMask,
    );

    // Costruzione Risultati
    final forkResult = _buildSingleResult(
      channel: TelemetryChannel.fork,
      fullRecords: finalRecords,
      statsRecords: finalRecords,
      cycles: forkCycles,
      forkCycles: forkCycles,
      shockCycles: shockCycles,
      channelMax: forkMax,
      forkMax: forkMax,
      wheelMax: wheelMax,
      velocityMask: rwResult.velocityUndefined,
      isIntervalGap: rwResult.isIntervalGap,
      travelMismatchWarning: rwResult.travelMismatchWarning,
      gapCount: rwResult.gapCount,
      dropoutCount: pauseResult.dropoutCount,
      maxGapMs: rwResult.maxGapMs,
      discardedRows: rawData.discardedRows,
      warnings: [], // Reset individual channel warnings if needed, or keep for specific issues
      sessionWarnings: sessionWarnings,
      balanceMetrics: balanceMetrics,
      balanceTime: balanceTime,
      bbi: bbi,
      cloud: cloud,
      pauseResult: pauseResult,
      temporalMask: temporalMask,
      maxShockTravel: setupContext.maxShockTravel,
    );

    final shockResult = _buildSingleResult(
      channel: TelemetryChannel.shock,
      fullRecords: finalRecords,
      statsRecords: finalRecords,
      cycles: shockCycles,
      forkCycles: forkCycles,
      shockCycles: shockCycles,
      channelMax: wheelMax,
      forkMax: forkMax,
      wheelMax: wheelMax,
      velocityMask: rwResult.velocityUndefined,
      isIntervalGap: rwResult.isIntervalGap,
      travelMismatchWarning: rwResult.travelMismatchWarning,
      gapCount: rwResult.gapCount,
      dropoutCount: pauseResult.dropoutCount,
      maxGapMs: rwResult.maxGapMs,
      discardedRows: rawData.discardedRows,
      warnings: [], // Reset individual channel warnings if needed, or keep for specific issues
      sessionWarnings: sessionWarnings,
      balanceMetrics: balanceMetrics,
      balanceTime: balanceTime,
      bbi: bbi,
      cloud: cloud,
      pauseResult: pauseResult,
      temporalMask: temporalMask,
      maxShockTravel: setupContext.maxShockTravel,
    );

    final combinedResult = _buildCombinedResult(
      fullRecords: finalRecords,
      statsRecords: finalRecords,
      forkCycles: forkCycles,
      shockCycles: shockCycles,
      forkMax: forkMax,
      wheelMax: wheelMax,
      velocityMask: rwResult.velocityUndefined,
      warnings: balanceWarnings,
      sessionWarnings: sessionWarnings,
      discardedRows: rawData.discardedRows,
      gapCount: rwResult.gapCount,
      dropoutCount: pauseResult.dropoutCount,
      maxGapMs: rwResult.maxGapMs,
      travelMismatchWarning: rwResult.travelMismatchWarning,
      balanceMetrics: balanceMetrics,
      balanceTime: balanceTime,
      bbi: bbi,
      cloud: cloud,
      pauseResult: pauseResult,
      temporalMask: temporalMask,
      maxShockTravel: setupContext.maxShockTravel,
    );


    return {
      TelemetryChannel.fork: forkResult,
      TelemetryChannel.shock: shockResult,
      TelemetryChannel.combined: combinedResult,
    };
  }

  AnalysisResult _buildSingleResult({
    required TelemetryChannel channel,
    required List<TelemetryRecord> fullRecords,
    required List<TelemetryRecord> statsRecords,
    required List<AnalyzedCycle> cycles,
    required List<AnalyzedCycle> forkCycles,
    required List<AnalyzedCycle> shockCycles,
    required double channelMax,
    required double forkMax,
    required double wheelMax,
    required List<bool> velocityMask,
    required List<bool> isIntervalGap,
    String? travelMismatchWarning,
    int gapCount = 0,
    int dropoutCount = 0,
    double maxGapMs = 0,
    int discardedRows = 0,
    required DynamicBalanceMetrics balanceMetrics,
    required BalanceTimeMetrics balanceTime,
    required BbiMetrics bbi,
    required _CloudResult cloud,
    required _PauseResult pauseResult,
    required List<bool> temporalMask,
    double? maxShockTravel,
    required List<String> warnings,
    required List<String> sessionWarnings,
  }) {
    final channelWarnings = List<String>.from(warnings);
    final int nStats = statsRecords.length;

    final double bOutEntryRatio = bottomOutPercentage.clamp(0.80, 0.97);
    final double bOutExitRatio = bOutEntryRatio - 0.02;

    final bOutEvents = _detectThresholdEvents(
      records: fullRecords,
      channel: channel,
      maxTravel: channelMax,
      entryRatio: bOutEntryRatio,
      exitRatio: bOutExitRatio,
      minGapMs: bottomOutMinGapMs,
    );

    final bOutCount = bOutEvents.length;
    final fullBOutCount = bOutEvents.where((e) => e.isFull).length;

    List<double> travelPositions;
    double channelLimit;
    if (channel == TelemetryChannel.shock && setup != null && setup!.maxShockTravel > 0) {
      travelPositions = statsRecords.map((r) => r.shockMm).toList();
      channelLimit = setup!.maxShockTravel;
    } else {
      travelPositions = statsRecords.map((r) => _pos(r, channel)).toList();
      channelLimit = channelMax;
    }

    final List<double> durations = [];
    for (int i = 0; i < statsRecords.length; i++) {
      if (i < statsRecords.length - 1) {
        durations.add((statsRecords[i + 1].timestampUs - statsRecords[i].timestampUs).toDouble());
      } else if (statsRecords.length > 1) {
        durations.add((statsRecords[i].timestampUs - statsRecords[i - 1].timestampUs).toDouble());
      } else {
        durations.add(0.0);
      }
    }

    final travelStats = computeTravelStats(
      travelPositions, 
      channelLimit, 
      bucketSize: AppConfig.instance.travelBucketPct,
      exclude: temporalMask,
      durations: durations,
    );
    final validCycles = cycles.where((c) => c.isValid).toList();
    
    // Filtriamo i cicli che appartengono a intervalli di pausa se excludePausesFromMetrics è attivo
    List<AnalyzedCycle> effectiveCycles = validCycles;
    if (excludePausesFromMetrics && pauseResult.pauses.isNotEmpty) {
      effectiveCycles = validCycles.where((c) {
        return !pauseResult.pauses.any((p) => c.startTimeUs >= p.startTimeUs && c.endTimeUs <= p.endTimeUs);
      }).toList();
    }

    final compCycles = effectiveCycles.where((c) => c.isCompression).toList();
    final extCycles = effectiveCycles.where((c) => !c.isCompression).toList();

    // Re-build speed balance points: solo Comp -> Ext consecutivi
    final List<SpeedBalancePoint> speedBalancePointsRaw = [];
    for (int i = 0; i < effectiveCycles.length - 1; i++) {
      final c1 = effectiveCycles[i];
      final c2 = effectiveCycles[i + 1];
      if (c1.endTimeUs == c2.startTimeUs && c1.isCompression && !c2.isCompression) {
        speedBalancePointsRaw.add(SpeedBalancePoint(vComp: c1.maxV, vReb: c2.maxV));
      }
    }

    double realMaxDisp = 0;
    for (final r in fullRecords) {
      final p = _pos(r, channel);
      if (p > realMaxDisp) realMaxDisp = p;
    }

    final harshness = _calculateHarshnessMetrics(
      cycles: effectiveCycles,
      maxTravel: channelMax,
    );

    final forkCompValid = forkCycles.where((c) => c.isValid && c.isCompression).toList();
    final forkExtValid = forkCycles.where((c) => c.isValid && !c.isCompression).toList();
    final shockCompValid = shockCycles.where((c) => c.isValid && c.isCompression).toList();
    final shockExtValid = shockCycles.where((c) => c.isValid && !c.isCompression).toList();

    final endStroke = _calculateEndStrokeMetricsFromEvents(
      events: bOutEvents,
      records: fullRecords,
      mask: temporalMask,
      isIntervalGap: isIntervalGap,
    );

    final packDown = _calculatePackDownMetrics(
      allCycles: effectiveCycles,
      maxTravel: channelMax,
    );

    final double speedThreshold = AppConfig.instance.speedThreshold;
    final int minCyclesBand = AppConfig.minCyclesPerSpeedBand; // Accesso statico corretto
    final double targetSlope = speedBalanceTargetSlope;
    final double deltaM = AppConfig.instance.speedZoneDeltaM;

    // Split points into LS and HS
    final lsPts = speedBalancePointsRaw.where((p) => p.vComp <= speedThreshold).toList();
    final hsPts = speedBalancePointsRaw.where((p) => p.vComp > speedThreshold).toList();

    double mLS = 0, mHS = 0;
    if (lsPts.isNotEmpty) {
      final medianVComp = median(lsPts.map((p) => p.vComp).toList());
      final medianVReb = median(lsPts.map((p) => p.vReb).toList());
      mLS = medianVComp > 0 ? medianVReb / medianVComp : 0;
    }
    if (hsPts.isNotEmpty) {
      final medianVComp = median(hsPts.map((p) => p.vComp).toList());
      final medianVReb = median(hsPts.map((p) => p.vReb).toList());
      mHS = medianVComp > 0 ? medianVReb / medianVComp : 0;
    }

    double balanceRatio = 0, balanceScore = 0, speedBias = 0, balanceIntercept = 0, balanceR2 = 0;
    bool balanceAvailable = false;

    if (speedBalancePointsRaw.length >= minCyclesForBalance) {
      final pts = speedBalancePointsRaw.map((p) => Point(p.vComp, p.vReb)).toList();
      final reg = theilSen(pts, throughOrigin: true);
      
      if (reg != null && reg.slope > 0) {
        balanceRatio = reg.slope;
        balanceIntercept = 0.0;
        balanceR2 = reg.r2;
        balanceAvailable = true;
        
        final d = (log(balanceRatio / targetSlope)).abs();
        balanceScore = 100 * (1.0 - (d / speedBalanceScoreDMax).clamp(0.0, 1.0));
        speedBias = (balanceRatio / targetSlope - 1.0) * 100.0;

        if (reg.r2 < balanceWeakR2Ratio) {
          channelWarnings.add("Speed balance: low accuracy, weak relationship");
        }
      }
    }

    final dampingPointsRaw = <DampingPoint>[];
    for (final cycle in effectiveCycles) {
      // Per entrambi i tipi di ciclo usiamo la posizione al picco di velocità (maxVPos)
      if (cycle.isCompression) {
        dampingPointsRaw.add(DampingPoint(position: cycle.maxVPos, velocity: cycle.maxV));
      } else {
        dampingPointsRaw.add(DampingPoint(position: cycle.maxVPos, velocity: -cycle.maxV));
      }
    }

    final dynamicSag = calculateDynamicSag(statsRecords, channel, mask: temporalMask, isIntervalGap: isIntervalGap);

    // final compDampingPts = dampingPointsRaw
    //     .where((p) => p.velocity > 0 && p.position >= dynamicSag)
    //     .map((p) => math.Point(p.position, p.velocity))
    //     .toList();

    // Calcoliamo la regressione y = mx + b solo per la compressione.
    // SZ3: Consideriamo solo i punti dove Posizione >= Dynamic Sag e intercetta libera.
    final compDampingPts = dampingPointsRaw
        .where((p) => p.velocity > 0 && p.position >= dynamicSag)
        .map((p) => Point(p.position, p.velocity))
        .toList();

    TheilSenResult compReg;
    if (compDampingPts.length >= minCyclesForBalance) {
      compReg = theilSen(compDampingPts, throughOrigin: false) ?? TheilSenResult(slope: 0, intercept: 0, r2: 0);
    } else {
      compReg = TheilSenResult(slope: 0, intercept: 0, r2: 0);
    }
    
    final compEnvelopes = _calculateStatisticalEnvelopes(dampingPointsRaw.where((p) => p.velocity > 0).toList());
    final extEnvelopes = _calculateStatisticalEnvelopes(dampingPointsRaw.where((p) => p.velocity < 0).toList());

    // Calcoliamo la media semplice escludendo le pause per il confronto col sag dinamico
    double plainSum = 0;
    int plainCount = 0;
    for (int i = 0; i < nStats; i++) {
      if (i < temporalMask.length && !temporalMask[i]) {
        plainSum += _pos(statsRecords[i], channel);
        plainCount++;
      }
    }
    final double plainMean = plainCount > 0 ? plainSum / plainCount : 0;
    if ((dynamicSag - plainMean).abs() > channelMax * 0.03) {
      channelWarnings.add("Dynamic sag differs from the plain position mean: check for pauses or dropouts.");
    }
    
    // Check calibration
    int outOfBoundsFork = 0;
    int outOfBoundsShock = 0;
    for (final r in fullRecords) {
      if (r.forkMm < -1.0 || r.forkMm > forkMax + 1.0) outOfBoundsFork++;
      if (r.shockMm < -1.0 || (setup != null && r.shockMm > setup!.maxShockTravel + 1.0)) outOfBoundsShock++;
    }

    // Verifica la calibrazione: se oltre l'1% dei campioni è fuori scala (mm < -1 o > max),
    // aggiungiamo un avviso dettagliato con la procedura di controllo corretta.
    if (channel == TelemetryChannel.fork && outOfBoundsFork > fullRecords.length * 0.01) {
      channelWarnings.add("Check calibration (fork): zero calibration, battery charged, two-point calibration");
    }
    if (channel == TelemetryChannel.shock && outOfBoundsShock > fullRecords.length * 0.01) {
      channelWarnings.add("Check calibration (shock): zero calibration, battery charged, two-point calibration");
    }

    double shockSagDiag = 0;
    if (channel == TelemetryChannel.shock && setup != null && setup!.maxShockTravel > 0) {
       // s/S * 100 media pesata
       double weightedSumPct = 0;
       double totalTime = 0;
       for (int i = 0; i < statsRecords.length - 1; i++) {
          final dt = (statsRecords[i + 1].timestampUs - statsRecords[i].timestampUs).toDouble();
          
          if (dt <= 0) continue;
          
          bool excluded = false;
          if (i < temporalMask.length && (temporalMask[i] || temporalMask[i+1])) excluded = true;
          if (i < isIntervalGap.length && isIntervalGap[i]) excluded = true;

          if (excluded) continue;

          double shockMm = statsRecords[i].shockMm;
          weightedSumPct += (shockMm / setup!.maxShockTravel * 100.0) * dt;
          totalTime += dt;
       }
       shockSagDiag = totalTime > 0 ? weightedSumPct / totalTime : 0;
    }

    return AnalysisResult(
      analyzedChannel: channel,
      channelMaxTravel: channelMax,
      forkMaxTravel: forkMax,
      wheelMaxTravel: wheelMax,
      bottomOutCount: bOutCount,
      fullBottomOutCount: fullBOutCount,
      dynamicSag: dynamicSag,
      maxDisplacement: realMaxDisp,
      travelHistogram: travelStats.histogram,
      travelExtPct: travelStats.extPct,
      travelSagPct: travelStats.sagPct,
      travelActivePct: travelStats.activePct,
      travelDeepPct: travelStats.deepPct,
      travelMedianPct: travelStats.medianPct,
      travelPeakPct: travelStats.peakPct,
      travelP95Pct: travelStats.p95Pct,
      shockSagDiagnosticPct: shockSagDiag,
      allRecords: fullRecords,
      compressionCycleLengths: compCycles.map((c) => c.length).toList(),
      extensionCycleLengths: extCycles.map((c) => c.length).toList(),
      compressionCyclePct: compCycles.map((c) => c.lengthPct).toList(),
      extensionCyclePct: extCycles.map((c) => c.lengthPct).toList(),
      compressionPeakSpeeds: compCycles.map((c) => c.maxV).toList(),
      extensionPeakSpeeds: extCycles.map((c) => c.maxV).toList(),
      compressionSpeeds: compCycles.expand((c) => c.speeds).toList(),
      extensionSpeeds: extCycles.expand((c) => c.speeds).toList(),

      forkCompCount: forkCycles.where((c) => c.isValid && c.isCompression).length,
      forkExtCount: forkCycles.where((c) => c.isValid && !c.isCompression).length,
      shockCompCount: shockCycles.where((c) => c.isValid && c.isCompression).length,
      shockExtCount: shockCycles.where((c) => c.isValid && !c.isCompression).length,
      travelMismatchWarning: travelMismatchWarning,
      gapCount: gapCount,
      dropoutCount: dropoutCount,
      maxGapMs: maxGapMs,
      discardedRows: discardedRows,
      speedBalancePoints: speedBalancePointsRaw,
      speedBalancePlotPoints: _filterSpeedBalancePoints(speedBalancePointsRaw, gridSize),
      speedBalanceScore: balanceScore,
      balanceSpeedRatio: balanceRatio,
      speedBalanceIntercept: balanceIntercept,
      speedBiasPct: speedBias,
      speedBalanceAvailable: balanceAvailable,
      speedMLS: mLS,
      speedMHS: mHS,
      dampingPoints: dampingPointsRaw,
      dampingPlotPoints: _filterDampingPoints(dampingPointsRaw, dampingGridSizeMm, dampingGridSizeV),
      dampingCompEnvelopeP95: compEnvelopes.p95.map((p) => DampingPoint(position: p.x, velocity: p.y)).toList(),
      dampingCompEnvelopeMedian: compEnvelopes.median.map((p) => DampingPoint(position: p.x, velocity: p.y)).toList(),
      dampingExtEnvelopeP95: extEnvelopes.p95.map((p) => DampingPoint(position: p.x, velocity: -p.y)).toList(),
      dampingExtEnvelopeMedian: extEnvelopes.median.map((p) => DampingPoint(position: p.x, velocity: -p.y)).toList(),
      dampingCompSlope: compReg.slope,
      dampingCompIntercept: compReg.intercept,
      dampingCompR2: compReg.r2,
      dampingExtSlope: 0.0,
      dampingExtIntercept: 0.0,
      dampingExtR2: 0.0,
      dynamicBalance: balanceMetrics,
      balanceTime: balanceTime,
      bbi: bbi,
      
      forkCompCycles: _toDynamicPoints(forkCompValid, forkMax),
      rearCompCycles: _toDynamicPoints(shockCompValid, wheelMax, maxShockTravel: maxShockTravel),
      forkRebCycles: _toDynamicPoints(forkExtValid, forkMax),
      rearRebCycles: _toDynamicPoints(shockExtValid, wheelMax, maxShockTravel: maxShockTravel),

      endStroke: endStroke,
      harshness: harshness,
      packDown: packDown,
      cloudMetrics: cloud.metrics,
      cloudForkState: cloud.forkStates,
      cloudRearState: cloud.rearStates,
      pauses: pauseResult.pauses,
      totalPauseSec: pauseResult.totalPauseSec,
      activeDurationSec: pauseResult.activeDurationSec,
      isPaused: pauseResult.isPaused,
      warnings: channelWarnings,
      sessionWarnings: sessionWarnings,
      setupContext: setup,
    );
  }

  AnalysisResult _buildCombinedResult({
    required List<TelemetryRecord> fullRecords,
    required List<TelemetryRecord> statsRecords,
    required List<AnalyzedCycle> forkCycles,
    required List<AnalyzedCycle> shockCycles,
    required double forkMax,
    required double wheelMax,
    required List<bool> velocityMask,
    required List<String> warnings,
    required List<String> sessionWarnings,
    required int discardedRows,
    required int gapCount,
    required int dropoutCount,
    required double maxGapMs,
    String? travelMismatchWarning,
    required DynamicBalanceMetrics balanceMetrics,
    required BalanceTimeMetrics balanceTime,
    required BbiMetrics bbi,
    required _CloudResult cloud,
    required _PauseResult pauseResult,
    required List<bool> temporalMask,
    double? maxShockTravel,
  }) {
    // Il Sag dinamico per il canale combinato non è una metrica valida.
    // Usiamo 0 come segnaposto dato che il campo è richiesto in AnalysisResult.
    const double dynSag = 0;
    
    // Creiamo una copia locale dei warning generali per poterne aggiungere di nuovi
    final combinedWarnings = List<String>.from(warnings);
    
    final forkCompValid = forkCycles.where((c) => c.isValid && c.isCompression).toList();
    final forkExtValid = forkCycles.where((c) => c.isValid && !c.isCompression).toList();
    final shockCompValid = shockCycles.where((c) => c.isValid && c.isCompression).toList();
    final shockExtValid = shockCycles.where((c) => c.isValid && !c.isCompression).toList();

    final List<double> fDurations = [];
    for (int i = 0; i < statsRecords.length; i++) {
      if (i < statsRecords.length - 1) {
        fDurations.add((statsRecords[i + 1].timestampUs - statsRecords[i].timestampUs).toDouble());
      } else if (statsRecords.length > 1) {
        fDurations.add((statsRecords[i].timestampUs - statsRecords[i - 1].timestampUs).toDouble());
      } else {
        fDurations.add(0.0);
      }
    }

    final forkTravelPositions = statsRecords.map((r) => r.forkMm).toList();
    final forkTravelStats = computeTravelStats(
      forkTravelPositions,
      forkMax,
      bucketSize: AppConfig.instance.travelBucketPct,
      exclude: temporalMask,
      durations: fDurations,
    );

    final double shockMax = maxShockTravel ?? 0;
    final shockTravelPositions = statsRecords.map((r) => r.shockMm).toList();
    final shockTravelStats = computeTravelStats(
      shockTravelPositions,
      shockMax,
      bucketSize: AppConfig.instance.travelBucketPct,
      exclude: temporalMask,
      durations: fDurations, // Same time steps
    );

    // Cicli per il grafico Dynamic Balance in vista combinata
    final forkCompPoints = _toDynamicPoints(forkCompValid, forkMax);
    final rearCompPoints = _toDynamicPoints(shockCompValid, wheelMax, maxShockTravel: maxShockTravel);
    final forkRebPoints = _toDynamicPoints(forkExtValid, forkMax);
    final rearRebPoints = _toDynamicPoints(shockExtValid, wheelMax, maxShockTravel: maxShockTravel);

    return AnalysisResult(
      analyzedChannel: TelemetryChannel.combined,
      channelMaxTravel: 0,
      forkMaxTravel: forkMax,
      wheelMaxTravel: wheelMax,
      bottomOutCount: 0,
      dynamicSag: dynSag,
      maxDisplacement: 0,
      travelHistogram: {},
      forkTravelHistogram: forkTravelStats.histogram,
      shockTravelHistogram: shockTravelStats.histogram,
      speedBalancePoints: [],
      speedBalancePlotPoints: [],
      speedBalanceScore: 0,
      balanceSpeedRatio: 0,
      speedBiasPct: 0,
      dampingPoints: [],
      dampingPlotPoints: [],
      dampingCompEnvelopeP95: [],
      dampingCompEnvelopeMedian: [],
      dampingExtEnvelopeP95: [],
      dampingExtEnvelopeMedian: [],
      dampingCompSlope: 0,
      dampingCompR2: 0,
      dampingExtSlope: 0,
      dampingExtR2: 0,
      dynamicBalance: balanceMetrics,
      balanceTime: balanceTime,
      bbi: bbi,
      
      // Cicli per il grafico Dynamic Balance in vista combinata
      forkCompCycles: forkCompPoints,
      rearCompCycles: rearCompPoints,
      forkRebCycles: forkRebPoints,
      rearRebCycles: rearRebPoints,

      forkCompCount: forkCompValid.length,
      forkExtCount: forkExtValid.length,
      shockCompCount: shockCompValid.length,
      shockExtCount: shockExtValid.length,

      travelMedianPct: forkTravelStats.medianPct,
      travelPeakPct: forkTravelStats.peakPct,
      travelP95Pct: forkTravelStats.p95Pct,
      shockTravelMedianPct: shockTravelStats.medianPct,
      shockTravelPeakPct: shockTravelStats.peakPct,
      shockTravelP95Pct: shockTravelStats.p95Pct,
      travelMismatchWarning: travelMismatchWarning,
      discardedRows: discardedRows,
      gapCount: gapCount,
      dropoutCount: dropoutCount,
      maxGapMs: maxGapMs,

      endStroke: EndStrokeMetrics(eventCount: 0, exposurePercent: 0, avgDurationMs: 0, minDurationMs: 0, maxDurationMs: 0, totalDurationMs: 0),
      harshness: HarshnessMetrics(index: 0, p95: 0, p99: 0, eventCount: 0, isAvailable: false),
      packDown: PackDownMetrics(
        packDownPct: 0,
        consideredCount: 0,
        lowRecoveryCount: 0,
        avgRecovery: 0,
        isAvailable: false,
      ),
      cloudMetrics: cloud.metrics,
      cloudForkState: cloud.forkStates,
      cloudRearState: cloud.rearStates,
      pauses: pauseResult.pauses,
      totalPauseSec: pauseResult.totalPauseSec,
      activeDurationSec: pauseResult.activeDurationSec,
      isPaused: pauseResult.isPaused,
      warnings: combinedWarnings,
      sessionWarnings: sessionWarnings,
      allRecords: fullRecords,
      setupContext: setup,
    );
  }

  DynamicBalanceMetrics _calculateBalanceMetrics(
    List<AnalyzedCycle> forkCycles, 
    List<AnalyzedCycle> rearCycles, 
    double forkMax, 
    double wheelMax, 
    double? maxShockTravel,
  ) {
    final forkCompPoints = _toDynamicPoints(forkCycles.where((c) => c.isValid && c.isCompression).toList(), forkMax);
    final shockCompPoints = _toDynamicPoints(rearCycles.where((c) => c.isValid && c.isCompression).toList(), wheelMax, maxShockTravel: maxShockTravel);
    final forkRebPoints = _toDynamicPoints(forkCycles.where((c) => c.isValid && !c.isCompression).toList(), forkMax);
    final shockRebPoints = _toDynamicPoints(rearCycles.where((c) => c.isValid && !c.isCompression).toList(), wheelMax, maxShockTravel: maxShockTravel);

    final fCompReg = theilSen(forkCompPoints.map((p) => Point(p.amplitudePct, p.velocityPctS)).toList(), throughOrigin: true) ?? TheilSenResult(slope: 0, intercept: 0, r2: 0);
    final rCompReg = theilSen(shockCompPoints.map((p) => Point(p.amplitudePct, p.velocityPctS)).toList(), throughOrigin: true) ?? TheilSenResult(slope: 0, intercept: 0, r2: 0);
    final fRebReg = theilSen(forkRebPoints.map((p) => Point(p.amplitudePct, p.velocityPctS)).toList(), throughOrigin: true) ?? TheilSenResult(slope: 0, intercept: 0, r2: 0);
    final rRebReg = theilSen(shockRebPoints.map((p) => Point(p.amplitudePct, p.velocityPctS)).toList(), throughOrigin: true) ?? TheilSenResult(slope: 0, intercept: 0, r2: 0);

    final bool isCompAvail = forkCompPoints.length >= minCyclesForBalance &&
        shockCompPoints.length >= minCyclesForBalance &&
        fCompReg.slope > 0 &&
        rCompReg.slope > 0;

    final bool isRebAvail = forkRebPoints.length >= minCyclesForBalance &&
        shockRebPoints.length >= minCyclesForBalance &&
        fRebReg.slope > 0 &&
        rRebReg.slope > 0;

    // Calcoliamo CSR e RSR usando le pendenze normalizzate.
    // La specifica (§5.2) richiede che CSR = (slope_fork_pct) / (slope_shock_pct).
    // fCompReg.slope è già in %stelo/s per %stelo.
    // rCompReg.slope è già in %shock/s per %shock (grazie all'uso di lengthPct in _toDynamicPoints).
    final double csr = isCompAvail ? (fCompReg.slope / rCompReg.slope) : 1.0;
    final double rsr = isRebAvail ? (fRebReg.slope / rRebReg.slope) : 1.0;

    final double compD = isCompAvail ? log(csr).abs() : 0.0;
    final double rebD = isRebAvail ? log(rsr).abs() : 0.0;


    if (fCompReg.r2 < balanceWeakR2Ratio || rCompReg.r2 < balanceWeakR2Ratio) {
      // Potresti aggiungere un log o un warning qui se avessi accesso alla lista warnings
    }

    double compScore = isCompAvail ? (100 * (1.0 - (compD / speedBalanceScoreDMax).clamp(0.0, 1.0))) : 0.0;
    double rebScore = isRebAvail ? (100 * (1.0 - (rebD / speedBalanceScoreDMax).clamp(0.0, 1.0))) : 0.0;

    double compBalancedTime = 0, compUnbalancedTime = 0;
    final double lnThreshold = log(1.0 + balanceCycleThreshold);
    if (isCompAvail) {
      for (var p in forkCompPoints) {
        // vAtt è la velocità "attesa" sullo shock data l'ampiezza e la pendenza della regressione
        double vAtt = rCompReg.slope * p.amplitudePct;
        if (vAtt > 0 && p.velocityPctS > 0) {
          final double ratio = p.velocityPctS / vAtt;
          // Criterio simmetrico logaritmico
          if (log(ratio).abs() <= lnThreshold) {
            compBalancedTime += p.durationUs / 1000000.0;
          } else {
            compUnbalancedTime += p.durationUs / 1000000.0;
          }
        }
      }
    }

    double rebBalancedTime = 0, rebUnbalancedTime = 0;
    if (isRebAvail) {
      for (var p in forkRebPoints) {
        double vAtt = rRebReg.slope * p.amplitudePct;
        if (vAtt > 0 && p.velocityPctS > 0) {
          final double ratio = p.velocityPctS / vAtt;
          if (log(ratio).abs() <= lnThreshold) {
            rebBalancedTime += p.durationUs / 1000000.0;
          } else {
            rebUnbalancedTime += p.durationUs / 1000000.0;
          }
        }
      }
    }

    return DynamicBalanceMetrics(
      compressionScore: compScore,
      reboundScore: rebScore,
      compressionRatio: csr,
      reboundRatio: rsr,
      compLogDiff: compD,
      rebLogDiff: rebD,
      compBalancedTime: compBalancedTime,
      compUnbalancedTime: compUnbalancedTime,
      rebBalancedTime: rebBalancedTime,
      rebUnbalancedTime: rebUnbalancedTime,
      isCompressionAvailable: isCompAvail,
      isReboundAvailable: isRebAvail,
      forkCompSlope: fCompReg.slope,
      rearCompSlope: rCompReg.slope,
      forkRebSlope: fRebReg.slope,
      rearRebSlope: rRebReg.slope,
      forkCompIntercept: fCompReg.intercept,
      rearCompIntercept: rCompReg.intercept,
      forkRebIntercept: fRebReg.intercept,
      rearRebIntercept: rRebReg.intercept,
      forkCompR2: fCompReg.r2,
      rearCompR2: rCompReg.r2,
      forkRebR2: fRebReg.r2,
      rearRebR2: rRebReg.r2,
    );
  }

  _CloudResult _calculateCloudMetrics({
    required List<TelemetryRecord> records,
    required double forkOn,
    required double shockOn,
    required double offFactor,
    List<bool>? mask,
  }) {
    int bothOn = 0, forkOnly = 0, shockOnly = 0, bothOff = 0;
    final List<int> forkStates = [];
    final List<int> rearStates = [];
    final double forkOff = forkOn * offFactor;
    final double shockOff = shockOn * offFactor;
    bool lastForkOn = false, lastShockOn = false;

    for (int i = 0; i < records.length; i++) {
      final r = records[i];
      final bool excluded = mask != null && i < mask.length && mask[i];

      final double fv = r.forkMmS.abs();
      final double sv = r.shockMmS.abs();
      bool currentForkOn = lastForkOn ? (fv > forkOff) : (fv > forkOn);
      bool currentShockOn = lastShockOn ? (sv > shockOff) : (sv > shockOn);
      
      // State: 1 = Comp, -1 = Reb, 0 = Deadband
      int fState = 0;
      if (currentForkOn) fState = r.forkMmS > 0 ? 1 : -1;
      int rState = 0;
      if (currentShockOn) rState = r.shockMmS > 0 ? 1 : -1;
      
      forkStates.add(fState);
      rearStates.add(rState);

      if (excluded) continue;

      if (currentForkOn && currentShockOn) {
        bothOn++;
      } else if (currentForkOn) {
        forkOnly++;
      } else if (currentShockOn) {
        shockOnly++;
      } else {
        bothOff++;
      }
      lastForkOn = currentForkOn;
      lastShockOn = currentShockOn;
    }

    final int totalCount = records.length;
    if (totalCount == 0) return _CloudResult(CloudMetrics(0, 0, 0, 0), [], []);
    
    final double activeTotal = (bothOn + forkOnly + shockOnly + bothOff).toDouble();
    final metrics = activeTotal == 0 
        ? CloudMetrics(0, 0, 0, 0)
        : CloudMetrics(bothOn / activeTotal, forkOnly / activeTotal, shockOnly / activeTotal, bothOff / activeTotal);

    return _CloudResult(metrics, forkStates, rearStates);
  }

  _RawDataResult _buildRawRecords(String csvData) {
    final List<TelemetryRecord> records = [];
    final List<String> lines = csvData.split('\n');
    int discarded = 0;
    int startIdx = 0;

    bool foundMetadata = false;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].trim() == "ENDMETADATA") {
        // Inizia dopo ENDMETADATA e salta l'intestazione colonne
        startIdx = i + 2;
        foundMetadata = true;
        break;
      }
    }

    if (!foundMetadata) {
      // Se non c'è ENDMETADATA, assumiamo che la prima riga sia l'header
      startIdx = 1;
    }

    for (int i = startIdx; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      
      // Salta header
      if (line.toLowerCase().contains("us") || 
          line.toLowerCase().contains("fork") || 
          line.toLowerCase().contains("shock")) {
        continue;
      }

      final parts = line.split(',');
      if (parts.length < 3) {
        discarded++;
        continue;
      }
      
      final ts = int.tryParse(parts[0]);
      final f = double.tryParse(parts[1]);
      final m = double.tryParse(parts[2]);
      
      if (ts != null && f != null && m != null) {
        records.add(TelemetryRecord(
          timestampUs: ts, 
          forkMm: f, 
          shockMm: m, 
          rearWheelMm: 0.0,
        ));
      } else {
        discarded++;
      }
    }
    return _RawDataResult(records, discarded);
  }

  List<TelemetryRecord> _calculatePhysicalVelocities(List<TelemetryRecord> records, List<bool> velocityMask) {
    if (records.length < 5) return records;
    final int n = records.length;
    for (int i = 0; i < n; i++) {
      // Impostiamo a 0 se mascherato o vicino ai bordi del file
      if (velocityMask[i] || i < 2 || i >= n - 2) {
        records[i] = records[i].copyWith(forkMmS: 0, shockMmS: 0, rearWheelMmS: 0);
        continue;
      }
      // Differenza centrale su 5 campioni: (x[i+2] - x[i-2]) / (t[i+2] - t[i-2])
      final double dt = (records[i + 2].timestampUs - records[i - 2].timestampUs) / 1000000.0;
      if (dt <= 0) {
        records[i] = records[i].copyWith(forkMmS: 0, shockMmS: 0, rearWheelMmS: 0);
        continue;
      }
      
      // Calcolo velocità fisiche (sensori e ruota calcolata)
      // Usiamo una normalizzazione per riportare la velocità della ruota nel dominio dello shock
      // solo se necessario per il confronto diretto CSR/RSR se implementato così nel DynamicBalance.
      // Ma la specifica dice: slope = velocità (%corsa/s) per % di ampiezza.
      // Se usiamo ampiezza ruota e velocità ruota, la slope è coerente nel dominio ruota.
        records[i] = records[i].copyWith(
          forkMmS: (records[i + 2].forkMm - records[i - 2].forkMm) / dt,
          shockMmS: (records[i + 2].shockMm - records[i - 2].shockMm) / dt,
          rearWheelMmS: (records[i + 2].rearWheelMm - records[i - 2].rearWheelMm) / dt,
        );
    }
    return records;
  }

  static double _pos(TelemetryRecord r, TelemetryChannel ch) {
    if (ch == TelemetryChannel.fork) return r.forkMm;
    if (ch == TelemetryChannel.shock) return r.rearWheelMm;
    throw ArgumentError("Combined channel has no physical displacement");
  }

  static double _vel(TelemetryRecord r, TelemetryChannel ch) {
    if (ch == TelemetryChannel.fork) return r.forkMmS;
    if (ch == TelemetryChannel.shock) return r.rearWheelMmS;
    throw ArgumentError("Combined channel has no physical velocity");
  }

  List<AnalyzedCycle> _segmentTelemetry({
    required List<TelemetryRecord> records,
    required TelemetryChannel channel,
    required double maxTravel,
    required double maxShockTravel,
    required double aMin,
    List<bool> isIntervalGap = const [],
    List<bool> isPaused = const [],
  }) {
    if (records.isEmpty) return [];
    final List<AnalyzedCycle> allCycles = [];
    bool compressing = true;
    int startIdx = 0;
    int currentExtremumIdx = 0;
    int nConfirmCounter = 0;
    double currentExtremumVal = _pos(records[0], channel);
    bool hasFirstExtremum = true;

    for (int i = 1; i < records.length; i++) {
      final double val = _pos(records[i], channel);

      // Gestione GAP e PAUSA: se l'intervallo i-1 -> i è un gap o pausa, resettiamo tutto
      bool gap = isIntervalGap.isNotEmpty && i > 0 && i - 1 < isIntervalGap.length && isIntervalGap[i - 1];
      bool pause = isPaused.isNotEmpty && (isPaused[i] || isPaused[i - 1]);
      
      if (gap || pause) {
        startIdx = i;
        currentExtremumIdx = i;
        currentExtremumVal = val;
        nConfirmCounter = 0;
        hasFirstExtremum = false;
        continue;
      }

      if (compressing) {
        if (val > currentExtremumVal) {
          currentExtremumVal = val;
          currentExtremumIdx = i;
          nConfirmCounter = 0;
        } else if (val <= currentExtremumVal - aMin) {
          nConfirmCounter++;
          if (nConfirmCounter >= nConfirm) {
            // Trovato picco di compressione (massima escursione)
            if (hasFirstExtremum) {
              _addCycle(allCycles, records, startIdx, currentExtremumIdx, true, maxTravel, maxShockTravel, isIntervalGap, channel);
            }
            hasFirstExtremum = true;
            startIdx = currentExtremumIdx;
            compressing = false;
            currentExtremumVal = val;
            currentExtremumIdx = i;
            nConfirmCounter = 0;
          }
        } else {
          nConfirmCounter = 0;
        }
      } else {
        // Estensione
        if (val < currentExtremumVal) {
          currentExtremumVal = val;
          currentExtremumIdx = i;
          nConfirmCounter = 0;
        } else if (val >= currentExtremumVal + aMin) {
          nConfirmCounter++;
          if (nConfirmCounter >= nConfirm) {
            // Trovato picco di estensione (minima escursione)
            if (hasFirstExtremum) {
              _addCycle(allCycles, records, startIdx, currentExtremumIdx, false, maxTravel, maxShockTravel, isIntervalGap, channel);
            }
            hasFirstExtremum = true;
            startIdx = currentExtremumIdx;
            compressing = true;
            currentExtremumVal = val;
            currentExtremumIdx = i;
            nConfirmCounter = 0;
          }
        } else {
          nConfirmCounter = 0;
        }
      }
    }
    return allCycles;
  }

  void _addCycle(
    List<AnalyzedCycle> allCycles,
    List<TelemetryRecord> records,
    int start,
    int end,
    bool comp,
    double maxTravel,
    double maxShockTravel,
    List<bool> isIntervalGap,
    TelemetryChannel ch,
  ) {
    if (start >= end) return;

    // Controllo GAP nel mezzo del ciclo
    if (isIntervalGap.isNotEmpty) {
      for (int k = start; k < end; k++) {
        if (k < isIntervalGap.length && isIntervalGap[k]) return;
      }
    }

    final double sVal = _pos(records[start], ch);
    final double eVal = _pos(records[end], ch);
    final double amp = (eVal - sVal).abs();
    final int durUs = records[end].timestampUs - records[start].timestampUs;
    final double ampPct = (maxTravel > 0) ? (amp / maxTravel * 100.0) : 0.0;

    double lengthPct = 0;
    if (ch == TelemetryChannel.fork) {
      lengthPct = ampPct;
    } else if (ch == TelemetryChannel.shock) {
      if (maxShockTravel > 0) {
        lengthPct = (records[end].shockMm - records[start].shockMm).abs() / maxShockTravel * 100.0;
      } else {
        lengthPct = 0;
        // TODO: maxShockTravel non valida (<= 0) per il calcolo del lengthPct dello shock.
      }
    }

    // Validità: ampiezza > soglia % E durata > soglia ms (confronti stretti)
    final bool isValid = ampPct > cycleLengthThresholdPct && (durUs / 1000.0) > timeThresholdMs;

    final List<double> spds = [];
    final List<double> poss = [];
    double maxV = 0;
    double maxVPos = 0;

    for (int i = start; i <= end; i++) {
      final double p = _pos(records[i], ch);
      final double v = _vel(records[i], ch).abs();
      spds.add(v);
      poss.add(p);
      if (v > maxV) {
        maxV = v;
        maxVPos = p;
      }
    }

    allCycles.add(AnalyzedCycle(
      isCompression: comp,
      startTimeUs: records[start].timestampUs,
      endTimeUs: records[end].timestampUs,
      startDisp: sVal,
      peakDisp: eVal,
      endDisp: eVal,
      length: amp,
      durationUs: durUs,
      speeds: spds,
      positions: poss,
      maxV: maxV,
      maxVPos: maxVPos,
      isValid: isValid,
      amplitudePct: ampPct,
      lengthPct: lengthPct,
    ));
  }

  List<_ThresholdEvent> _detectThresholdEvents({
    required List<TelemetryRecord> records,
    required TelemetryChannel channel,
    required double maxTravel,
    required double entryRatio,
    required double exitRatio,
    required int minGapMs,
  }) {
    if (records.isEmpty || maxTravel <= 0) return [];
    
    final List<_ThresholdEvent> events = [];
    bool active = false;
    bool eventReachedFull = false;
    int currentStartTimeUs = 0;
    
    // Parametri per il "Full" (centralizzati in AppConfig)
    const double fullEntry = AppConfig.fullBottomOutEntryRatio;
    const double fullExit = AppConfig.fullBottomOutExitRatio;
    bool isCurrentlyFull = false;

    for (int i = 0; i < records.length; i++) {
      final r = records[i];
      final double ratio = _pos(r, channel) / maxTravel;

      if (!active) {
        if (ratio >= entryRatio) {
          // Controlliamo se dobbiamo fondere con l'ultimo evento
          if (events.isNotEmpty && (r.timestampUs - events.last.endTimeUs) <= (minGapMs * 1000)) {
            active = true;
            // Riapriamo l'ultimo evento
            final last = events.removeLast();
            currentStartTimeUs = last.startTimeUs;
            // Impostiamo lo stato "Full" attuale in base al campione corrente
            isCurrentlyFull = ratio >= fullEntry;
            eventReachedFull = last.isFull || isCurrentlyFull;
          } else {
            active = true;
            currentStartTimeUs = r.timestampUs;
            // Valuta il full anche sul campione di ingresso
            isCurrentlyFull = ratio >= fullEntry;
            eventReachedFull = isCurrentlyFull;
          }
        }
      } else {
        // Logica per rilevare se tocchiamo il "Full" all'interno dell'evento attivo
        if (!isCurrentlyFull && ratio >= fullEntry) {
          isCurrentlyFull = true;
          eventReachedFull = true;
        } else if (isCurrentlyFull && ratio < fullExit) {
          isCurrentlyFull = false;
        }

        // Uscita dall'evento (Hysteresis)
        if (ratio < exitRatio) {
          active = false;
          isCurrentlyFull = false;
          events.add(_ThresholdEvent(currentStartTimeUs, r.timestampUs, isFull: eventReachedFull));
        }
      }
    }
    
    // Chiudiamo l'eventuale evento rimasto aperto alla fine del file
    if (active) {
      events.add(_ThresholdEvent(currentStartTimeUs, records.last.timestampUs, isFull: eventReachedFull));
    }

    return events;
  }

  List<DynamicCyclePoint> _toDynamicPoints(List<AnalyzedCycle> cycles, double maxT, {double? maxShockTravel}) {
    return cycles.map((c) {
      double vPctS;
      if (maxShockTravel != null && maxShockTravel > 0) {
        // SZ3 compliance: vPctS must be Peak Velocity expressed as % of shaft travel per second.
        // maxT is wheelMaxTravel, maxShockTravel is the actual shock stroke (mm).
        // LR_avg = wheelMaxTravel / maxShockTravel.
        // Peak Speed at shock (mm/s) = c.maxV (wheel peak) / LR_avg.
        final double lrAvg = maxT / maxShockTravel;
        final double vShock = c.maxV / lrAvg;
        vPctS = vShock / maxShockTravel * 100.0;
      } else {
        // Fork case: c.maxV is mm/s, maxT is mm.
        vPctS = c.maxV / maxT * 100.0;
      }
      return DynamicCyclePoint(
        amplitudePct: c.lengthPct, // SZ3: Length of cycle expressed as % of stroke
        velocityPctS: vPctS,       // SZ3: Peak velocity of cycle expressed as % of stroke per second
        durationUs: c.durationUs,
      );
    }).toList();
  }

  List<SpeedBalancePoint> _filterSpeedBalancePoints(List<SpeedBalancePoint> points, double gSize) {
    if (gSize <= 0) return points;
    final Map<String, SpeedBalancePoint> grid = {};
    for (final p in points) {
      grid["${(p.vComp / gSize).floor()}_${(p.vReb / gSize).floor()}"] = p;
    }
    return grid.values.toList();
  }

  List<DampingPoint> _filterDampingPoints(List<DampingPoint> points, double gx, double gy) {
    if (gx <= 0 || gy <= 0) return points;
    final Map<String, DampingPoint> grid = {};
    for (final p in points) {
       final key = "${(p.position / gx).floor()}_${(p.velocity / gy).floor()}";
       if (!grid.containsKey(key) || p.velocity.abs() > grid[key]!.velocity.abs()) grid[key] = p;
    }
    return grid.values.toList();
  }

  _EnvelopesResult _calculateStatisticalEnvelopes(List<DampingPoint> points) {
    if (points.isEmpty) return _EnvelopesResult([], []);
    final Map<int, List<double>> bins = {};
    for (final p in points) {
      bins.putIfAbsent((p.position / 2.0).floor(), () => []).add(p.velocity.abs());
    }
    
    final List<Point<double>> p95 = [];
    final List<Point<double>> median = [];

    bins.forEach((bin, vals) {
      if (vals.isNotEmpty) {
        vals.sort();
        final posX = bin * 2.0 + 1.0;
        median.add(Point(posX, vals[vals.length ~/ 2]));
        p95.add(Point(posX, vals[(vals.length * 0.95).floor().clamp(0, vals.length - 1)]));
      }
    });

    int sorter(Point<double> a, Point<double> b) => a.x.compareTo(b.x);
    p95.sort(sorter);
    median.sort(sorter);

    return _EnvelopesResult(p95, median);
  }

  EndStrokeMetrics _calculateEndStrokeMetricsFromEvents({
    required List<_ThresholdEvent> events,
    required List<TelemetryRecord> records,
    List<bool>? mask,
    List<bool>? isIntervalGap,
  }) {
    if (events.isEmpty || records.isEmpty) {
      return EndStrokeMetrics(
        eventCount: 0,
        exposurePercent: 0,
        avgDurationMs: 0,
        minDurationMs: 0,
        maxDurationMs: 0,
        totalDurationMs: 0,
      );
    }
    double totalMs = 0, minMs = double.infinity, maxMs = 0;
    for (final e in events) {
      final d = e.durationUs / 1000.0;
      totalMs += d;
      if (d < minMs) minMs = d;
      if (d > maxMs) maxMs = d;
    }

    // Calcoliamo il tempo totale "valido" escludendo pause e gap
    double validTimeUs = 0;
    for (int i = 0; i < records.length - 1; i++) {
      final dt = (records[i + 1].timestampUs - records[i].timestampUs).toDouble();
      if (dt <= 0) continue;
      
      bool excluded = false;
      if (mask != null && i < mask.length && (mask[i] || mask[i+1])) excluded = true;
      if (isIntervalGap != null && i < isIntervalGap.length && isIntervalGap[i]) excluded = true;

      if (!excluded) {
        validTimeUs += dt;
      }
    }

    return EndStrokeMetrics(
      eventCount: events.length,
      exposurePercent: validTimeUs > 0 ? (totalMs * 1000 / validTimeUs) * 100 : 0.0,
      avgDurationMs: totalMs / events.length,
      minDurationMs: minMs,
      maxDurationMs: maxMs,
      totalDurationMs: totalMs,
    );
  }

  _PauseResult _detectPauses(List<TelemetryRecord> records, List<bool> velocityUndefined, List<bool> isIntervalGap) {
    if (records.isEmpty) {
      return _PauseResult(pauses: [], isPaused: [], totalPauseSec: 0, activeDurationSec: 0, dropoutCount: 0);
    }
    
    final int n = records.length;
    final List<bool?> rawStill = List.filled(n, null);
    for (int i = 0; i < n; i++) {
      if (!velocityUndefined[i]) {
        rawStill[i] = records[i].forkMmS.abs() < deadBandOnForkMmS && 
                      records[i].shockMmS.abs() < deadBandOnShockMmS;
      }
    }

    final List<bool> isStill = List.filled(n, false);
    bool currentStill = false;
    for (int i = 0; i < n; i++) {
      if (rawStill[i] != null) currentStill = rawStill[i]!;
      isStill[i] = currentStill;
    }
    currentStill = false;
    for (int i = n - 1; i >= 0; i--) {
      if (rawStill[i] != null) currentStill = rawStill[i]!;
      if (rawStill[i] == null) isStill[i] = isStill[i] || currentStill;
    }

    final List<PauseInterval> pauses = [];
    final List<bool> isPaused = List.filled(n, false);
    int dropoutCount = 0;
    for (int i = 0; i < isIntervalGap.length; i++) {
      if (isIntervalGap[i]) dropoutCount++;
    }

    int? currentStart;
    
    for (int i = 0; i < n; i++) {
      bool canContinueStill = isStill[i];
      
      // I dropout (gap) non creano pause di tipo "gap". 
      // Se un dropout avviene durante una sosta (still), la sosta continua.
      // Se un dropout avviene mentre non si è in sosta, non succede nulla (non è una pausa).

      if (canContinueStill) {
        if (currentStart == null) currentStart = i;
      } else {
        if (currentStart != null) {
          final double dur = (records[i-1].timestampUs - records[currentStart!].timestampUs) / 1e6;
          if (dur >= pauseMinSeconds) {
            pauses.add(PauseInterval(
              startIdx: currentStart!,
              endIdx: i - 1,
              startTimeUs: records[currentStart!].timestampUs,
              endTimeUs: records[i-1].timestampUs,
              kind: PauseKind.still,
            ));
            for (int k = currentStart!; k <= i - 1; k++) isPaused[k] = true;
          }
          currentStart = null;
        }
      }
    }
    
    if (currentStart != null) {
      final double dur = (records.last.timestampUs - records[currentStart!].timestampUs) / 1e6;
      if (dur >= pauseMinSeconds) {
        pauses.add(PauseInterval(
          startIdx: currentStart!,
          endIdx: n - 1,
          startTimeUs: records[currentStart!].timestampUs,
          endTimeUs: records.last.timestampUs,
          kind: PauseKind.still,
        ));
        for (int k = currentStart!; k < n; k++) isPaused[k] = true;
      }
    }

    double totalPauseUs = 0;
    for (final p in pauses) totalPauseUs += (p.endTimeUs - p.startTimeUs);
    double totalFileUs = (records.last.timestampUs - records.first.timestampUs).toDouble();

    return _PauseResult(
      pauses: pauses,
      isPaused: isPaused,
      totalPauseSec: totalPauseUs / 1e6,
      activeDurationSec: (totalFileUs - totalPauseUs) / 1e6,
      dropoutCount: dropoutCount,
    );
  }

  /// Calcola le metriche di Harshness (Ruvidità).
  /// Si concentra sui piccoli urti (short-stroke)
  /// che generano velocità di compressione elevate e fastidiose.
  HarshnessMetrics _calculateHarshnessMetrics({
    required List<AnalyzedCycle> cycles,
    required double maxTravel,
  }) {
    // Filtriamo i cicli: solo compressione, validi, e con ampiezza < soglia
    final harshCycles = cycles.where((c) =>
        c.isCompression &&
        c.isValid &&
        c.amplitudePct < AppConfig.harshnessMaxAmplitudePct
    ).toList();

    if (harshCycles.length < AppConfig.harshnessMinEvents) {
      return HarshnessMetrics(
        index: 0,
        p95: 0,
        p99: 0,
        eventCount: harshCycles.length,
        isAvailable: false,
      );
    }

    final peakVelocities = harshCycles.map((c) => c.maxV).toList()..sort();

    double getPercentile(List<double> sorted, double p) {
      if (sorted.isEmpty) return 0.0;
      double pos = p * (sorted.length - 1);
      int index = pos.floor();
      double fraction = pos - index;
      if (index + 1 < sorted.length) {
        return sorted[index] + fraction * (sorted[index + 1] - sorted[index]);
      } else {
        return sorted[index];
      }
    }

    final p95 = getPercentile(peakVelocities, 0.95);
    final p99 = getPercentile(peakVelocities, 0.99);

    if (p99 <= p95) {
      return HarshnessMetrics(
        index: 0,
        p95: p95,
        p99: p99,
        eventCount: harshCycles.length,
        isAvailable: false,
      );
    }

    // Calcolo Severity
    double severitySum = 0;
    for (var c in harshCycles) {
      final diff = c.maxV - p95;
      if (diff > 0) severitySum += diff;
    }

    // Durata totale in secondi
    double tRun = 1.0;
    if (harshCycles.isNotEmpty) {
      final firstStart = harshCycles.map((c) => c.startTimeUs).reduce((a, b) => a < b ? a : b);
      final lastEnd = harshCycles.map((c) => c.endTimeUs).reduce((a, b) => a > b ? a : b);
      tRun = (lastEnd - firstStart) / 1000000.0;
    }
    if (tRun < 1.0) tRun = 1.0;

    final denominator = (p99 - p95) * tRun;
    final double index = (100.0 * severitySum / (denominator > 0 ? denominator : 1.0)).clamp(0.0, 100.0);

    return HarshnessMetrics(
      index: index,
      p95: p95,
      p99: p99,
      eventCount: harshCycles.length,
      isAvailable: true,
    );
  }

  PackDownMetrics _calculatePackDownMetrics({
    required List<AnalyzedCycle> allCycles,
    required double maxTravel,
  }) {
    final double tolerance = maxTravel * (AppConfig.packDownRefTolerancePct / 100.0);
    int totalConsidered = 0;
    int totalLowRecovery = 0;
    double sumRecovery = 0;
    int validSequences = 0;

    int i = 0;
    while (i < allCycles.length) {
      final cStart = allCycles[i];
      if (!cStart.isCompression || !cStart.isValid || 
          cStart.amplitudePct < packDownMinAmplitudePct || 
          cStart.amplitudePct > packDownMaxAmplitudePct) {
        i++;
        continue;
      }

      double m0 = cStart.startDisp;
      List<double> sequenceRecoveries = [];
      int currentIndex = i;

      while (currentIndex < allCycles.length - 1) {
        final hit = allCycles[currentIndex];
        final ext = allCycles[currentIndex + 1];

        if (ext.isCompression || ext.startTimeUs != hit.endTimeUs || !ext.isValid) break;
        if ((ext.durationUs / 1000.0) > packDownMaxGapMs) break;

        double mi = ext.endDisp;
        double peak = hit.peakDisp;
        
        double rec = (peak - m0).abs() > 0.001 
            ? ((peak - mi) / (peak - m0)).clamp(0.0, 1.0) 
            : 1.0;
        
        sequenceRecoveries.add(rec);

        if ((mi - m0).abs() <= tolerance) break;

        int nextHitIdx = currentIndex + 2;
        if (nextHitIdx >= allCycles.length) break;
        
        final nextHit = allCycles[nextHitIdx];
        if (!nextHit.isCompression ||
            !nextHit.isValid ||
            nextHit.startTimeUs != ext.endTimeUs ||
            nextHit.amplitudePct < packDownMinAmplitudePct ||
            nextHit.amplitudePct > packDownMaxAmplitudePct) {
          break;
        }
        
        currentIndex = nextHitIdx;
      }

      if (sequenceRecoveries.length >= packDownMinSequencePairs) {
        validSequences++;
        for (var r in sequenceRecoveries) {
          totalConsidered++;
          sumRecovery += r;
          if (r < packDownRecoveryThreshold) totalLowRecovery++;
        }
      }
      
      i = (currentIndex > i) ? currentIndex + 2 : i + 1;
    }

    bool isAvail = totalConsidered >= packDownMinEvents;
    return PackDownMetrics(
      packDownPct: totalConsidered > 0 ? (totalLowRecovery / totalConsidered * 100) : 0.0,
      consideredCount: totalConsidered,
      lowRecoveryCount: totalLowRecovery,
      avgRecovery: totalConsidered > 0 ? sumRecovery / totalConsidered : 0.0,
      sequenceCount: validSequences,
      isAvailable: isAvail,
    );
  }

  static BalanceTimeMetrics calculateBalanceTimeMetrics({
    required List<TelemetryRecord> records, 
    required double forkMax, 
    required double wheelMax, 
    double threshold = 0.20,
    BikeSetupAnalysisContext? setup,
    List<bool>? mask,
  }) {
    int fLead = 0, sLead = 0, bal = 0;
    final double lnThreshold = log(1.0 + threshold);
    
    for (int i = 0; i < records.length; i++) {
        if (mask != null && i < mask.length && mask[i]) continue;
        final r = records[i];
        // Analizziamo solo i momenti in cui entrambe le sospensioni sono attive (> soglia fisical activity)
        if (r.forkMmS.abs() > AppConfig.activityThresholdMmS && r.rearWheelMmS.abs() > AppConfig.activityThresholdMmS) {
           final double fNorm = r.forkMmS.abs() / forkMax;
           final double rNorm = r.rearWheelMmS.abs() / wheelMax;
           
           if (fNorm > 0 && rNorm > 0) {
             final double ratio = fNorm / rNorm;
             // Verifichiamo se il rapporto rientra nella "bolla" di bilanciamento
             if (log(ratio).abs() <= lnThreshold) {
               bal++;
             } else if (ratio > 1.0) {
               fLead++; // La forcella sta usando più corsa/velocità in proporzione
             } else {
               sLead++; // Lo shock sta usando più corsa/velocità in proporzione
             }
           }
        }
    }
    final total = fLead + sLead + bal;
    return total == 0 ? const BalanceTimeMetrics(0, 0, 0) : BalanceTimeMetrics(fLead / total, sLead / total, bal / total);
  }

  static BbiMetrics calculateBikeBalanceIndex({
    required List<TelemetryRecord> records, 
    required double forkMax, 
    required double wheelMax,
    BikeSetupAnalysisContext? setup,
    List<bool>? mask,
    List<bool>? isIntervalGap,
  }) {
    if (records.isEmpty) return const BbiMetrics(0, 0);
    // Usiamo il Sag dinamico (pesato sul tempo e senza gap) per un indice affidabile
    final double fSag = calculateDynamicSag(records, TelemetryChannel.fork, mask: mask, isIntervalGap: isIntervalGap);
    final double rSag = calculateDynamicSag(records, TelemetryChannel.shock, mask: mask, isIntervalGap: isIntervalGap);
    return BbiMetrics(fSag / forkMax * 100, rSag / wheelMax * 100);
  }

  static double calculateDynamicSag(
    List<TelemetryRecord> records, 
    TelemetryChannel channel, {
    List<bool>? mask,
    List<bool>? isIntervalGap,
  }) {
    if (channel == TelemetryChannel.combined) {
      throw ArgumentError("Combined channel has no dynamic sag");
    }

    if (records.length < 2) return 0;
    double weightedSum = 0;
    double totalTime = 0;

    for (int i = 0; i < records.length - 1; i++) {
      final dt = (records[i + 1].timestampUs - records[i].timestampUs).toDouble();
      
      // Protezione contro timestamp non validi o gap
      if (dt <= 0) continue;
      
      // Esclusione basata su maschera (pause) o gap rilevati
      bool excluded = false;
      if (mask != null && i < mask.length && (mask[i] || mask[i+1])) excluded = true;
      if (isIntervalGap != null && i < isIntervalGap.length && isIntervalGap[i]) excluded = true;

      if (excluded) continue;

      double val = 0;
      if (channel == TelemetryChannel.fork) {
        val = records[i].forkMm;
      } else if (channel == TelemetryChannel.shock) {
        val = records[i].rearWheelMm;
      }
      
      weightedSum += val * dt;
      totalTime += dt;
    }
    return totalTime > 0 ? weightedSum / totalTime : 0;
  }
}

class AnalyzedCycle {
  final bool isCompression;
  final int startTimeUs, endTimeUs;
  final double startDisp, peakDisp, endDisp, length, maxV, maxVPos;
  final List<double> speeds, positions;
  final int durationUs;
  final bool isValid;
  final double amplitudePct;
  /// Lunghezza del ciclo in % della corsa nel dominio di visualizzazione del canale
  /// (fork: stelo; shock: SHOCK), da non confondere con amplitudePct (dominio di lavoro: ruota per lo shock).
  final double lengthPct;

  AnalyzedCycle({
    required this.isCompression,
    required this.startTimeUs,
    required this.endTimeUs,
    required this.startDisp,
    required this.peakDisp,
    required this.endDisp,
    required this.length,
    required this.durationUs,
    required this.speeds,
    required this.positions,
    required this.maxV,
    required this.maxVPos,
    required this.isValid,
    required this.amplitudePct,
    required this.lengthPct,
  });
}

class _ThresholdEvent {
  final int startTimeUs, endTimeUs;
  final bool isFull;
  _ThresholdEvent(this.startTimeUs, this.endTimeUs, {this.isFull = false});
  int get durationUs => endTimeUs - startTimeUs;
}
