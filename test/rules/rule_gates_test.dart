import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_gates.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/services/app_config.dart';
import 'package:shockrecord/models/telemetry_record.dart';

void main() {
  final config = AppConfig.instance;

  group('RuleGates Tests', () {
    test('SHORT Gate - Active duration too low', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true, qualityValidCompCount: 50),
        shock: RuleChannelInput(isAvailable: true, qualityValidCompCount: 50),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 10.0, // < 20s
          pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 10.0, analyzerWarnings: [],
        ),
      );

      final result = RuleGates.evaluate(input, config);
      expect(result.rulesDisabled, isTrue);
      expect(result.warnings.any((w) => w.ruleId == 'SHORT'), isTrue);
    });

    test('SHORT Gate - Not enough cycles', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true, qualityValidCompCount: 5), // < 30
        shock: RuleChannelInput(isAvailable: true, qualityValidCompCount: 5), // < 30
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

      final result = RuleGates.evaluate(input, config);
      expect(result.rulesDisabled, isTrue);
    });

    test('G2 Gate - Signal out of range (>1%) and suppression', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true, qualityOutOfRangePct: 2.0), // > 1%
        shock: RuleChannelInput(isAvailable: true, qualityOutOfRangePct: 0.0),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0,
          pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, 
          analyzerWarnings: ["Check calibration (fork): zero calibration, battery charged, two-point calibration"],
        ),
      );

      final result = RuleGates.evaluate(input, config);
      expect(result.channelDisabled[TelemetryChannel.fork], isTrue);
      expect(result.channelDisabled[TelemetryChannel.shock], isFalse);
      
      final g2 = result.warnings.firstWhere((w) => w.ruleId == 'G2_FORK');
      expect(g2.severity, RuleSeverity.critical);
      expect(g2.message, contains('zero calibration'));
      expect(g2.message, contains('battery charged'));

      // Verifica soppressione duplicato nell'input originale
      expect(input.quality.analyzerWarnings.any((w) => w.contains("Check calibration (fork)")), isFalse);
    });

    test('G5 Gate - Easy session', () {
      final input = RuleInput(
        fork: RuleChannelInput(
          isAvailable: true, 
          speed: SpeedRuleStats(
            p95CompPctS: 300.0, p95ExtPctS: 300.0, 
            p95CompMmS: 0, p95ExtMmS: 0, medianCompMmS: 0, medianExtMmS: 0, globalCr: 0
          ),
          bottomOutCount: 0,
          zoneDeepPct: 0.5,
          maxTravelPct: 70.0,
        ),
        shock: RuleChannelInput(
          isAvailable: true, 
          speed: SpeedRuleStats(
            p95CompPctS: 300.0, p95ExtPctS: 300.0,
            p95CompMmS: 0, p95ExtMmS: 0, medianCompMmS: 0, medianExtMmS: 0, globalCr: 0
          ),
          bottomOutCount: 0,
          zoneDeepPct: 0.5,
          maxTravelPct: 70.0,
        ),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 200.0,
          pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 200.0, analyzerWarnings: [],
        ),
      );

      final result = RuleGates.evaluate(input, config);
      expect(result.easySession, isTrue);
      expect(result.warnings.any((w) => w.ruleId == 'G5'), isTrue);
    });

    test('G6 Gate - Shape rules as notes', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true),
        shock: RuleChannelInput(isAvailable: true),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0, // < 120s
          pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0,
          totalDurationSec: 100.0, analyzerWarnings: [],
        ),
      );

      final result = RuleGates.evaluate(input, config);
      expect(result.shapeRulesAsNotes, isTrue);
      expect(result.warnings.any((w) => w.ruleId == 'G6'), isTrue);
    });

    test('PAUSE Gate - Warning for many pauses', () {
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true),
        shock: RuleChannelInput(isAvailable: true),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: true, hasForkLsr: true, hasForkHsr: true,
          hasShockLsc: true, hasShockHsc: true, hasShockLsr: true, hasShockHsr: true,
        ),
        quality: RuleDataQuality(
          activeDurationSec: 100.0,
          pauseCount: 10, // > 6
          totalPauseSec: 50.0,
          longestPauseSec: 10.0,
          totalDurationSec: 150.0,
          analyzerWarnings: [],
        ),
      );

      final result = RuleGates.evaluate(input, config);
      final pauseWarn = result.warnings.firstWhere((w) => w.ruleId == 'PAUSE');
      expect(pauseWarn.severity, RuleSeverity.warning);
      expect(pauseWarn.message, contains('High pause time'));
    });
  });
}
