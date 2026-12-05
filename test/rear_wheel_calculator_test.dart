import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';
import 'package:shockrecord/utils/rear_wheel_calculator.dart';

void main() {
  group('RearWheelCalculator Physics Tests', () {
    test('Piecewise Quadratic Integration - Linear LR check', () {
      // Setup con LR costante (Start=Sag=End=3.0)
      // W(s) = integral(3.0) = 3.0 * s
      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 50,
        lrStart: 3.0,
        lrSag: 3.0,
        lrEnd: 3.0,
      );

      final List<TelemetryRecord> records = [
        TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 10, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 20000, forkMm: 0, shockMm: 25, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 30000, forkMm: 0, shockMm: 50, rearWheelMm: 0),
      ];

      final result = RearWheelCalculator.process(records, setup);

      expect(result.records[0].rearWheelMm, closeTo(0.0, 0.01));
      expect(result.records[1].rearWheelMm, closeTo(30.0, 0.01));
      expect(result.records[3].rearWheelMm, closeTo(150.0, 0.01));
      expect(result.calculatedRearWheelTravelMm, closeTo(150.0, 0.01));
    });

    test('Central Difference Velocity Calculation', () {
      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 50,
        lrStart: 2.0,
        lrSag: 2.0,
        lrEnd: 2.0,
      );

      // t in secondi: 0, 0.01, 0.02, 0.03, 0.04
      // W in mm (shock * 2): 0, 2, 6, 12, 20
      // v[2] = (W[4] - W[0]) / (t[4] - t[0]) = (20 - 0) / (0.04 - 0) = 20 / 0.04 = 500 mm/s
      final List<TelemetryRecord> records = [
        TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 1, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 20000, forkMm: 0, shockMm: 3, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 30000, forkMm: 0, shockMm: 6, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 40000, forkMm: 0, shockMm: 10, rearWheelMm: 0),
      ];

      final result = RearWheelCalculator.process(records, setup);

      expect(result.records[2].rearWheelVelocity, closeTo(500.0, 0.01));
      expect(result.records[0].rearWheelVelocity, 0.0);
      expect(result.records[4].rearWheelVelocity, 0.0);
    });

    test('Gap Handling - Velocity becomes NaN (0.0) if dt > 60ms', () {
      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 50,
        lrStart: 2.0,
        lrSag: 2.0,
        lrEnd: 2.0,
      );

      final List<TelemetryRecord> records = [
        TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 1, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 20000, forkMm: 0, shockMm: 3, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 90000, forkMm: 0, shockMm: 6, rearWheelMm: 0),
        TelemetryRecord(timestampUs: 100000, forkMm: 0, shockMm: 10, rearWheelMm: 0),
      ];

      final result = RearWheelCalculator.process(records, setup);

      expect(result.records[2].rearWheelVelocity, 0.0);
      expect(result.gapCount, 1);
    });

    test('Travel Mismatch Warning (> 2%)', () {
      final setup = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 50,
        lrStart: 3.0,
        lrSag: 3.0,
        lrEnd: 4.0,
      );

      final List<TelemetryRecord> records = [TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 0, rearWheelMm: 0)];
      final result = RearWheelCalculator.process(records, setup);

      expect(result.travelMismatchWarning, isNotNull);
      expect(result.travelMismatchWarning, contains("differs by more than 2"));
    });
   group('Piecewise Leverage Ratio Detailed Tests', () {
      test('Quadratic integration between Sag and End', () {
         // sMax = 50, s30 = 15
         // lrStart = 3.0, lrSag = 2.0, lrEnd = 1.0
         // Tratto 2 (15 to 50): lr(s) = lrSag + slope * (s - s30)
         // slope = (1.0 - 2.0) / (50 - 15) = -1.0 / 35
         // W(s) = W(s30) + integral from s30 to s of (lrSag + slope*(x-s30)) dx
         // W(s) = W(s30) + lrSag*(s-s30) + (slope/2)*(s-s30)^2
         final setup = BikeSetupAnalysisContext(
            maxForkTravel: 160,
            wheelTravel: 150, // not matching exactly for test purpose
            maxShockTravel: 50,
            lrStart: 3.0,
            lrSag: 2.0,
            lrEnd: 1.0,
         );

         final List<TelemetryRecord> records = [
            TelemetryRecord(timestampUs: 0, forkMm: 0, shockMm: 15, rearWheelMm: 0),
            TelemetryRecord(timestampUs: 10000, forkMm: 0, shockMm: 50, rearWheelMm: 0),
         ];

         final result = RearWheelCalculator.process(records, setup);
         
         // W(s30) = lrStart*s30 + ((lrSag-lrStart)/(2*s30))*s30^2 
         //        = 3.0*15 + (-1.0/30)*225 = 45 - 7.5 = 37.5
         expect(result.records[0].rearWheelMm, closeTo(37.5, 0.01));
         
         // W(50) = 37.5 + 2.0*(35) + (-1.0/70)*(35^2)
         //       = 37.5 + 70 - (1225/70) = 37.5 + 70 - 17.5 = 90.0
         expect(result.records[1].rearWheelMm, closeTo(90.0, 0.01));
         expect(result.calculatedRearWheelTravelMm, closeTo(90.0, 0.01));
      });
    });
  });
}
