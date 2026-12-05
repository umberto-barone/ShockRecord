/**
 * SCOPO: Definizione dei modelli dati per i risultati dell'analisi telemetrica.
 * COSA FA: Struttura i dati calcolati (travel, speed, damping, balance) per essere visualizzati nella UI.
 * COLLEGATO A: ShockAnalyzer (calcolo), AnalysisScreen (visualizzazione), TelemetryRecord (dati base).
 */

import 'telemetry_record.dart';

class BikeSetupAnalysisContext {
  final double maxForkTravel;
  final double wheelTravel;
  final double maxShockTravel;
  final double? lrStart;
  final double? lrSag;
  final double? lrEnd;

  BikeSetupAnalysisContext({
    required this.maxForkTravel,
    required this.wheelTravel,
    required this.maxShockTravel,
    this.lrStart,
    this.lrSag,
    this.lrEnd,
  });

  double get lrAvg {
    if (maxShockTravel > 0) return wheelTravel / maxShockTravel;
    return 1.0;
  }
}

class SpeedBalancePoint {
  final double vComp;
  final double vReb;
  SpeedBalancePoint({required this.vComp, required this.vReb});
}

class DampingPoint {
  final double position;
  final double velocity;
  DampingPoint({required this.position, required this.velocity});
}

class DynamicCyclePoint {
  final double amplitudePct;
  final double velocityPctS;
  final int durationUs;
  DynamicCyclePoint({required this.amplitudePct, required this.velocityPctS, required this.durationUs});
}

class BalanceTimeMetrics {
  final double forkLeadComp;
  final double shockLeadComp;
  final double balancedComp;
  
  const BalanceTimeMetrics(this.forkLeadComp, this.shockLeadComp, this.balancedComp);

  double get balancedPct => balancedComp * 100;
  double get frontUnbalancedPct => forkLeadComp * 100;
  double get rearUnbalancedPct => shockLeadComp * 100;
}

class BbiMetrics {
  final double forkBbi;
  final double rearBbi;
  const BbiMetrics(this.forkBbi, this.rearBbi);

  double get bbi => forkBbi - rearBbi;
}

class DynamicBalanceMetrics {
  final double compressionScore;
  final double reboundScore;
  final double compressionRatio;
  final double reboundRatio;
  final double compLogDiff;
  final double rebLogDiff;
  final double compBalancedTime;
  final double compUnbalancedTime;
  final double rebBalancedTime;
  final double rebUnbalancedTime;
  final bool isCompressionAvailable;
  final bool isReboundAvailable;

  // Slope and Intercept for plotting y = mx + b
  final double forkCompSlope;
  final double rearCompSlope;
  final double forkRebSlope;
  final double rearRebSlope;
  final double forkCompIntercept;
  final double rearCompIntercept;
  final double forkRebIntercept;
  final double rearRebIntercept;

  final double forkCompR2;
  final double rearCompR2;
  final double forkRebR2;
  final double rearRebR2;

  DynamicBalanceMetrics({
    required this.compressionScore,
    required this.reboundScore,
    required this.compressionRatio,
    required this.reboundRatio,
    required this.compLogDiff,
    required this.rebLogDiff,
    required this.compBalancedTime,
    required this.compUnbalancedTime,
    required this.rebBalancedTime,
    required this.rebUnbalancedTime,
    required this.isCompressionAvailable,
    required this.isReboundAvailable,
    required this.forkCompSlope,
    required this.rearCompSlope,
    required this.forkRebSlope,
    required this.rearRebSlope,
    required this.forkCompIntercept,
    required this.rearCompIntercept,
    required this.forkRebIntercept,
    required this.rearRebIntercept,
    required this.forkCompR2,
    required this.rearCompR2,
    required this.forkRebR2,
    required this.rearRebR2,
  });
}

class CloudMetrics {
  final double bothOn;
  final double forkOnly;
  final double shockOnly;
  final double bothOff;
  CloudMetrics(this.bothOn, this.forkOnly, this.shockOnly, this.bothOff);
}

class EndStrokeMetrics {
  final int eventCount;
  final double exposurePercent;
  final double avgDurationMs;
  final double minDurationMs;
  final double maxDurationMs;
  final double totalDurationMs;

  EndStrokeMetrics({
    required this.eventCount,
    required this.exposurePercent,
    required this.avgDurationMs,
    required this.minDurationMs,
    required this.maxDurationMs,
    required this.totalDurationMs,
  });
}

class HarshnessMetrics {
  final double index;
  final double p95;
  final double p99;
  final int eventCount;
  final bool isAvailable;

  HarshnessMetrics({
    required this.index,
    required this.p95,
    required this.p99,
    required this.eventCount,
    required this.isAvailable,
  });
}

class PackDownMetrics {
  final double packDownPct;
  final int consideredCount;
  final int lowRecoveryCount;
  final double avgRecovery;
  final int sequenceCount;
  final bool isAvailable;

  PackDownMetrics({
    required this.packDownPct,
    required this.consideredCount,
    required this.lowRecoveryCount,
    required this.avgRecovery,
    this.sequenceCount = 0,
    required this.isAvailable,
  });
}

enum PauseKind { still, gap }

class PauseInterval {
  final int startIdx;
  final int endIdx;
  final int startTimeUs;
  final int endTimeUs;
  final PauseKind kind;

  PauseInterval({
    required this.startIdx,
    required this.endIdx,
    required this.startTimeUs,
    required this.endTimeUs,
    required this.kind,
  });

  double get durationSec => (endTimeUs - startTimeUs) / 1e6;
}

class AnalysisResult {
  final TelemetryChannel analyzedChannel;
  final double channelMaxTravel;
  final double forkMaxTravel;
  final double wheelMaxTravel;

  final int bottomOutCount;
  final int fullBottomOutCount;
  final double dynamicSag;
  final double maxDisplacement;
  final Map<int, double> travelHistogram;
  final Map<int, double> forkTravelHistogram;
  final Map<int, double> shockTravelHistogram;

  final double travelExtPct;
  final double travelSagPct;
  final double travelActivePct;
  final double travelDeepPct;
  final double travelMedianPct;
  final double travelPeakPct;
  final double travelP95Pct;
  // Nuovi campi per memorizzare le statistiche dello shock separatamente nel canale combinato
  final double shockTravelMedianPct;
  final double shockTravelPeakPct;
  final double shockTravelP95Pct;
  final double shockSagDiagnosticPct;

  final List<double> compressionCycleLengths;
  final List<double> extensionCycleLengths;
  final List<double> compressionCyclePct;
  final List<double> extensionCyclePct;
  final List<double> compressionSpeeds;
  final List<double> extensionSpeeds;
  final List<double> compressionPeakSpeeds;
  final List<double> extensionPeakSpeeds;
  final List<TelemetryRecord> allRecords;

  final List<SpeedBalancePoint> speedBalancePoints;
  final List<SpeedBalancePoint> speedBalancePlotPoints;
  final double speedBalanceScore;
  final double balanceSpeedRatio;
  final double speedBalanceIntercept;
  final double speedBiasPct;
  final bool speedBalanceAvailable;

  final double speedMLS;
  final double speedMHS;

  final List<DampingPoint> dampingPoints;
  final List<DampingPoint> dampingPlotPoints;
  final List<DampingPoint> dampingCompEnvelopeP95;
  final List<DampingPoint> dampingCompEnvelopeMedian;
  final List<DampingPoint> dampingExtEnvelopeP95;
  final List<DampingPoint> dampingExtEnvelopeMedian;
  
  final double dampingCompSlope;
  final double dampingCompIntercept;
  final double dampingCompR2;
  final double dampingExtSlope;
  final double dampingExtIntercept;
  final double dampingExtR2;

  final DynamicBalanceMetrics dynamicBalance;
  final BalanceTimeMetrics balanceTime;
  final BbiMetrics bbi;

  final List<DynamicCyclePoint> forkCompCycles;
  final List<DynamicCyclePoint> rearCompCycles;
  final List<DynamicCyclePoint> forkRebCycles;
  final List<DynamicCyclePoint> rearRebCycles;

  final int forkCompCount;
  final int forkExtCount;
  final int shockCompCount;
  final int shockExtCount;
  
  final String? travelMismatchWarning;
  final int gapCount;
  final int dropoutCount;
  final double maxGapMs;
  final int discardedRows;
  
  final EndStrokeMetrics? endStroke;
  final HarshnessMetrics? harshness;
  final PackDownMetrics? packDown;
  final CloudMetrics? cloudMetrics;

  final List<int> cloudForkState;
  final List<int> cloudRearState;

  final List<PauseInterval> pauses;
  final double totalPauseSec;
  final double activeDurationSec;
  final List<bool> isPaused;
  bool get hasPause => pauses.isNotEmpty;

  final List<String> warnings;
  final List<String> sessionWarnings;
  final BikeSetupAnalysisContext? setupContext;

  AnalysisResult({
    required this.analyzedChannel,
    required this.channelMaxTravel,
    required this.forkMaxTravel,
    required this.wheelMaxTravel,
    required this.bottomOutCount,
    this.fullBottomOutCount = 0,
    required this.dynamicSag,
    required this.maxDisplacement,
    required this.travelHistogram,
    this.forkTravelHistogram = const {},
    this.shockTravelHistogram = const {},
    this.travelExtPct = 0,
    this.travelSagPct = 0,
    this.travelActivePct = 0,
    this.travelDeepPct = 0,
    this.travelMedianPct = 0,
    this.travelPeakPct = 0,
    this.travelP95Pct = 0,
    this.shockTravelMedianPct = 0,
    this.shockTravelPeakPct = 0,
    this.shockTravelP95Pct = 0,
    this.shockSagDiagnosticPct = 0,
    this.compressionCycleLengths = const [],
    this.extensionCycleLengths = const [],
    this.compressionCyclePct = const [],
    this.extensionCyclePct = const [],
    this.compressionSpeeds = const [],
    this.extensionSpeeds = const [],
    this.compressionPeakSpeeds = const [],
    this.extensionPeakSpeeds = const [],
    this.allRecords = const [],
    required this.speedBalancePoints,
    this.speedBalancePlotPoints = const [],
    required this.speedBalanceScore,
    required this.balanceSpeedRatio,
    this.speedBalanceIntercept = 0.0,
    required this.speedBiasPct,
    this.speedBalanceAvailable = true,
    this.speedMLS = 0.0,
    this.speedMHS = 0.0,
    required this.dampingPoints,
    required this.dampingPlotPoints,
    this.dampingCompEnvelopeP95 = const [],
    this.dampingCompEnvelopeMedian = const [],
    this.dampingExtEnvelopeP95 = const [],
    this.dampingExtEnvelopeMedian = const [],
    required this.dampingCompSlope,
    this.dampingCompIntercept = 0.0,
    required this.dampingCompR2,
    required this.dampingExtSlope,
    this.dampingExtIntercept = 0.0,
    required this.dampingExtR2,
    required this.dynamicBalance,
    required this.balanceTime,
    required this.bbi,
    this.forkCompCycles = const [],
    this.rearCompCycles = const [],
    this.forkRebCycles = const [],
    this.rearRebCycles = const [],
    this.forkCompCount = 0,
    this.forkExtCount = 0,
    this.shockCompCount = 0,
    this.shockExtCount = 0,
    this.travelMismatchWarning,
    this.gapCount = 0,
    this.dropoutCount = 0,
    this.maxGapMs = 0,
    this.discardedRows = 0,
    this.endStroke,
    this.harshness,
    this.packDown,
    this.cloudMetrics,
    this.cloudForkState = const [],
    this.cloudRearState = const [],
    this.pauses = const [],
    this.totalPauseSec = 0,
    this.activeDurationSec = 0,
    this.isPaused = const [],
    required this.warnings,
    this.sessionWarnings = const [],
    this.setupContext,
  });

  factory AnalysisResult.empty() {
    return AnalysisResult(
      analyzedChannel: TelemetryChannel.fork,
      channelMaxTravel: 160,
      forkMaxTravel: 160,
      wheelMaxTravel: 150,
      bottomOutCount: 0,
      dynamicSag: 0,
      maxDisplacement: 0,
      travelHistogram: {},
      forkTravelHistogram: {},
      shockTravelHistogram: {},
      travelExtPct: 0,
      travelSagPct: 0,
      travelActivePct: 0,
      travelDeepPct: 0,
      travelMedianPct: 0,
      travelPeakPct: 0,
      travelP95Pct: 0,
      shockTravelMedianPct: 0,
      shockTravelPeakPct: 0,
      shockTravelP95Pct: 0,
      compressionCycleLengths: const [],
      extensionCycleLengths: const [],
      compressionCyclePct: const [],
      extensionCyclePct: const [],
      compressionSpeeds: const [],
      extensionSpeeds: const [],
      speedBalancePoints: const [],
      speedBalanceScore: 0,
      balanceSpeedRatio: 1,
      speedBalanceIntercept: 0,
      speedBiasPct: 0,
      speedBalanceAvailable: false,
      speedMLS: 0,
      speedMHS: 0,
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
      dynamicBalance: DynamicBalanceMetrics(
        compressionScore: 0,
        reboundScore: 0,
        compressionRatio: 1,
        reboundRatio: 1,
        compLogDiff: 0,
        rebLogDiff: 0,
        compBalancedTime: 0,
        compUnbalancedTime: 0,
        rebBalancedTime: 0,
        rebUnbalancedTime: 0,
        isCompressionAvailable: false,
        isReboundAvailable: false,
        forkCompSlope: 0,
        rearCompSlope: 0,
        forkRebSlope: 0,
        rearRebSlope: 0,
        forkCompIntercept: 0,
        rearCompIntercept: 0,
        forkRebIntercept: 0,
        rearRebIntercept: 0,
        forkCompR2: 0,
        rearCompR2: 0,
        forkRebR2: 0,
        rearRebR2: 0,
      ),
      balanceTime: const BalanceTimeMetrics(0, 0, 0),
      bbi: const BbiMetrics(0, 0),
      endStroke: null,
      harshness: HarshnessMetrics(index: 0, p95: 0, p99: 0, eventCount: 0, isAvailable: false),
      packDown: PackDownMetrics(
        packDownPct: 0,
        consideredCount: 0,
        lowRecoveryCount: 0,
        avgRecovery: 0,
        isAvailable: false,
      ),
      cloudMetrics: null,
      cloudForkState: [],
      cloudRearState: [],
      pauses: const [],
      totalPauseSec: 0,
      activeDurationSec: 0,
      isPaused: const [],
      warnings: [],
      sessionWarnings: [],
      dropoutCount: 0,
      setupContext: null,
    );
  }
}
