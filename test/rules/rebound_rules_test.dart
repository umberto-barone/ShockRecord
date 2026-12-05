import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_gates.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/rules/rebound_rules.dart';
import 'package:shockrecord/models/telemetry_record.dart';

void main() {
  group('ReboundRules Tests', () {
    final defaultGates = RuleGateResult(
      rulesDisabled: false,
      channelDisabled: {TelemetryChannel.fork: false, TelemetryChannel.shock: false},
      shapeRulesAsNotes: false,
      easySession: false,
      warnings: [],
    );

    test('R8 - Slow Rebound with HSR register choice', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          speedBalanceRatio: 0.7, // < 1.0 * (1 - 0.25)
          speed: SpeedRuleStats(
            p95CompMmS: 0, p95CompPctS: 0, p95ExtMmS: 0, p95ExtPctS: 0, 
            medianCompMmS: 0, medianExtMmS: 0, globalCr: 1.2, // > 1.0
          ),
          speedBalanceExtras: SpeedBalanceExtras(
            mLS: 1.0, // Inside diag
            mHS: 0.6, // Outside diag
            redOffDiagSharePct: 80.0, // >= 75%
          ),
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final results = ReboundRules.evaluate(input, defaultGates);
      final r8 = results.firstWhere((r) => r.ruleId.contains('R8'));
      expect(r8.action, RuleAction.reboundFaster);
      expect(r8.message, contains('Adjust the HSR'));
    });

    test('R8 - Slow Rebound with LSR register choice', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          speedBalanceRatio: 0.7,
          speed: SpeedRuleStats(
            p95CompMmS: 0, p95CompPctS: 0, p95ExtMmS: 0, p95ExtPctS: 0, 
            medianCompMmS: 0, medianExtMmS: 0, globalCr: 1.2,
          ),
          speedBalanceExtras: SpeedBalanceExtras(
            mLS: 0.7, // Outside diag
            mHS: 0.75, // Outside diag
            redOffDiagSharePct: 20.0, // < 75%
          ),
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final results = ReboundRules.evaluate(input, defaultGates);
      final r8 = results.firstWhere((r) => r.ruleId.contains('R8'));
      expect(r8.message, contains('Adjust the LSR'));
    });

    test('R8 - Opposing directions (No advice)', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          speedBalanceRatio: 0.7,
          speed: SpeedRuleStats(
            p95CompMmS: 0, p95CompPctS: 0, p95ExtMmS: 0, p95ExtPctS: 0, 
            medianCompMmS: 0, medianExtMmS: 0, globalCr: 1.2,
          ),
          speedBalanceExtras: SpeedBalanceExtras(
            mLS: 0.6, // Too slow
            mHS: 1.4, // Too fast
            redOffDiagSharePct: 40.0,
          ),
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final results = ReboundRules.evaluate(input, defaultGates);
      final r8 = results.firstWhere((r) => r.ruleId.contains('R8'));
      expect(r8.action, RuleAction.none);
      expect(r8.message, contains('inconsistent rebound behavior'));
    });

    test('R9 - Fast Rebound', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true,
          speedBalanceRatio: 1.3, // > 1.0 * (1 + 0.25)
          speed: SpeedRuleStats(
            p95CompMmS: 0, p95CompPctS: 0, p95ExtMmS: 0, p95ExtPctS: 0, 
            medianCompMmS: 0, medianExtMmS: 0, globalCr: 0.8, // < 1.0
          ),
        ),
        shock: RuleChannelInput(isAvailable: false),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final results = ReboundRules.evaluate(input, defaultGates);
      final r9 = results.firstWhere((r) => r.ruleId.contains('R9'));
      expect(r9.action, RuleAction.reboundSlower);
      expect(r9.message, contains('rebound on the Fork seems too fast'));
    });

    test('RB - Rear Rebound Balance', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true),
        shock: RuleChannelInput(
          isAvailable: true,
          packDownPct: 50.0, // > 40
        ),
        combined: RuleCombinedInput(
          rebMedianRatioShockOverFork: 0.7, // < 0.8
          reboundScore: 50.0, // < 60
        ),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final results = ReboundRules.evaluate(input, defaultGates);
      final rb = results.firstWhere((r) => r.ruleId.contains('RB'));
      expect(rb.action, RuleAction.reboundFaster);
    });
  });
}
