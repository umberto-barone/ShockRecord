import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/services/app_config.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';

void main() {
  test('RuleInput.fromAnalysis with empty results should not throw and have nulls', () {
    final results = <TelemetryChannel, AnalysisResult>{
      TelemetryChannel.fork: AnalysisResult.empty(),
      TelemetryChannel.shock: AnalysisResult.empty(),
    };

    final setup = BikeSetup(
      bikeSetupName: "Test", forkName: "Fork", maxForkTravel: 160,
      shockName: "Shock", maxShockTravel: 60, wheelTravel: 150,
    );

    final input = RuleInput.fromAnalysis(results, setup, AppConfig.instance);

    expect(input.fork.isAvailable, isFalse);
    expect(input.shock.isAvailable, isFalse);
    expect(input.fork.sagActivePct, isNull);
    expect(input.combined.compressionScore, 0); 
    expect(input.combined.travelCompare, isNull);
  });

  test('RuleInput with partial data', () {
    final records = [
      TelemetryRecord(timestampUs: 0, forkMm: 20, shockMm: 10, rearWheelMm: 25),
      TelemetryRecord(timestampUs: 10000, forkMm: 25, shockMm: 12, rearWheelMm: 30),
    ];
    
    final res = AnalysisResult(
      analyzedChannel: TelemetryChannel.fork, channelMaxTravel: 160, forkMaxTravel: 160, wheelMaxTravel: 150,
      bottomOutCount: 1, dynamicSag: 32, maxDisplacement: 140, travelHistogram: {},
      speedBalancePoints: [], speedBalanceScore: 80, balanceSpeedRatio: 1.1, speedBiasPct: 5,
      dampingPoints: [], dampingPlotPoints: [], dampingCompSlope: 0.5, dampingCompR2: 0.9,
      dampingExtSlope: -0.4, dampingExtR2: 0.85, allRecords: records, isPaused: [false, false],
      dynamicBalance: AnalysisResult.empty().dynamicBalance, balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi, warnings: [],
    );

    final results = {TelemetryChannel.fork: res};
    final setup = BikeSetup(bikeSetupName: "T", forkName: "F", maxForkTravel: 160, shockName: "S", maxShockTravel: 60, wheelTravel: 150);
    final input = RuleInput.fromAnalysis(results, setup, AppConfig.instance);
    
    expect(input.fork.isAvailable, isTrue);
    expect(input.fork.sagActivePct, 20.0);
    expect(input.fork.maxTravelMm, 140);
    expect(input.fork.position, isNotNull);
  });

  test('Rear position distribution uses shock domain (shockMm)', () {
    final records = [
      TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 20, rearWheelMm: 60),
      TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 20, rearWheelMm: 60),
    ];

    final res = AnalysisResult(
      analyzedChannel: TelemetryChannel.shock, channelMaxTravel: 65, forkMaxTravel: 170, wheelMaxTravel: 150,
      bottomOutCount: 0, dynamicSag: 45, maxDisplacement: 120, travelHistogram: {},
      speedBalancePoints: [], speedBalanceScore: 0, balanceSpeedRatio: 1, speedBiasPct: 0,
      dampingPoints: [], dampingPlotPoints: [], dampingCompSlope: 0, dampingCompR2: 0,
      dampingExtSlope: 0, dampingExtR2: 0, allRecords: records,
      dynamicBalance: AnalysisResult.empty().dynamicBalance, balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi, warnings: [],
      shockSagDiagnosticPct: 30.0, // Aggiunto per soddisfare l'aspettativa del test
      setupContext: BikeSetupAnalysisContext(maxForkTravel: 170, wheelTravel: 150, maxShockTravel: 65),
    );

    final results = {TelemetryChannel.shock: res};
    final setup = BikeSetup(bikeSetupName: "T", forkName: "F", maxForkTravel: 170, shockName: "S", maxShockTravel: 65, wheelTravel: 150);
    final input = RuleInput.fromAnalysis(results, setup, AppConfig.instance);

    expect(input.shock.isAvailable, isTrue);
    // 20mm su 65mm di shock travel = ~30.769%
    expect(input.shock.position!.sagPct, closeTo(30.769, 0.1));
    // sagActivePct dovrebbe riflettere lo shock domain se configurato correttamente
    // In RuleChannelInput.fromAnalysis: res.shockSagDiagnosticPct viene usato se maxShockTravel > 0
    // AnalysisResult.shockSagDiagnosticPct calcola (dynamicSag / wheelMaxTravel * 100) convertito poi in shock domain se setupContext presente.
  });

  test('LS Comp Median is null if cycles < minCyclesPerSpeedBand', () {
    final res = AnalysisResult(
      analyzedChannel: TelemetryChannel.fork, channelMaxTravel: 160, forkMaxTravel: 160, wheelMaxTravel: 150,
      bottomOutCount: 0, dynamicSag: 0, maxDisplacement: 0, travelHistogram: {},
      speedBalancePoints: [], speedBalanceScore: 0, balanceSpeedRatio: 1, speedBiasPct: 0,
      dampingPoints: [], dampingPlotPoints: [], dampingCompSlope: 0, dampingCompR2: 0,
      dampingExtSlope: 0, dampingExtR2: 0,
      compressionPeakSpeeds: [50, 60, 70], // Solo 3 cicli LS
      extensionPeakSpeeds: [50, 60, 70],
      allRecords: [
        TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 0, rearWheelMm: 0),
      ],
      dynamicBalance: AnalysisResult.empty().dynamicBalance, balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi, warnings: [],
    );

    final input = RuleChannelInput.fromAnalysis(res, AppConfig.instance);
    expect(input.speed?.compLsMedianPctPerS, isNull);
  });

  test('LengthStats uses compressionCyclePct', () {
    final res = AnalysisResult(
      analyzedChannel: TelemetryChannel.shock,
      channelMaxTravel: 60, // Shock travel
      forkMaxTravel: 160,
      wheelMaxTravel: 150,
      bottomOutCount: 0,
      dynamicSag: 15,
      maxDisplacement: 50,
      travelHistogram: {},
      compressionCyclePct: [20.0, 40.0],
      extensionCyclePct: [20.0, 40.0],
      compressionCycleLengths: [100.0, 150.0], // Mm su ruota (wheel)
      speedBalancePoints: [],
      speedBalanceScore: 0,
      balanceSpeedRatio: 1,
      speedBiasPct: 0,
      dampingPoints: [],
      dampingPlotPoints: [],
      dampingCompSlope: 0,
      dampingCompR2: 0,
      dampingExtSlope: 0,
      dampingExtR2: 0,
      allRecords: [
        TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 0, rearWheelMm: 0),
      ],
      dynamicBalance: AnalysisResult.empty().dynamicBalance,
      balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi,
      warnings: [],
    );

    final input = RuleChannelInput.fromAnalysis(res, AppConfig.instance);
    
    // Con lengthDeepPct = 70 (AppConfig default), nessuna è deep.
    // 20 e 40 sono small (se lengthSmallPct > 40).
    expect(input.lengths!.deepSharePct, 0.0);
    expect(input.lengths!.symmetry, 1.0); // median(20,40) / median(20,40)
  });

  test('AnalyzedCycle lengthPct for Shock vs Fork', () {
    final records = [
      TelemetryRecord(timestampUs: 0, forkMm: 20, shockMm: 10, rearWheelMm: 25),
      TelemetryRecord(timestampUs: 100000, forkMm: 70, shockMm: 30, rearWheelMm: 75),
    ];
    
    // Fork: amplitude = 50, max = 160 -> amplitudePct = 31.25. lengthPct should be same.
    // Shock: amplitude (wheel) = 50, maxWheel = 150 -> amplitudePct = 33.33.
    //       length (shock) = 20, maxShock = 65 -> lengthPct = 30.77.

    final setup = BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 150, maxShockTravel: 65);
    
    final resFork = AnalysisResult(
      analyzedChannel: TelemetryChannel.fork, channelMaxTravel: 160, forkMaxTravel: 160, wheelMaxTravel: 150,
      bottomOutCount: 0, dynamicSag: 0, maxDisplacement: 0, travelHistogram: {},
      compressionCyclePct: [31.25], // lengthPct
      allRecords: records,
      dynamicBalance: AnalysisResult.empty().dynamicBalance, balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi, warnings: [], speedBalancePoints: [], speedBalanceScore: 0, balanceSpeedRatio: 1, speedBiasPct: 0, dampingPoints: [], dampingPlotPoints: [], dampingCompSlope: 0, dampingCompR2: 0, dampingExtSlope: 0, dampingExtR2: 0,
    );

    final resShock = AnalysisResult(
      analyzedChannel: TelemetryChannel.shock, channelMaxTravel: 150, forkMaxTravel: 160, wheelMaxTravel: 150,
      bottomOutCount: 0, dynamicSag: 0, maxDisplacement: 0, travelHistogram: {},
      compressionCyclePct: [30.77], // lengthPct (shock domain)
      allRecords: records,
      setupContext: setup,
      dynamicBalance: AnalysisResult.empty().dynamicBalance, balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi, warnings: [], speedBalancePoints: [], speedBalanceScore: 0, balanceSpeedRatio: 1, speedBiasPct: 0, dampingPoints: [], dampingPlotPoints: [], dampingCompSlope: 0, dampingCompR2: 0, dampingExtSlope: 0, dampingExtR2: 0,
    );

    final inFork = RuleChannelInput.fromAnalysis(resFork, AppConfig.instance);
    final inShock = RuleChannelInput.fromAnalysis(resShock, AppConfig.instance);

    expect(inFork.lengths!.medianCompPct, closeTo(31.25, 0.01));
    expect(inShock.lengths!.medianCompPct, closeTo(30.77, 0.01));
  });

  test('RuleDataQuality totalDuration and pausePct calculations', () {
    // active = 80, still = 10, gap = 10 -> total = 100, pausePct(still) = 10%
    final res = AnalysisResult(
      analyzedChannel: TelemetryChannel.fork, channelMaxTravel: 160, forkMaxTravel: 160, wheelMaxTravel: 150,
      bottomOutCount: 0, dynamicSag: 0, maxDisplacement: 0, travelHistogram: {},
      allRecords: [
        TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 0, rearWheelMm: 0),
      ],
      activeDurationSec: 80,
      totalPauseSec: 20, // still (10) + gap (10)
      pauses: [
        PauseInterval(startIdx: 0, endIdx: 0, startTimeUs: 0, endTimeUs: 10000000, kind: PauseKind.still),
        PauseInterval(startIdx: 0, endIdx: 0, startTimeUs: 0, endTimeUs: 10000000, kind: PauseKind.gap),
      ],
      dynamicBalance: AnalysisResult.empty().dynamicBalance, balanceTime: AnalysisResult.empty().balanceTime,
      bbi: AnalysisResult.empty().bbi, warnings: [], speedBalancePoints: [], speedBalanceScore: 0, balanceSpeedRatio: 1, speedBiasPct: 0, dampingPoints: [], dampingPlotPoints: [], dampingCompSlope: 0, dampingCompR2: 0, dampingExtSlope: 0, dampingExtR2: 0,
    );

    final quality = RuleDataQuality.fromAnalysis(res);
    expect(quality.totalDurationSec, 100.0);
    expect(quality.totalPauseSec, 10.0); // Solo still
    
    final pausePct = quality.totalDurationSec > 0 ? (quality.totalPauseSec / quality.totalDurationSec * 100) : 0;
    expect(pausePct, 10.0);
  });
}

