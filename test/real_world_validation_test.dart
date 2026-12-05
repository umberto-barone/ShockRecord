import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';

void main() {
  group('Real World Data Validation (Preta.csv)', () {
    final csvPath = 'lib/Preta.csv';
    
    test('Analyze Preta.csv and verify basic metric sanity', () {
      final file = File(csvPath);
      if (!file.existsSync()) {
        print("Preta.csv not found, skipping test.");
        return;
      }
      
      final csvData = file.readAsStringSync();
      
      // Setup from Preta.csv metadata: maxFork: 170, shock: 55, wheel: 140
      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 170,
        maxShockTravel: 55,
        wheelTravel: 140,
        lrStart: 2.9,
        lrSag: 2.64,
        lrEnd: 2.28,
      );

      final analyzer = ShockAnalyzer(
        excludePausesFromMetrics: true,
        pauseMinSeconds: 5.0,
      );

      final results = analyzer.analyzeAll(csvData, setup);
      final fork = results[TelemetryChannel.fork]!;
      final shock = results[TelemetryChannel.shock]!;

      print("--- Preta.csv Analysis Results ---");
      print("Active Duration: ${fork.activeDurationSec.toStringAsFixed(1)}s");
      print("Total Pause: ${fork.totalPauseSec.toStringAsFixed(1)}s");
      print("Fork Dynamic Sag: ${fork.dynamicSag.toStringAsFixed(1)}mm (${(fork.dynamicSag/170*100).toStringAsFixed(1)}%)");
      print("Shock Dynamic Sag: ${shock.dynamicSag.toStringAsFixed(1)}mm (Wheel) (${(shock.dynamicSag/140*100).toStringAsFixed(1)}%)");
      print("Dropouts: ${fork.dropoutCount}");

      // Verify basic sanity
      expect(fork.activeDurationSec, greaterThan(0));
      expect(fork.dynamicSag, greaterThan(0));
      expect(fork.dynamicSag, lessThan(170));
      
      // Verify warnings regarding pauses if they exist
      if (fork.hasPause) {
        expect(fork.warnings.any((w) => w.contains("pause")), isTrue);
      }
    });
  });
}
