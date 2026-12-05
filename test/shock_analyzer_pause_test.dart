import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';

void main() {
  group('ShockAnalyzer Pause Detection', () {
    test('detects stillness pause', () {
      final analyzer = ShockAnalyzer(
        pauseMinSeconds: 2.0,
        deadBandOnForkMmS: 10.0,
        deadBandOnShockMmS: 5.0,
      );

      final records = <TelemetryRecord>[];
      int ts = 0;
      
      // 1s active (moving) - use ramp to ensure non-zero velocity
      for (int i = 0; i < 50; i++) {
        records.add(TelemetryRecord(
          timestampUs: ts,
          forkMm: i.toDouble(),
          shockMm: i.toDouble(),
          rearWheelMm: i.toDouble(),
        ));
        ts += 20000;
      }

      // 3s still
      for (int i = 0; i < 150; i++) {
        records.add(TelemetryRecord(
          timestampUs: ts,
          forkMm: 50.0,
          shockMm: 50.0,
          rearWheelMm: 50.0,
        ));
        ts += 20000;
      }

      // 1s active
      for (int i = 0; i < 50; i++) {
        records.add(TelemetryRecord(
          timestampUs: ts,
          forkMm: 50.0 + i,
          shockMm: 50.0 + i,
          rearWheelMm: 50.0 + i,
        ));
        ts += 20000;
      }

      final csv = StringBuffer("TIMESTAMP,FORK,SHOCK\n");
      for (final r in records) {
        csv.writeln("${r.timestampUs},${r.forkMm},${r.shockMm}");
      }

      final results = analyzer.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 150, maxShockTravel: 60),
      );

      final forkRes = results[TelemetryChannel.fork]!;
      expect(forkRes.pauses.length, 1);
      expect(forkRes.pauses.first.kind, PauseKind.still);
      expect(forkRes.pauses.first.durationSec, closeTo(3.0, 0.2));
      expect(forkRes.totalPauseSec, closeTo(3.0, 0.2));
    });

    test('ignores short dropout in stillness', () {
      // 20s stillness with a 100ms gap in the middle should be ONE single pause
      final analyzer = ShockAnalyzer(
        pauseMinSeconds: 5.0,
        deadBandOnForkMmS: 10.0,
        deadBandOnShockMmS: 5.0,
      );

      final csv = StringBuffer("TIMESTAMP,FORK,SHOCK\n");
      int ts = 0;
      // 10s still
      for (int i = 0; i < 500; i++) {
        csv.writeln("$ts,50,50");
        ts += 20000;
      }
      // 100ms gap (dropout)
      ts += 100000;
      // 10s still
      for (int i = 0; i < 500; i++) {
        csv.writeln("$ts,50,50");
        ts += 20000;
      }

      final results = analyzer.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 150, maxShockTravel: 60),
      );

      final forkRes = results[TelemetryChannel.fork]!;
      expect(forkRes.pauses.length, 1);
      expect(forkRes.pauses.first.durationSec, closeTo(20.1, 0.1));
      expect(forkRes.dropoutCount, 1);
    });

    test('detects long gap as split', () {
       // Still (10s), Gap (10s), Still (10s).
       // Should result in 2 pauses of 10s each because the 10s gap > pauseMinSeconds (5s).
       final analyzer = ShockAnalyzer(
        pauseMinSeconds: 5.0,
        deadBandOnForkMmS: 10.0,
        deadBandOnShockMmS: 5.0,
      );

      final csv = StringBuffer("TIMESTAMP,FORK,SHOCK\n");
      int ts = 0;
      for (int i = 0; i < 500; i++) {
        csv.writeln("$ts,50,50");
        ts += 20000;
      }
      ts += 10000000; // 10s gap
      for (int i = 0; i < 500; i++) {
        csv.writeln("$ts,50,50");
        ts += 20000;
      }

      final results = analyzer.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 150, maxShockTravel: 60),
      );

      final forkRes = results[TelemetryChannel.fork]!;
      expect(forkRes.pauses.length, 2);
      expect(forkRes.pauses[0].durationSec, closeTo(10.0, 0.2));
      expect(forkRes.pauses[1].durationSec, closeTo(10.0, 0.2));
    });

    test('respects excludePausesFromMetrics', () {
      // Create 10s of data: 3s at 20mm (moving), 5s at 100mm (still), 1s at 20mm (moving).
      final analyzer = ShockAnalyzer(
        pauseMinSeconds: 2.0,
        excludePausesFromMetrics: true,
        deadBandOnForkMmS: 10.0,
        deadBandOnShockMmS: 10.0,
      );

      final csv = StringBuffer("TIMESTAMP,FORK,SHOCK\n");
      int ts = 0;
      // 3s moving (ramp 20 to 50)
      for (int i = 0; i < 150; i++) {
        double val = 20.0 + i * 0.2; 
        csv.writeln("$ts,$val,$val");
        ts += 20000;
      }
      // 5s still at 100mm
      for (int i = 0; i < 250; i++) {
        csv.writeln("$ts,100,100");
        ts += 20000;
      }
      // 1s moving (ramp 50 to 60)
      for (int i = 0; i < 50; i++) {
        double val = 50.0 + i * 0.2;
        csv.writeln("$ts,$val,$val");
        ts += 20000;
      }

      final results = analyzer.analyzeAll(
        csv.toString(),
        BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 150, maxShockTravel: 60),
      );

      final forkRes = results[TelemetryChannel.fork]!;
      // Moving part is from 20 to 50 (avg 35) and 50 to 60 (avg 55).
      // Weighted average: (3s * 35 + 1s * 55) / 4s = (105 + 55) / 4 = 160 / 4 = 40.
      expect(forkRes.pauses.length, 1);
      expect(forkRes.dynamicSag, closeTo(40.0, 2.0));
    });
  });
}
