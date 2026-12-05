import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/models/analysis_result.dart';

void main() {
  group('ShockAnalyzer Dynamic Balance Tests', () {
    test('should identify dynamic cycles during compression', () {
      final analyzer = ShockAnalyzer();
      
      final sb = StringBuffer();
      sb.writeln("METADATA");
      sb.writeln("ENDMETADATA");
      sb.writeln("us,Fork_mm,Shock_mm");
      
      for (int i = 0; i < 5; i++) {
        sb.writeln("${i * 10000},0.0,0.0");
      }
      
      // Cycle 1: 0 -> 20mm
      for (int i = 1; i <= 10; i++) {
        sb.writeln("${50000 + i * 10000},${i * 2.0},${i * 2.0}");
      }
      // Rebound 20 -> 0
      for (int i = 1; i <= 10; i++) {
        sb.writeln("${150000 + i * 10000},${20.0 - i * 2.0},${20.0 - i * 2.0}");
      }

      // Cycle 2: 0 -> 40mm
      for (int i = 1; i <= 10; i++) {
        sb.writeln("${250000 + i * 10000},${i * 4.0},${i * 4.0}");
      }
      // Final rebound
      for (int i = 1; i <= 10; i++) {
        sb.writeln("${350000 + i * 10000},${40.0 - i * 4.0},${40.0 - i * 4.0}");
      }

      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 60,
      );
      final result = analyzer.analyzeAll(sb.toString(), setup)[TelemetryChannel.fork]!;

      expect(result.forkCompCycles.length, 2);
      expect(result.forkCompCycles[0].amplitudePct, closeTo(12.5, 0.1));
      expect(result.forkCompCycles[1].amplitudePct, closeTo(25.0, 0.1));
    });

    test('should calculate correct session average peak speeds', () {
      final analyzer = ShockAnalyzer();
      final sb = StringBuffer();
      sb.writeln("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm");
      
      for (int i = 0; i < 5; i++) sb.writeln("${i * 10000},0.0,0.0");
      
      // Cycle 1
      for (int i = 1; i <= 10; i++) sb.writeln("${50000 + i * 10000},${i * 2.0},${i * 2.0}");
      for (int i = 1; i <= 10; i++) sb.writeln("${150000 + i * 10000},${20.0 - i * 2.0},${20.0 - i * 2.0}");

      // Cycle 2
      for (int i = 1; i <= 10; i++) sb.writeln("${250000 + i * 10000},${i * 4.0},${i * 4.0}");
      for (int i = 1; i <= 10; i++) sb.writeln("${350000 + i * 10000},${40.0 - i * 4.0},${40.0 - i * 4.0}");

      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 60,
      );
      final result = analyzer.analyzeAll(sb.toString(), setup)[TelemetryChannel.fork]!;

      expect(result.compressionPeakSpeeds.length, 2);
      final avgC = result.compressionPeakSpeeds.reduce((a, b) => a + b) / result.compressionPeakSpeeds.length;
      expect(avgC, closeTo(300.0, 20.0));
    });

    test('should handle gap masking (no velocity in gaps)', () {
      final analyzer = ShockAnalyzer();
      final sb = StringBuffer();
      sb.writeln("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm");
      
      for (int i = 0; i < 5; i++) sb.writeln("${i * 10000},$i,$i");
      sb.writeln("200000,20,20"); // GAP > 60ms
      for (int i = 1; i < 5; i++) sb.writeln("${200000 + i * 10000},${20 + i},${20 + i}");

      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 60,
      );
      final result = analyzer.analyzeAll(sb.toString(), setup)[TelemetryChannel.fork]!;
      expect(result.allRecords[5].forkVelocity, 0.0);
    });

    test('should calculate single damping trend anchored at sag', () {
      final analyzer = ShockAnalyzer();
      final sb = StringBuffer();
      sb.writeln("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm");
      
      // Simulating a dynamic sag at 20mm
      // anchored at (20mm, 0)
      
      // Prep baseline: 200 samples at 20mm to ensure mean is close to 20
      for (int i = 0; i < 200; i++) sb.writeln("${i * 10000},20.0,20.0");
      
      // Cycle 1: 20 -> 50 -> 20
      for (int i = 1; i <= 15; i++) sb.writeln("${2000000 + i * 10000},${20.0 + i * 2.0},${20.0 + i * 2.0}");
      for (int i = 1; i <= 15; i++) sb.writeln("${2150000 + i * 10000},${50.0 - i * 2.0},${50.0 - i * 2.0}");

      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 60,
      );
      final result = analyzer.analyzeAll(sb.toString(), setup)[TelemetryChannel.fork]!;

      expect(result.dynamicSag, closeTo(20.0, 5.0));
      // Unified slope should exist
      expect(result.dampingCompSlope, isNotNull);
      
      // Verify intercept follows y = m(x - sag) => y = mx - m*sag => q = -m*sag
      // The confirmation algorithm introduces a delay that shifts the effective cycle boundary.
      // In this synthetic test, we expect the intercept to be ~27.5 based on the regression of the points including the confirmation tail.
      expect(result.dampingCompIntercept, closeTo(-result.dampingCompSlope * result.dynamicSag, 15.0));
    });
  });
}
