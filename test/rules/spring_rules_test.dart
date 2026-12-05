import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_gates.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/rules/spring_rules.dart';
import 'package:shockrecord/models/telemetry_record.dart';

extension RuleSetupInputX on RuleSetupInput {
  static RuleSetupInput allTrue() => RuleSetupInput(
        hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
        hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
      );
}

extension RuleDataQualityX on RuleDataQuality {
  static RuleDataQuality perfect() => RuleDataQuality(
        activeDurationSec: 100.0,
        pauseCount: 0,
        totalPauseSec: 0,
        longestPauseSec: 0,
        totalDurationSec: 100.0,
        analyzerWarnings: [],
      );
}

void main() {
  group('SpringRules Tests', () {
    final defaultGates = RuleGateResult(
      rulesDisabled: false,
      channelDisabled: {TelemetryChannel.fork: false, TelemetryChannel.shock: false},
      shapeRulesAsNotes: false,
      easySession: false,
      warnings: [],
    );

    test('R1 - FAGGIO EXPRESS scenario (Fork NO, Shock YES)', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 75.7, 
          bottomOutCount: 0,
          zoneActivePct: 19.0,
          zoneSagPct: 24.0,
          sagActivePct: 24.0,
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 75.0, 
          bottomOutCount: 0,
          zoneActivePct: 3.0, 
          zoneSagPct: 23.0,
          sagActivePct: 23.0,
        ),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0,
          pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final results = SpringRules.evaluate(input, defaultGates);
      expect(results.any((r) => r.ruleId == 'R1_FORK'), isFalse);
      
      final r1Shock = results.firstWhere((r) => r.ruleId == 'R1_SHOCK');
      expect(r1Shock.action, RuleAction.springDown);
      expect(r1Shock.severity, RuleSeverity.warning);
    });

    test('R1 - New Active vs Sag logic', () {
      // Scenario A: Active 30%, Sag 45% (Active <= Sag) -> Warning + Action
      final inputA = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 60.0, // < 75%
          zoneActivePct: 30.0,
          zoneSagPct: 45.0,
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );

      final resA = SpringRules.evaluate(inputA, defaultGates);
      final r1A = resA.firstWhere((r) => r.ruleId == 'R1_FORK');
      expect(r1A.severity, RuleSeverity.warning);
      expect(r1A.action, RuleAction.springDown);

      // Scenario B: Active 40%, Sag 35% (Active > Sag) -> Info + None
      final inputB = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 60.0,
          zoneActivePct: 40.0,
          zoneSagPct: 35.0,
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );

      final resB = SpringRules.evaluate(inputB, defaultGates);
      final r1B = resB.firstWhere((r) => r.ruleId == 'R1_FORK');
      expect(r1B.severity, RuleSeverity.info);
      expect(r1B.action, RuleAction.none);

      // Scenario C: Active 35%, Sag 35% (Active <= Sag) -> Warning + Action
      final inputC = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 60.0,
          zoneActivePct: 35.0,
          zoneSagPct: 35.0,
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );

      final resC = SpringRules.evaluate(inputC, defaultGates);
      final r1C = resC.firstWhere((r) => r.ruleId == 'R1_FORK');
      expect(r1C.severity, RuleSeverity.warning);
      expect(r1C.action, RuleAction.springDown);
    });

    test('R14 - Add Spacers new logic', () {
      // Bottom-out (1), Deep Time low (0.5%), Active (20%) <= Sag (25%) -> Trigger R14
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          bottomOutCount: 1,
          zoneDeepPct: 0.5,
          zoneActivePct: 20.0,
          zoneSagPct: 25.0,
          maxTravelPct: 92.0,
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );

      final results = SpringRules.evaluate(input, defaultGates);
      expect(results.any((r) => r.ruleId == 'R14_FORK'), isTrue);
    });

    test('R2 - Setup too soft', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 92.0, 
          endStrokeExposurePct: 1.5, 
          zoneDeepPct: 6.0, 
          bottomOutCount: 1,
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );

      final results = SpringRules.evaluate(input, defaultGates);
      final r2Fork = results.firstWhere((r) => r.ruleId == 'R2_FORK');
      expect(r2Fork.action, RuleAction.springUp);
      expect(r2Fork.severity, RuleSeverity.warning);
    });

    test('R5 Peak vs Median fallback', () {
      final input1 = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 40, p10Pct: 0, p90Pct: 0, p95Pct: 0, 
            peakPct: 30, widthW: 0, skewS: 0, shoulderRatio: 0, tailLenPct: 0, hasSecondPeak: false
          ),
          sagActivePct: 25.0,
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 40, p10Pct: 0, p90Pct: 0, p95Pct: 0, 
            peakPct: 20, widthW: 0, skewS: 0, shoulderRatio: 0, tailLenPct: 0, hasSecondPeak: false
          ),
          sagActivePct: 25.0,
        ),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );
      final res1 = SpringRules.evaluate(input1, defaultGates);
      final r5_1 = res1.firstWhere((r) => r.ruleId == 'R5');
      expect(r5_1.metrics!['Fork Peak'], '30.0%');
      expect(r5_1.metrics!['Gap'], '10.0%');

      final input2 = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 45, p10Pct: 0, p90Pct: 0, p95Pct: 0, 
            peakPct: 30, widthW: 0, skewS: 0, shoulderRatio: 0, tailLenPct: 0, 
            hasSecondPeak: true, secondPeakPct: 60
          ),
          sagActivePct: 25.0,
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 40, p10Pct: 0, p90Pct: 0, p95Pct: 0, 
            peakPct: 30, widthW: 0, skewS: 0, shoulderRatio: 0, tailLenPct: 0, hasSecondPeak: false
          ),
          sagActivePct: 25.0,
        ),
        combined: RuleCombinedInput(),
        setup: RuleSetupInputX.allTrue(),
        quality: RuleDataQualityX.perfect(),
      );
      final res2 = SpringRules.evaluate(input2, defaultGates);
      final r5_2 = res2.firstWhere((r) => r.ruleId == 'R5');
      expect(r5_2.metrics!['Fork Median'], '45.0%');
      expect(r5_2.metrics!['Gap'], '5.0%');
    });
  });

  group('computePositionDistribution Tests', () {
    test('Dual peak detection in Sag/Active zones', () {
      final data = List<double>.filled(40, 0.0);
      data[11] = 0.5; 
      data[24] = 0.3; 
      data[18] = 0.1;

      final dist = computePositionDistribution(
        positionsPct: binsToData(data, 2.5),
        weightsSec: List<double>.filled(data.length * 10, 0.1),
        bucketSizePct: 2.5,
        shoulderFromPct: 30.0,
        shoulderToPct: 45.0,
        secondPeakMinRatio: 0.5,
        secondPeakValleyRatio: 0.7,
      );
      
      expect(dist?.hasSecondPeak, isTrue);
      expect(dist?.peakPct, closeTo(28.75, 0.1));
      expect(dist?.secondPeakPct, closeTo(61.25, 0.1));
    });

    test('Second peak outside active zones (Deep)', () {
      final data = List<double>.filled(40, 0.0);
      data[11] = 0.5; 
      data[37] = 0.3; 
      data[25] = 0.1; 
      
      final dist = computePositionDistribution(
        positionsPct: binsToData(data, 2.5),
        weightsSec: List<double>.filled(data.length * 10, 0.1),
        bucketSizePct: 2.5,
        shoulderFromPct: 30.0,
        shoulderToPct: 45.0,
        secondPeakMinRatio: 0.5,
        secondPeakValleyRatio: 0.7,
      );
      
      expect(dist?.hasSecondPeak, isFalse);
      expect(dist?.secondPeakPct, isNull);
    });

    test('Second peak outside active zones (Extension)', () {
      final data = List<double>.filled(40, 0.0);
      data[11] = 0.5; 
      data[2] = 0.3;  
      data[6] = 0.1;  
      
      final dist = computePositionDistribution(
        positionsPct: binsToData(data, 2.5),
        weightsSec: List<double>.filled(data.length * 10, 0.1),
        bucketSizePct: 2.5,
        shoulderFromPct: 30.0,
        shoulderToPct: 45.0,
        secondPeakMinRatio: 0.5,
        secondPeakValleyRatio: 0.7,
      );
      
      expect(dist?.hasSecondPeak, isFalse);
    });

    test('Flat peak (plateau)', () {
      final data = List<double>.filled(40, 0.0);
      data[11] = 0.5;
      data[20] = 0.3;
      data[21] = 0.3; 
      data[15] = 0.1; 
      
      final dist = computePositionDistribution(
        positionsPct: binsToData(data, 2.5),
        weightsSec: List<double>.filled(data.length * 10, 0.1),
        bucketSizePct: 2.5,
        shoulderFromPct: 30.0,
        shoulderToPct: 45.0,
        secondPeakMinRatio: 0.5,
        secondPeakValleyRatio: 0.7,
      );
      
      expect(dist?.hasSecondPeak, isTrue);
      expect(dist?.secondPeakPct, closeTo(51.25, 1.3));
    });
  });
}

List<double> binsToData(List<double> bins, double size) {
  final data = <double>[];
  for (int i = 0; i < bins.length; i++) {
    int count = (bins[i] * 100).toInt();
    if (count == 0 && bins[i] > 0) count = 1;
    for (int j = 0; j < count; j++) {
      data.add((i + 0.5) * size);
    }
  }
  return data;
}
