import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/info_notes.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_gates.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/models/telemetry_record.dart';

void main() {
  group('InfoNotes Tests', () {
    late RuleGateResult gates;

    setUp(() {
      gates = RuleGateResult(
        rulesDisabled: false,
        easySession: false,
        shapeRulesAsNotes: false,
        channelDisabled: {TelemetryChannel.fork: false, TelemetryChannel.shock: false},
        warnings: [],
      );
    });

    test('F2: Shape shoulder/peak logic', () {
      final ch = RuleChannelInput(
        isAvailable: true,
        position: PositionDistribution(
          buckets: [],
          p10Pct: 10, p90Pct: 80, p95Pct: 85, medianPct: 25, peakPct: 20, sagPct: 20,
          widthW: 40, skewS: 0,
          shoulderRatio: 0.15, // Sharp (< 0.20)
          hasSecondPeak: false, tailLenPct: 20,
        ),
      );
      final input = RuleInput(
        fork: ch,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final notes = InfoNotes.evaluate(input, gates);
      final f2 = notes.firstWhere((n) => n.ruleId == 'F2_FORK');
      expect(f2.message, contains('drops sharply'));

      // Case 2: 0.20 - 0.275 (tends to sharp)
      final ch2 = RuleChannelInput(
        isAvailable: true,
        position: PositionDistribution(
          buckets: [],
          p10Pct: 10, p90Pct: 80, p95Pct: 85, medianPct: 25, peakPct: 20, sagPct: 20,
          widthW: 40, skewS: 0,
          shoulderRatio: 0.25,
          hasSecondPeak: false, tailLenPct: 20,
        ),
      );
      final input2 = RuleInput(
        fork: ch2,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );
      final notes2 = InfoNotes.evaluate(input2, gates);
      expect(notes2.firstWhere((n) => n.ruleId == 'F2_FORK').message, contains('tends to sharp'));

      // Case 3: 0.275 - 0.35 (tends to gradual)
      final ch3 = RuleChannelInput(
        isAvailable: true,
        position: PositionDistribution(
          buckets: [],
          p10Pct: 10, p90Pct: 80, p95Pct: 85, medianPct: 25, peakPct: 20, sagPct: 20,
          widthW: 40, skewS: 0,
          shoulderRatio: 0.30,
          hasSecondPeak: false, tailLenPct: 20,
        ),
      );
      final input3 = RuleInput(
        fork: ch3,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );
      final notes3 = InfoNotes.evaluate(input3, gates);
      expect(notes3.firstWhere((n) => n.ruleId == 'F2_FORK').message, contains('tends to gradual'));
    });

    test('PK: Peak outside sag window', () {
      final ch = RuleChannelInput(
        isAvailable: true,
        position: PositionDistribution(
          buckets: [],
          p10Pct: 10, p90Pct: 80, p95Pct: 85, medianPct: 25, peakPct: 5, // Too low (sag min is 10 for fork)
          sagPct: 20, widthW: 40, skewS: 0,
          shoulderRatio: 0.5, hasSecondPeak: false, tailLenPct: 20,
        ),
      );
      final input = RuleInput(
        fork: ch,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final notes = InfoNotes.evaluate(input, gates);
      expect(notes.any((n) => n.ruleId == 'PK_FORK'), isTrue);
    });

    test('R10 & R13: Speed P95 warnings', () {
      final ch = RuleChannelInput(
        isAvailable: true,
        speed: SpeedRuleStats(
          p95ExtMmS: 1000, // < 1500 (rebP95RefMmS)
          p95ExtPctS: 100,
          p95CompMmS: 1500, // < 2000 (compP95RefMmS)
          p95CompPctS: 150,
          medianCompMmS: 500,
          medianExtMmS: 400,
          globalCr: 0.8,
          compLsMedianPctPerS: 100,
        ),
      );
      final input = RuleInput(
        fork: ch,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final notes = InfoNotes.evaluate(input, gates);
      expect(notes.any((n) => n.ruleId == 'R10_FORK'), isTrue);
      expect(notes.any((n) => n.ruleId == 'R13_FORK'), isTrue);
    });

    test('TA: Travel Exploitation new logic', () {
      // Scenario A: Active 15, Sag 25 (Active <= Sag) -> Trigger TA
      final chA = RuleChannelInput(
        isAvailable: true,
        zoneActivePct: 15.0,
        zoneSagPct: 25.0,
        maxTravelPct: 60.0,
      );
      final inputA = RuleInput(
        fork: chA,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );
      final notesA = InfoNotes.evaluate(inputA, gates);
      final taA = notesA.firstWhere((n) => n.ruleId == 'TA_FORK');
      expect(taA.message, contains('The suspension makes little use of the active zone.'));
      expect(taA.message, contains('Travel is under-exploited.'));

      // Scenario B: Active 30, Sag 25 (Active > Sag) -> No TA
      final chB = RuleChannelInput(
        isAvailable: true,
        zoneActivePct: 30.0,
        zoneSagPct: 25.0,
        maxTravelPct: 60.0,
      );
      final inputB = RuleInput(
        fork: chB,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );
      final notesB = InfoNotes.evaluate(inputB, gates);
      expect(notesB.any((n) => n.ruleId == 'TA_FORK'), isFalse);
    });

    test('N1-N3: Damping dominant zone', () {
      final ch = RuleChannelInput(
        isAvailable: true,
        zoneDeepPct: 10,
        dampingZoneShares: DampingZoneShares(
          sagQuota: 20, midQuota: 30, deepQuota: 50, dominantZone: 'DEEP',
        ),
      );
      final input = RuleInput(
        fork: ch,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );

      final notes = InfoNotes.evaluate(input, gates);
      expect(notes.any((n) => n.ruleId == 'N_DEEP_FORK'), isTrue);

      // Should hide N3 if deep zone usage is very low
      final chLowDeep = RuleChannelInput(
        isAvailable: true,
        zoneDeepPct: 2,
        dampingZoneShares: DampingZoneShares(
          sagQuota: 20, midQuota: 30, deepQuota: 50, dominantZone: 'DEEP',
        ),
      );
      final input2 = RuleInput(
        fork: chLowDeep,
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 200, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 200, analyzerWarnings: []),
      );
      final notes2 = InfoNotes.evaluate(input2, gates);
      expect(notes2.any((n) => n.ruleId == 'N_DEEP_FORK'), isFalse);
    });
  });
}

extension RuleInputExtension on RuleInput {
  RuleInput copyWith({RuleChannelInput? fork}) {
    return RuleInput(
      fork: fork ?? this.fork,
      shock: this.shock,
      combined: this.combined,
      setup: this.setup,
      quality: this.quality,
    );
  }
}
