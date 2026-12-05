import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/models/analysis_result.dart';

void main() {
  group('ShockAnalyzer Threshold Fusion Logic', () {
    test('should coalesce two bottom-out events within 80ms', () {
      final analyzer = ShockAnalyzer(bottomOutMinGapMs: 80);
      
      final List<TelemetryRecord> records = [];
      
      // Event 1: Start at 95% (152/160)
      records.add(TelemetryRecord(timestampUs: 0, forkMm: 152.0, shockMm: 0, rearWheelMm: 0)); // 95%
      records.add(TelemetryRecord(timestampUs: 10000, forkMm: 155.0, shockMm: 0, rearWheelMm: 0)); // 96.8%
      records.add(TelemetryRecord(timestampUs: 20000, forkMm: 148.0, shockMm: 0, rearWheelMm: 0)); // 92.5% (Exit is 93%)

      // Gap of 40ms
      records.add(TelemetryRecord(timestampUs: 30000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));
      records.add(TelemetryRecord(timestampUs: 40000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));
      records.add(TelemetryRecord(timestampUs: 50000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));
      records.add(TelemetryRecord(timestampUs: 60000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));

      // Event 2: Start at 95%
      records.add(TelemetryRecord(timestampUs: 70000, forkMm: 152.0, shockMm: 0, rearWheelMm: 0)); // Re-entry
      records.add(TelemetryRecord(timestampUs: 80000, forkMm: 158.5, shockMm: 0, rearWheelMm: 0)); // > 99% (Full)
      records.add(TelemetryRecord(timestampUs: 90000, forkMm: 148.0, shockMm: 0, rearWheelMm: 0)); // Exit

      final sb = StringBuffer();
      sb.writeln("us,Fork_mm,Shock_mm");
      for (var r in records) {
        sb.writeln("${r.timestampUs},${r.forkMm},${r.shockMm}");
      }

      final results = analyzer.analyzeAll(sb.toString(), BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 160, maxShockTravel: 65));
      final forkRes = results[TelemetryChannel.fork]!;
      
      // Both events should be fused into 1
      expect(forkRes.bottomOutCount, 1);
      expect(forkRes.fullBottomOutCount, 1); // Second part reached full
    });

    test('should NOT coalesce events separated by more than 80ms', () {
      final analyzer = ShockAnalyzer(bottomOutMinGapMs: 80);
      
      final List<TelemetryRecord> records = [];
      
      // Event 1
      records.add(TelemetryRecord(timestampUs: 0, forkMm: 155.0, shockMm: 0, rearWheelMm: 0)); 
      records.add(TelemetryRecord(timestampUs: 10000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));

      // Gap of 100ms
      for(int i=2; i<=11; i++) {
        records.add(TelemetryRecord(timestampUs: i * 10000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));
      }

      // Event 2
      records.add(TelemetryRecord(timestampUs: 120000, forkMm: 155.0, shockMm: 0, rearWheelMm: 0));
      records.add(TelemetryRecord(timestampUs: 130000, forkMm: 140.0, shockMm: 0, rearWheelMm: 0));

      final sb = StringBuffer();
      sb.writeln("us,Fork_mm,Shock_mm");
      for (var r in records) {
        sb.writeln("${r.timestampUs},${r.forkMm},${r.shockMm}");
      }

      final results = analyzer.analyzeAll(sb.toString(), BikeSetupAnalysisContext(maxForkTravel: 160, wheelTravel: 160, maxShockTravel: 65));
      final forkRes = results[TelemetryChannel.fork]!;
      
      expect(forkRes.bottomOutCount, 2);
    });
  });
}
