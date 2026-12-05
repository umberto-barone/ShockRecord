import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';

void main() {
  group('ShockAnalyzer Pause Metrics Integration', () {
    
    test('Dynamic Sag with excludePausesFromMetrics (20s active @40%, 20s still @25%)', () {
      final double maxTravel = 100.0;
      
      final csv = StringBuffer("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm\n");
      int ts = 0;
      
      // 20s active (1000 samples) at ~40mm sag. 
      // Use a slow sine wave to ensure velocity is detected by 5-point central diff.
      for (int i = 0; i < 1000; i++) {
        double val = 40.0 + 5.0 * sin(i * 0.2); 
        csv.writeln("$ts,$val,$val");
        ts += 20000;
      }
      
      // 20s still (1000 samples) at 25mm
      for (int i = 0; i < 1000; i++) {
        csv.writeln("$ts,25.0,25.0");
        ts += 20000;
      }

      // Test with EXCLUDE active
      final analyzerEx = ShockAnalyzer(
        pauseMinSeconds: 5.0,
        excludePausesFromMetrics: true,
        deadBandOnForkMmS: 2.0, // Low threshold to be sure
        deadBandOnShockMmS: 2.0,
      );
      final resEx = analyzerEx.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: maxTravel, wheelTravel: maxTravel, maxShockTravel: maxTravel),
      );
      
      // With exclude active, dynamic sag should ignore the 20s at 25mm.
      // Average of 40 + 5*sin(x) is 40.
      expect(resEx[TelemetryChannel.fork]!.dynamicSag, closeTo(40.0, 2.0));

      // Test with EXCLUDE inactive
      final analyzerInc = ShockAnalyzer(
        pauseMinSeconds: 5.0,
        excludePausesFromMetrics: false,
      );
      final resInc = analyzerInc.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: maxTravel, wheelTravel: maxTravel, maxShockTravel: maxTravel),
      );
      
      // With exclude inactive, it's a weighted average between 40mm and 25mm (approx 32.5).
      expect(resInc[TelemetryChannel.fork]!.dynamicSag, closeTo(32.5, 2.0));
    });

    test('Travel Zones - Regression without pauses', () {
      final double maxTravel = 100.0;
      final csv = StringBuffer("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm\n");
      int ts = 0;
      
      // 10s of movement (no pauses)
      for (int i = 0; i < 500; i++) {
        double val = 10.0 + 2.0 * sin(i * 0.2);
        csv.writeln("$ts,$val,$val");
        ts += 20000;
      }

      final analyzer = ShockAnalyzer(
        excludePausesFromMetrics: true,
        deadBandOnForkMmS: 0.1, // Very sensitive
      );
      final res = analyzer.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: maxTravel, wheelTravel: maxTravel, maxShockTravel: maxTravel),
      );

      final forkRes = res[TelemetryChannel.fork]!;
      // Values between 8 and 12 are all < 15% of 100mm.
      expect(forkRes.travelExtPct, closeTo(100.0, 1.0));
      expect(forkRes.travelSagPct, 0.0);
    });

    test('CloudMetrics total sum and states length', () {
      final double maxTravel = 100.0;
      final csv = StringBuffer("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm\n");
      int ts = 0;
      
      // 5s active, 5s still, 5s active
      for (int i = 0; i < 750; i++) {
        double val = 20.0;
        if (i < 250 || i > 500) {
           val += 5.0 * sin(i * 0.2); // Moving
        }
        csv.writeln("$ts,$val,$val");
        ts += 20000;
      }

      final analyzer = ShockAnalyzer(excludePausesFromMetrics: true);
      final res = analyzer.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: maxTravel, wheelTravel: maxTravel, maxShockTravel: maxTravel),
      );

      final forkRes = res[TelemetryChannel.fork]!;
      final cloud = forkRes.cloudMetrics;
      
      if (cloud != null) {
        final sum = cloud.bothOn + cloud.forkOnly + cloud.shockOnly + cloud.bothOff;
        expect(sum, closeTo(1.0, 0.001));
      }
      
      expect(forkRes.cloudForkState.length, 750);
      expect(forkRes.cloudRearState.length, 750);
    });
  });
}
