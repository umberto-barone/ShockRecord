import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';
import 'package:shockrecord/rules/rule_engine.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/services/app_config.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/bike_setup.dart';

void main() {
  group('FAGGIO EXPRESS - Real Telemetry E2E Validation', () {
    final csvPath = 'lib/Preta.csv';

    test('Run RuleEngine on Preta.csv and verify structured output', () {
      final file = File(csvPath);
      if (!file.existsSync()) {
        print("Preta.csv not found, skipping E2E test.");
        return;
      }

      final csvData = file.readAsStringSync();

      // Bike Setup based on Preta.csv metadata
      final setupContext = BikeSetupAnalysisContext(
        maxForkTravel: 170.0,
        maxShockTravel: 55.0,
        wheelTravel: 140.0,
        lrStart: 2.9,
        lrSag: 2.64,
        lrEnd: 2.28,
      );

      final analyzer = ShockAnalyzer(
        excludePausesFromMetrics: true,
        pauseMinSeconds: 5.0,
      );

      // 1. Execute Analysis
      final results = analyzer.analyzeAll(csvData, setupContext);
      
      // 2. Prepare Rule Engine Input
      final bikeSetup = BikeSetup(
        bikeSetupName: "Preta E2E Real",
        forkName: "Fox 38",
        maxForkTravel: 170.0,
        shockName: "Fox DHX",
        maxShockTravel: 55.0,
        wheelTravel: 140.0,
        lrStart: 2.9,
        lrSag: 2.64,
        lrEnd: 2.28,
        // Mock adjustments availability as per metadata "N.A." logic
        forkLsc: "Available",
        forkHsc: null,
        forkLsr: "Available",
        forkHsr: null,
        shockLsc: "Available",
        shockHsc: null,
        shockLsr: "Available",
        shockHsr: null,
      );

      final config = AppConfig.instance;
      final ruleInput = RuleInput.fromAnalysis(results, bikeSetup, config);

      // 3. Execute Rule Engine
      final ruleResult = RuleEngine.run(ruleInput);

      print("--- FAGGIO EXPRESS E2E Results ---");
      print("Warnings found: ${ruleResult.warnings.length}");
      for (var w in ruleResult.warnings) {
        print(" [WARNING] ${w.title}: ${w.message}");
      }

      print("Actions suggested: ${ruleResult.actions.length}");
      for (var a in ruleResult.actions) {
        print(" [ACTION] ${a.title} (${a.ruleId})");
        print("  Priority Level: ${a.level}");
        print("  Message: ${a.message}");
        if (a.feelKey != null) print("  Feel: ${a.feelKey}");
      }

      print("Notes: ${ruleResult.notes.length}");
      for (var n in ruleResult.notes) {
        print(" [NOTE] ${n.title}");
      }

      // 4. Validation
      expect(ruleResult, isNotNull);
      
      // Data quality checks
      expect(ruleInput.quality.activeDurationSec, greaterThan(60)); // Preta is ~3min active
      
      // Check if limit applied
      expect(ruleResult.actions.length, lessThanOrEqualTo(AppConfig.ruleMaxActions));

      // Verify advice formatting
      for (var a in ruleResult.actions) {
        expect(a.message, contains("Change one thing at a time"));
        expect(a.message, contains("Proceed with caution"));
      }
      
      // Verify notes conversion if overflow happened (Optional check based on run)
      if (ruleResult.notes.any((n) => n.title.contains("Other finding"))) {
        print("Verified: Overflow actions were converted to Notes.");
      }
    });
  });
}
