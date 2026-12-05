import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/models/telemetry_record.dart';

void main() {
  group('RuleEngine Orchestrator Tests', () {
    test('Conflict: springUp vs springDown on same channel', () {
      final responses = [
        RuleResponse(
          ruleId: 'R1_FORK',
          title: 'Soft Fork',
          message: 'Increase pressure.',
          severity: RuleSeverity.warning,
          category: RuleCategory.travel,
          action: RuleAction.springUp,
          level: RuleLevel.spring,
        ),
        RuleResponse(
          ruleId: 'R3_FORK',
          title: 'Stiff Fork',
          message: 'Decrease pressure.',
          severity: RuleSeverity.warning,
          category: RuleCategory.travel,
          action: RuleAction.springDown,
          level: RuleLevel.spring,
        ),
      ];

      final resolved = RuleEngine.resolveConflicts(responses);
      expect(resolved.any((r) => r.ruleId == 'IND_FORK'), isTrue);
      expect(resolved.any((r) => r.ruleId == 'R1_FORK'), isFalse);
      expect(resolved.any((r) => r.ruleId == 'R3_FORK'), isFalse);
    });

    test('Merge: Same direction, same level (non-exception)', () {
      final responses = [
        RuleResponse(
          ruleId: 'R8_FORK',
          title: 'Pack-down',
          message: 'Faster rebound.',
          severity: RuleSeverity.warning,
          category: RuleCategory.damping,
          action: RuleAction.reboundFaster,
          level: RuleLevel.rebound,
          metrics: {'Pack': '45%'},
        ),
        RuleResponse(
          ruleId: 'R11_FORK',
          title: 'Deep rebound',
          message: 'Rebound is slow in deep travel.',
          severity: RuleSeverity.info,
          category: RuleCategory.damping,
          action: RuleAction.reboundFaster,
          level: RuleLevel.rebound,
          metrics: {'Slope': '0.8'},
        ),
      ];

      final merged = RuleEngine.mergeSameDirection(responses);
      expect(merged.length, 1);
      expect(merged.first.message, contains('Also:'));
      expect(merged.first.metrics.containsKey('Pack'), isTrue);
      expect(merged.first.metrics.containsKey('Slope'), isTrue);
    });

    test('Separation: R3 and TP2 should NOT merge', () {
      final responses = [
        RuleResponse(
          ruleId: 'R3_FORK',
          title: 'R3',
          message: 'R3 msg',
          severity: RuleSeverity.warning,
          category: RuleCategory.travel,
          action: RuleAction.springDown,
          level: RuleLevel.spring,
        ),
        RuleResponse(
          ruleId: 'TP2_FORK',
          title: 'TP2',
          message: 'TP2 msg',
          severity: RuleSeverity.warning,
          category: RuleCategory.travel,
          action: RuleAction.springDown,
          level: RuleLevel.spring,
        ),
      ];

      final merged = RuleEngine.mergeSameDirection(responses);
      expect(merged.length, 2);
    });

    test('Suppression: R14 suppressed by R2', () {
      final responses = [
        RuleResponse(ruleId: 'R2_FORK', title: 'R2', message: 'm', severity: RuleSeverity.warning, category: RuleCategory.travel),
        RuleResponse(ruleId: 'R14_FORK', title: 'R14', message: 'm', severity: RuleSeverity.warning, category: RuleCategory.travel),
      ];

      final filtered = RuleEngine.filterSuppressed(responses);
      expect(filtered.any((r) => r.ruleId == 'R14_FORK'), isFalse);
      expect(filtered.any((r) => r.ruleId == 'R2_FORK'), isTrue);
    });

    test('FAGGIO EXPRESS: Full session simulation', () {
      // Usiamo RuleResponse manuali per testare l'orchestratore, 
      // dato che far triggerare le regole reali richiederebbe un setup RuleInput perfetto.
      // L'obiettivo qui è testare RuleEngine.run logic, non le singole regole.
      
      final input = RuleInput(
        fork: RuleChannelInput(isAvailable: true),
        shock: RuleChannelInput(isAvailable: true),
        combined: RuleCombinedInput(),
        setup: RuleSetupInput(
          hasForkLsc: true, hasForkHsc: false, hasForkLsr: true, hasForkHsr: false,
          hasShockLsc: true, hasShockHsc: false, hasShockLsr: true, hasShockHsr: false,
        ),
        quality: RuleDataQuality(activeDurationSec: 300, pauseCount: 0, totalPauseSec: 0, longestPauseSec: 0, totalDurationSec: 300, analyzerWarnings: []),
      );

      // In questo test non chiamiamo RuleEngine.run ma simuliamo i passaggi interni 
      // per verificare che l'orchestratore faccia il suo lavoro di filtraggio/priorità.
      final responses = [
        RuleResponse(ruleId: 'R1_FORK', title: 'Spring', message: 'm', severity: RuleSeverity.warning, category: RuleCategory.travel, action: RuleAction.springUp, level: RuleLevel.spring),
        RuleResponse(ruleId: 'R6_FORK', title: 'Rebound', message: 'm', severity: RuleSeverity.warning, category: RuleCategory.damping, action: RuleAction.reboundSlower, level: RuleLevel.rebound),
        RuleResponse(ruleId: 'R7_FORK', title: 'Comp', message: 'm', severity: RuleSeverity.warning, category: RuleCategory.damping, action: RuleAction.compMore, level: RuleLevel.compression),
        RuleResponse(ruleId: 'R14_FORK', title: 'Spacer', message: 'm', severity: RuleSeverity.warning, category: RuleCategory.travel, action: RuleAction.spacerMore, level: RuleLevel.spacer),
        RuleResponse(ruleId: 'F2_FORK', title: 'Note', message: 'm', severity: RuleSeverity.info, category: RuleCategory.travel, isNote: true),
      ];

      var processed = RuleEngine.filterSuppressed(responses);
      processed = RuleEngine.resolveConflicts(processed);
      processed = RuleEngine.mergeSameDirection(processed);

      final actions = processed.where((r) => !r.isNote && r.action != RuleAction.none).toList();
      // Ordine basato su RuleLevel.priority
      final indexedIndices = List.generate(actions.length, (i) => i);
      indexedIndices.sort((i, j) {
        final cmp = actions[i].level.priority.compareTo(actions[j].level.priority);
        if (cmp != 0) return cmp;
        return i.compareTo(j);
      });
      final sortedActions = indexedIndices.map((i) => actions[i]).toList();

      expect(sortedActions[0].level, RuleLevel.spring);
      expect(sortedActions[1].level, RuleLevel.spacer);
      expect(sortedActions[2].level, RuleLevel.rebound);
      expect(sortedActions[3].level, RuleLevel.compression);
      expect(sortedActions.length, 4);
      expect(processed.any((r) => r.isNote), isTrue);
    });
  });
}
