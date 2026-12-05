import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/compression_rules.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_gates.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/models/telemetry_record.dart';

void main() {
  group('CompressionRules Tests', () {
    final defaultGates = RuleGateResult(
      rulesDisabled: false,
      channelDisabled: {TelemetryChannel.fork: false, TelemetryChannel.shock: false},
      shapeRulesAsNotes: false,
      easySession: false,
      warnings: [],
    );

    test('R7: Compression too firm (Shock)', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true),
        shock: RuleChannelInput(
          isAvailable: true,
          maxTravelPct: 70.0,
          position: PositionDistribution(
            buckets: [], sagPct: 30, medianPct: 30,
            p10Pct: 10, p90Pct: 50, p95Pct: 55,
            peakPct: 25, shoulderRatio: 0.1, tailLenPct: 30, hasSecondPeak: false,
            widthW: 15.0,
            skewS: -8.0,
          ),
        ),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: false, hasForkHsc: false, hasForkLsr: false, hasForkHsr: false,
          hasShockLsc: false, hasShockHsc: false, hasShockLsr: false, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 100, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 100, analyzerWarnings: []),
      );

      final results = CompressionRules.evaluate(input, defaultGates);
      final r7 = results.firstWhere((r) => r.ruleId == 'R7_SHOCK');

      expect(r7.severity, RuleSeverity.warning);
      expect(r7.action, RuleAction.compLess);
      expect(r7.metrics['Skewness'], '-8.0');
    });

    test('F-FR: Branch Compression (Fork less active, CSR < 1)', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 30.0,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 20, p10Pct: 5, p90Pct: 40, p95Pct: 45,
            peakPct: 15, widthW: 35, skewS: 0, shoulderRatio: 0.1, tailLenPct: 30, hasSecondPeak: false,
          ),
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 60.0,
          position: PositionDistribution(
            buckets: [], sagPct: 40, medianPct: 40, p10Pct: 5, p90Pct: 70, p95Pct: 75,
            peakPct: 35, widthW: 65, skewS: 0, shoulderRatio: 0.1, tailLenPct: 40, hasSecondPeak: false,
          ),
        ),
        combined: RuleCombinedInput(
          isCompressionAvailable: true,
          compMinR2: 0.5,
          compressionScore: 40.0,
          compressionRatio: 0.7, // Fork is slower
        ),
        setup: RuleSetupInput(
          hasForkLsc: false, hasForkHsc: false, hasForkLsr: false, hasForkHsr: false,
          hasShockLsc: false, hasShockHsc: false, hasShockLsr: false, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final results = CompressionRules.evaluate(input, defaultGates);
      final ffr = results.firstWhere((r) => r.ruleId == 'F-FR_COMP');
      expect(ffr.severity, RuleSeverity.warning);
      expect(ffr.action, RuleAction.compLess);
      expect(ffr.message, contains('compression of the Fork'));
      expect(ffr.metrics['CSR'], '0.70');
    });

    test('F-FR: Branch Rebound (Shock less active, RSR < 1)', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 60.0,
          position: PositionDistribution(
            buckets: [], sagPct: 40, medianPct: 40, p10Pct: 5, p90Pct: 70, p95Pct: 75,
            peakPct: 35, widthW: 65, skewS: 0, shoulderRatio: 0.1, tailLenPct: 40, hasSecondPeak: false,
          ),
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 30.0,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 20, p10Pct: 5, p90Pct: 40, p95Pct: 45,
            peakPct: 15, widthW: 35, skewS: 0, shoulderRatio: 0.1, tailLenPct: 30, hasSecondPeak: false,
          ),
        ),
        combined: RuleCombinedInput(
          isCompressionAvailable: true,
          compressionScore: 80.0, // Comp branch won't trigger
          isReboundAvailable: true,
          rebMinR2: 0.5,
          reboundScore: 40.0,
          reboundRatio: 0.7, // Shock is faster
        ),
        setup: RuleSetupInput(
          hasForkLsc: false, hasForkHsc: false, hasForkLsr: false, hasForkHsr: false,
          hasShockLsc: false, hasShockHsc: false, hasShockLsr: false, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final results = CompressionRules.evaluate(input, defaultGates);
      final ffr = results.firstWhere((r) => r.ruleId == 'F-FR_REB');
      expect(ffr.severity, RuleSeverity.warning);
      expect(ffr.action, RuleAction.reboundSlower);
      expect(ffr.message, contains('rebound of the Shock'));
      expect(ffr.metrics['RSR'], '0.70');
    });

    test('F-FR: Note Branch (Scores too high)', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 30.0,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 20, p10Pct: 5, p90Pct: 40, p95Pct: 45,
            peakPct: 15, widthW: 35, skewS: 0, shoulderRatio: 0.1, tailLenPct: 30, hasSecondPeak: false,
          ),
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 60.0,
          position: PositionDistribution(
            buckets: [], sagPct: 40, medianPct: 40, p10Pct: 5, p90Pct: 70, p95Pct: 75,
            peakPct: 35, widthW: 65, skewS: 0, shoulderRatio: 0.1, tailLenPct: 40, hasSecondPeak: false,
          ),
        ),
        combined: RuleCombinedInput(
          isCompressionAvailable: true,
          compressionScore: 80.0,
          isReboundAvailable: true,
          reboundScore: 80.0,
        ),
        setup: RuleSetupInput(
          hasForkLsc: false, hasForkHsc: false, hasForkLsr: false, hasForkHsr: false,
          hasShockLsc: false, hasShockHsc: false, hasShockLsr: false, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final results = CompressionRules.evaluate(input, defaultGates);
      expect(results.any((r) => r.ruleId == 'F-FR_NOTE'), isTrue);
    });

    test('F-FR: No output (Trigger false)', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 45.0,
          position: PositionDistribution(
            buckets: [], sagPct: 30, medianPct: 30, p10Pct: 5, p90Pct: 55, p95Pct: 60,
            peakPct: 25, widthW: 50, skewS: 0, shoulderRatio: 0.1, tailLenPct: 35, hasSecondPeak: false,
          ),
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 50.0,
          position: PositionDistribution(
            buckets: [], sagPct: 35, medianPct: 35, p10Pct: 5, p90Pct: 60, p95Pct: 65,
            peakPct: 30, widthW: 55, skewS: 0, shoulderRatio: 0.1, tailLenPct: 35, hasSecondPeak: false,
          ),
        ),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: false, hasForkHsc: false, hasForkLsr: false, hasForkHsr: false,
          hasShockLsc: false, hasShockHsc: false, hasShockLsr: false, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final results = CompressionRules.evaluate(input, defaultGates);
      expect(results.any((r) => r.ruleId.startsWith('F-FR')), isFalse);
    });

    test('F-FR: ShapeRulesAsNotes (G6)', () {
      final g6Gates = RuleGateResult(
        rulesDisabled: false,
        channelDisabled: {TelemetryChannel.fork: false, TelemetryChannel.shock: false},
        shapeRulesAsNotes: true,
        easySession: false,
        warnings: [],
      );

      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 30.0,
          position: PositionDistribution(
            buckets: [], sagPct: 20, medianPct: 20, p10Pct: 5, p90Pct: 40, p95Pct: 45,
            peakPct: 15, widthW: 35, skewS: 0, shoulderRatio: 0.1, tailLenPct: 30, hasSecondPeak: false,
          ),
        ),
        shock: RuleChannelInput(
          isAvailable: true,
          zoneActivePct: 60.0,
          position: PositionDistribution(
            buckets: [], sagPct: 40, medianPct: 40, p10Pct: 5, p90Pct: 70, p95Pct: 75,
            peakPct: 35, widthW: 65, skewS: 0, shoulderRatio: 0.1, tailLenPct: 40, hasSecondPeak: false,
          ),
        ),
        combined: RuleCombinedInput(
          isCompressionAvailable: true,
          compMinR2: 0.5,
          compressionScore: 40.0,
          compressionRatio: 0.7,
        ),
        setup: RuleSetupInput(
          hasForkLsc: false, hasForkHsc: false, hasForkLsr: false, hasForkHsr: false,
          hasShockLsc: false, hasShockHsc: false, hasShockLsr: false, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final results = CompressionRules.evaluate(input, g6Gates);
      final ffr = results.firstWhere((r) => r.ruleId == 'F-FR_COMP');
      expect(ffr.isNote, isTrue);
      expect(ffr.action, RuleAction.none);
      expect(ffr.severity, RuleSeverity.info);
    });
  });
}
