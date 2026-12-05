/// SCOPO: Modellare l'input normalizzato per il motore di regole.
/// COSA FA: Aggrega i dati provenienti da AnalysisResult e BikeSetup per fornire un'interfaccia semplificata ai moduli diagnostici (Spring, Damping, etc.).
/// COLLEGATO A: RuleEngine, AnalysisResult, BikeSetup.
import 'dart:math' as math;
import '../models/analysis_result.dart';
import '../models/bike_setup.dart';
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_metrics.dart';

/// Dati relativi a un singolo canale (forcella o ammortizzatore) per il motore di regole.
class RuleChannelInput {
  final bool isAvailable;

  /// Sag dinamico (percentuale e mm).
  final double? sagActivePct;
  final double? sagActiveMm;

  /// Escursione massima (percentuale e mm).
  final double? maxTravelPct;
  final double? maxTravelMm;

  /// Conteggi di fine corsa.
  final int? bottomOutCount;
  final int? fullBottomOutCount;
  final double? endStrokeExposurePct;

  /// Quote temporali nelle zone di travel.
  final double? zoneExtPct;
  final double? zoneSagPct;
  final double? zoneActivePct;
  final double? zoneDeepPct;

  /// Distribuzione della posizione (P10, P90, P95, mediana, picco, skewness, ecc.).
  final PositionDistribution? position;

  /// Statistiche sulle lunghezze degli urti (overlap, simmetria, ecc.).
  final LengthStats? lengths;

  /// Statistiche di velocità (LS/HS, mediana, percentili).
  final SpeedRuleStats? speed;

  /// Bilanciamento delle velocità (Compression vs Rebound).
  final double? speedBalanceRatio;
  final double? speedBalanceScore;
  final double? speedBiasPct;
  final bool isSpeedBalanceAvailable;
  final SpeedBalanceExtras? speedBalanceExtras;

  /// Metriche di recupero (Pack-down).
  final double? packDownPct;
  final double? packDownAvgRecovery;
  final int? packDownConsideredCount;
  final int? packDownSequenceCount;
  final bool isPackDownAvailable;

  /// Metriche di Damping (slope e distribuzione nelle zone).
  final double? dampingSlope;
  final double? dampingR2;
  final DampingZoneShares? dampingZoneShares;

  /// Qualità del segnale del canale.
  final double? qualityOutOfRangePct;
  final int? qualityValidCompCount;
  final int? qualityValidExtCount;

  RuleChannelInput({
    required this.isAvailable,
    this.sagActivePct,
    this.sagActiveMm,
    this.maxTravelPct,
    this.maxTravelMm,
    this.bottomOutCount,
    this.fullBottomOutCount,
    this.endStrokeExposurePct,
    this.zoneExtPct,
    this.zoneSagPct,
    this.zoneActivePct,
    this.zoneDeepPct,
    this.position,
    this.lengths,
    this.speed,
    this.speedBalanceRatio,
    this.speedBalanceScore,
    this.speedBiasPct,
    this.isSpeedBalanceAvailable = false,
    this.speedBalanceExtras,
    this.packDownPct,
    this.packDownAvgRecovery,
    this.packDownConsideredCount,
    this.packDownSequenceCount,
    this.isPackDownAvailable = false,
    this.dampingSlope,
    this.dampingR2,
    this.dampingZoneShares,
    this.qualityOutOfRangePct,
    this.qualityValidCompCount,
    this.qualityValidExtCount,
  });

  factory RuleChannelInput.fromAnalysis(AnalysisResult res, AppConfig config) {
    final records = res.allRecords;
    if (records.length < 2 || res.channelMaxTravel <= 0) {
      return RuleChannelInput(
        isAvailable: false,
        bottomOutCount: res.allRecords.isNotEmpty ? res.bottomOutCount : null,
        fullBottomOutCount: res.allRecords.isNotEmpty ? res.fullBottomOutCount : null,
      );
    }

    final double firstTs = records.first.timestampUs.toDouble();
    final double lastTs = records.last.timestampUs.toDouble();
    final double nominalDtUs = (lastTs - firstTs) / (records.length - 1);
    final double gapThresholdUs = 5.0 * nominalDtUs;

    final List<double> filteredPos = [];
    final List<double> filteredWeights = [];
    final List<double> allRawPos = [];

    for (int i = 0; i < records.length; i++) {
      final r = records[i];
      double posMm = (res.analyzedChannel == TelemetryChannel.fork) ? r.forkMm : r.shockMm;
      allRawPos.add(posMm);

      if (i < records.length - 1) {
        final r2 = records[i + 1];
        final dtUs = (r2.timestampUs - r.timestampUs).toDouble();

        if (dtUs <= 0 || dtUs > gapThresholdUs) continue;
        if (config.excludePausesFromMetrics && res.isPaused.isNotEmpty && res.isPaused[i]) continue;

        double limite = res.channelMaxTravel;
        if (res.analyzedChannel == TelemetryChannel.shock &&
            res.setupContext != null &&
            res.setupContext!.maxShockTravel > 0) {
          limite = res.setupContext!.maxShockTravel;
        }
        filteredPos.add(posMm / limite * 100.0);
        filteredWeights.add(dtUs / 1e6);
      }
    }

    final posDist = computePositionDistribution(
      positionsPct: filteredPos,
      weightsSec: filteredWeights,
      bucketSizePct: config.travelBucketPct,
      shoulderFromPct: AppConfig.shoulderFromPct,
      shoulderToPct: AppConfig.shoulderToPct,
      secondPeakMinRatio: AppConfig.secondPeakMinRatio,
      secondPeakValleyRatio: AppConfig.secondPeakValleyRatio,
      smoothingBuckets: config.travelSmoothingBuckets,
    );

    final sBandThreshold = config.speedThreshold;

    final sStats = computeSpeedRuleStats(
      compPeaks: res.compressionPeakSpeeds,
      extPeaks: res.extensionPeakSpeeds,
      channelMaxTravel: res.channelMaxTravel,
      bandThresholdMmS: sBandThreshold,
      minCycles: AppConfig.minCyclesPerSpeedBand,
    );

    final sbExtras = computeSpeedBalanceExtras(
      points: res.speedBalancePoints,
      thresholdMmS: config.speedThreshold,
      offDiagTol: AppConfig.speedOffDiagTol,
      minCycles: config.minCyclesForBalance,
      mLS: res.speedMLS > 0 ? res.speedMLS : null,
      mHS: res.speedMHS > 0 ? res.speedMHS : null,
    );

    final dZoneShares = computeDampingZoneShares(
      pts: res.dampingPoints,
      channelMaxTravel: res.channelMaxTravel,
      sagPct: res.channelMaxTravel > 0 ? (res.dynamicSag / res.channelMaxTravel * 100.0) : 0.0,
      sagHalfWidthPct: AppConfig.dampingZoneSagHalfWidthPct,
      midFromPct: AppConfig.dampingZoneMidFromPct,
      midToPct: AppConfig.dampingZoneMidToPct,
      deepFromPct: AppConfig.dampingZoneDeepFromPct,
      deepToPct: AppConfig.dampingZoneDeepToPct,
      dominantMinPct: AppConfig.dampingDominantMinPct,
    );

    double? sagPct, maxTPct, sagActiveMm;
    sagActiveMm = res.dynamicSag;
    if (res.analyzedChannel == TelemetryChannel.fork) {
      sagPct = res.forkMaxTravel > 0 ? (res.dynamicSag / res.forkMaxTravel * 100) : null;
      maxTPct = res.forkMaxTravel > 0 ? (res.maxDisplacement / res.forkMaxTravel * 100) : null;
    } else {
      if (res.setupContext != null && res.setupContext!.maxShockTravel > 0) {
        sagPct = res.shockSagDiagnosticPct;
        sagActiveMm = (res.shockSagDiagnosticPct / 100.0) * res.setupContext!.maxShockTravel;
      } else {
        sagPct = res.wheelMaxTravel > 0 ? (res.dynamicSag / res.wheelMaxTravel * 100) : null;
      }
      // TODO(verifica futura): per lo shock maxTravelPct è in dominio RUOTA (res.maxDisplacement / wheelMaxTravel), mentre sag e distribuzione di posizione sono in dominio SHOCK. Valutare se portare in dominio shock anche R1, R2, R7 (e maxTravelLowPctShock / maxTravelHighPct) per evitare errori dovuti al LR.
      maxTPct = res.wheelMaxTravel > 0 ? (res.maxDisplacement / res.wheelMaxTravel * 100) : null;
    }

    double? maxShockTravelForRange;
    if (res.analyzedChannel == TelemetryChannel.shock && res.setupContext != null && res.setupContext!.maxShockTravel > 0) {
      maxShockTravelForRange = res.setupContext!.maxShockTravel;
    }

    return RuleChannelInput(
      isAvailable: true,
      sagActivePct: sagPct,
      sagActiveMm: sagActiveMm,
      maxTravelPct: maxTPct,
      maxTravelMm: res.maxDisplacement,
      bottomOutCount: res.bottomOutCount,
      fullBottomOutCount: res.fullBottomOutCount,
      endStrokeExposurePct: res.endStroke?.exposurePercent,
      zoneExtPct: posDist != null ? res.travelExtPct : null,
      zoneSagPct: posDist != null ? res.travelSagPct : null,
      zoneActivePct: posDist != null ? res.travelActivePct : null,
      zoneDeepPct: posDist != null ? res.travelDeepPct : null,
      position: posDist,
      lengths: computeLengthStats(
        // Nota: compressionCyclePct e extensionCyclePct derivano da AnalyzedCycle.lengthPct.
        // Per il canale shock, usano il dominio Shock (mm shock / corsa shock) per riflettere
        // il lavoro fisico dell'elemento elastico, come richiesto dalla specifica (§5.2).
        compPct: res.compressionCyclePct,
        extPct: res.extensionCyclePct,
        bucketSizePct: config.travelBucketPct,
        lengthDeepPct: AppConfig.lengthDeepPct,
        lengthSmallPct: AppConfig.lengthSmallPct,
        shoulderFromPct: AppConfig.lengthSmallShoulderFromPct,
        shoulderToPct: AppConfig.lengthSmallShoulderToPct,
      ),
      speed: sStats,
      speedBalanceRatio: res.speedBalanceAvailable ? res.balanceSpeedRatio : null,
      speedBalanceScore: res.speedBalanceAvailable ? res.speedBalanceScore : null,
      speedBiasPct: res.speedBalanceAvailable ? res.speedBiasPct : null,
      isSpeedBalanceAvailable: res.speedBalanceAvailable,
      speedBalanceExtras: sbExtras,
      packDownPct: res.packDown?.packDownPct,
      packDownAvgRecovery: res.packDown?.avgRecovery,
      packDownConsideredCount: res.packDown?.consideredCount,
      packDownSequenceCount: res.packDown?.sequenceCount,
      isPackDownAvailable: res.packDown?.isAvailable ?? false,
      dampingSlope: res.dampingCompSlope,
      dampingR2: res.dampingCompR2,
      dampingZoneShares: dZoneShares,
      qualityOutOfRangePct: (res.analyzedChannel == TelemetryChannel.shock)
          ? (maxShockTravelForRange != null ? outOfRangePct(allRawPos, maxShockTravelForRange) : null)
          : outOfRangePct(allRawPos, res.channelMaxTravel),
      qualityValidCompCount: res.analyzedChannel == TelemetryChannel.fork ? res.forkCompCount : res.shockCompCount,
      qualityValidExtCount: res.analyzedChannel == TelemetryChannel.fork ? res.forkExtCount : res.shockExtCount,
    );
  }
}

class RuleCombinedInput {
  final double? compressionScore;
  final double? reboundScore;
  final double? compressionRatio;
  final double? reboundRatio;
  final bool isCompressionAvailable;
  final bool isReboundAvailable;
  final double? minR2;
  final double? compMinR2;
  final double? rebMinR2;
  final double? compBalancedPct;
  final double? rebBalancedPct;
  final double? sagDeltaPct;
  final CombinedTravelCompare? travelCompare;
  final double? rebMedianRatioShockOverFork;

  RuleCombinedInput({
    this.compressionScore,
    this.reboundScore,
    this.compressionRatio,
    this.reboundRatio,
    this.isCompressionAvailable = false,
    this.isReboundAvailable = false,
    this.minR2,
    this.compMinR2,
    this.rebMinR2,
    this.compBalancedPct,
    this.rebBalancedPct,
    this.sagDeltaPct,
    this.travelCompare,
    this.rebMedianRatioShockOverFork,
  });

  factory RuleCombinedInput.fromAnalysis(
    AnalysisResult? fork,
    AnalysisResult? shock,
    RuleChannelInput forkInput,
    RuleChannelInput shockInput,
  ) {
    if (fork == null || shock == null) return RuleCombinedInput();

    final db = fork.dynamicBalance;
    double? mR2;
    if (db.isCompressionAvailable || db.isReboundAvailable) {
      final List<double> r2s = [];
      if (db.isCompressionAvailable) { r2s.add(db.forkCompR2); r2s.add(db.rearCompR2); }
      if (db.isReboundAvailable) { r2s.add(db.forkRebR2); r2s.add(db.rearRebR2); }
      if (r2s.isNotEmpty) mR2 = r2s.reduce(math.min);
    }

    double? cMinR2;
    if (db.isCompressionAvailable) {
      cMinR2 = math.min(db.forkCompR2, db.rearCompR2);
    }

    double? rMinR2;
    if (db.isReboundAvailable) {
      rMinR2 = math.min(db.forkRebR2, db.rearRebR2);
    }

    double? compBPct, rebBPct;
    if (db.isCompressionAvailable) {
      final t = db.compBalancedTime + db.compUnbalancedTime;
      if (t > 0) compBPct = db.compBalancedTime / t * 100;
    }
    if (db.isReboundAvailable) {
      final t = db.rebBalancedTime + db.rebUnbalancedTime;
      if (t > 0) rebBPct = db.rebBalancedTime / t * 100;
    }

    CombinedTravelCompare? tComp;
    if (forkInput.position != null && shockInput.position != null) {
      tComp = compareDistributions(forkInput.position!, shockInput.position!, fork.travelActivePct, shock.travelActivePct);
    }

    double? rebRatio;
    if (fork.extensionPeakSpeeds.isNotEmpty && shock.extensionPeakSpeeds.isNotEmpty) {
      final fMed = _median(fork.extensionPeakSpeeds);
      final sMed = _median(shock.extensionPeakSpeeds);
      final fMedPct = fork.channelMaxTravel > 0 ? (fMed / fork.channelMaxTravel * 100) : 0;
      final sMedPct = shock.channelMaxTravel > 0 ? (sMed / shock.channelMaxTravel * 100) : 0;
      if (fMedPct > 0) rebRatio = sMedPct / fMedPct;
    }

    return RuleCombinedInput(
      compressionScore: db.isCompressionAvailable ? db.compressionScore : null,
      reboundScore: db.isReboundAvailable ? db.reboundScore : null,
      compressionRatio: db.isCompressionAvailable ? db.compressionRatio : null,
      reboundRatio: db.isReboundAvailable ? db.reboundRatio : null,
      isCompressionAvailable: db.isCompressionAvailable,
      isReboundAvailable: db.isReboundAvailable,
      minR2: mR2,
      compMinR2: cMinR2,
      rebMinR2: rMinR2,
      compBalancedPct: compBPct,
      rebBalancedPct: rebBPct,
      sagDeltaPct: fork.bbi.bbi,
      travelCompare: tComp,
      rebMedianRatioShockOverFork: rebRatio,
    );
  }

  static double _median(List<double> list) {
    if (list.isEmpty) return 0;
    final sorted = List<double>.from(list)..sort();
    final middle = sorted.length ~/ 2;
    if (sorted.length % 2 == 1) return sorted[middle];
    return (sorted[middle - 1] + sorted[middle]) / 2.0;
  }
}

class RuleSetupInput {
  final bool hasForkLsc, hasForkHsc, hasForkLsr, hasForkHsr;
  final bool hasShockLsc, hasShockHsc, hasShockLsr, hasShockHsr;
  final String? forkPsi, shockPsi, forkTokens, shockTokens;

  RuleSetupInput({
    required this.hasForkLsc, required this.hasForkHsc, required this.hasForkLsr, required this.hasForkHsr,
    required this.hasShockLsc, required this.hasShockHsc, required this.hasShockLsr, required this.hasShockHsr,
    this.forkPsi, this.shockPsi, this.forkTokens, this.shockTokens,
  });

  factory RuleSetupInput.fromSetup(BikeSetup s) => RuleSetupInput(
    hasForkLsc: s.forkLsc != null && s.forkLsc!.isNotEmpty,
    hasForkHsc: s.forkHsc != null && s.forkHsc!.isNotEmpty,
    hasForkLsr: s.forkLsr != null && s.forkLsr!.isNotEmpty,
    hasForkHsr: s.forkHsr != null && s.forkHsr!.isNotEmpty,
    hasShockLsc: s.shockLsc != null && s.shockLsc!.isNotEmpty,
    hasShockHsc: s.shockHsc != null && s.shockHsc!.isNotEmpty,
    hasShockLsr: s.shockLsr != null && s.shockLsr!.isNotEmpty,
    hasShockHsr: s.shockHsr != null && s.shockHsr!.isNotEmpty,
    forkPsi: s.forkPsi, shockPsi: s.shockPsi, forkTokens: s.forkTokens, shockTokens: s.shockTokens,
  );
}

class RuleDataQuality {
  final double activeDurationSec, totalPauseSec, longestPauseSec, totalDurationSec;
  final int pauseCount;
  final String? travelMismatchWarning;
  final List<String> analyzerWarnings;

  RuleDataQuality({
    required this.activeDurationSec, required this.pauseCount, required this.totalPauseSec,
    required this.longestPauseSec, required this.totalDurationSec, this.travelMismatchWarning,
    required this.analyzerWarnings,
  });

  factory RuleDataQuality.fromAnalysis(AnalysisResult res) {
    double totalStillP = 0, longestP = 0;
    int countP = 0;
    for (final p in res.pauses) {
      if (p.kind == PauseKind.still) {
        totalStillP += p.durationSec;
        if (p.durationSec > longestP) longestP = p.durationSec;
        countP++;
      }
    }
    // totalDurationSec include TUTTE le pause (still + gap) come da res.totalPauseSec.
    // pauseTotalPct (per l'utente) si calcolerà come totalStillP / totalDurationSec.
    return RuleDataQuality(
      activeDurationSec: res.activeDurationSec,
      pauseCount: countP,
      totalPauseSec: totalStillP,
      longestPauseSec: longestP,
      totalDurationSec: res.activeDurationSec + res.totalPauseSec,
      travelMismatchWarning: res.travelMismatchWarning,
      analyzerWarnings: List.from(res.warnings),
    );
  }
}

class RuleInput {
  final RuleChannelInput fork, shock;
  final RuleCombinedInput combined;
  final RuleSetupInput setup;
  final RuleDataQuality quality;

  RuleInput({required this.fork, required this.shock, required this.combined, required this.setup, required this.quality});

  factory RuleInput.fromAnalysis(Map<TelemetryChannel, AnalysisResult> results, BikeSetup setup, AppConfig config) {
    final fRes = results[TelemetryChannel.fork];
    final sRes = results[TelemetryChannel.shock];
    final fIn = fRes != null ? RuleChannelInput.fromAnalysis(fRes, config) : RuleChannelInput(isAvailable: false);
    final sIn = sRes != null ? RuleChannelInput.fromAnalysis(sRes, config) : RuleChannelInput(isAvailable: false);
    return RuleInput(
      fork: fIn, shock: sIn, combined: RuleCombinedInput.fromAnalysis(fRes, sRes, fIn, sIn),
      setup: RuleSetupInput.fromSetup(setup),
      quality: fRes != null ? RuleDataQuality.fromAnalysis(fRes) : (sRes != null ? RuleDataQuality.fromAnalysis(sRes) : RuleDataQuality(activeDurationSec: 0, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 0, analyzerWarnings: [])),
    );
  }
}
