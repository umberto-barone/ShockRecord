import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/services/app_config.dart';

void main() {
  group('End-to-End Balance Validation', () {
    test('Verify CSR, RSR and Balanced Time with synthetic CSV data', () {
      final analyzer = ShockAnalyzer(
        aMinForkMm: 0.001,
        aMinShockMm: 0.001,
        cycleLengthThresholdPct: 0.1,
        balanceCycleThreshold: 0.2, 
        minCyclesForBalance: 5,
      );
      final sb = StringBuffer();
      sb.writeln("METADATA");
      sb.writeln("ENDMETADATA");
      sb.writeln("us,Fork_mm,Shock_mm");

      const double forkMax = 160.0;
      const double wheelMax = 150.0; 
      const double shockMax = 60.0; 
      const int dtUs = 5000;
      const double lr = wheelMax / shockMax;

      int currentTimeUs = 0;

      // Generiamo 20 cicli lunghi per stabilizzare il calcolo della velocità (5-point)
      for (int c = 1; c <= 20; c++) {
        double ampPct = 20.0 + (c * 1.0); 
        
        // Compressione (1.0s) - Molto lunga per avere campioni puliti al centro
        for (int i = 0; i <= 200; i++) {
          double t = i / 200.0;
          double forkMm = (ampPct * forkMax / 100.0) * t;
          double wheelMm = (ampPct * 1.2 * wheelMax / 100.0) * t; // 1.2x slope
          double shockMm = wheelMm / lr;
          sb.writeln("$currentTimeUs,$forkMm,$shockMm");
          currentTimeUs += dtUs;
        }
        // Ritorno (1.0s)
        for (int i = 200; i >= 0; i--) {
          double t = i / 200.0;
          double forkMm = (ampPct * forkMax / 100.0) * t;
          double wheelMm = (ampPct * 0.8 * wheelMax / 100.0) * t; // 0.8x slope
          double shockMm = wheelMm / lr;
          sb.writeln("$currentTimeUs,$forkMm,$shockMm");
          currentTimeUs += dtUs;
        }
        // Pausa
        for(int i=0; i<20; i++) {
          sb.writeln("$currentTimeUs,0.0,0.0");
          currentTimeUs += dtUs;
        }
      }

      final context = BikeSetupAnalysisContext(
        maxForkTravel: forkMax,
        wheelTravel: wheelMax,
        maxShockTravel: shockMax,
      );

      final resultsMap = analyzer.analyzeAll(sb.toString(), context);
      final result = resultsMap[TelemetryChannel.combined]!;
      final db = result.dynamicBalance;
      
      final rearRes = resultsMap[TelemetryChannel.shock]!;
      print("--- Rear Channel Debug ---");
      print("Rear Cycles Count: ${rearRes.compressionPeakSpeeds.length}");
      if (rearRes.compressionCyclePct.isNotEmpty) {
        double avgAmp = rearRes.compressionCyclePct.reduce((a, b) => a + b) / rearRes.compressionCyclePct.length;
        print("Avg Amplitude Pct: ${avgAmp.toStringAsFixed(2)}%");
      }
      print("Rear Comp Slope (Result): ${db.rearCompSlope}");
      
      print("Top 10 RearCompCycles:");
      final rearCycles = result.rearCompCycles;
      for (int i = 0; i < (rearCycles.length > 10 ? 10 : rearCycles.length); i++) {
        print(" Cycle $i: AmpPct=${rearCycles[i].amplitudePct.toStringAsFixed(2)}, VelPctS=${rearCycles[i].velocityPctS.toStringAsFixed(2)}");
      }

      print("--- Analysis Results ---");
      print("Fork Comp Slope: ${db.forkCompSlope}");
      print("Rear Comp Slope: ${db.rearCompSlope}");
      print("CSR: ${db.compressionRatio}");
      print("RSR: ${db.reboundRatio}");
      print("Balanced Time (Instant): ${result.balanceTime.balancedComp}");

      // Con 1.2 e 0.8, ci aspettiamo valori vicini
      expect(db.compressionRatio, closeTo(1.2, 0.15));
      expect(db.reboundRatio, closeTo(0.8, 0.15));
      expect(result.balanceTime.balancedComp, greaterThan(0));
    });

    test('Verify Low R2 Warning', () {
      final analyzer = ShockAnalyzer(
        minCyclesForBalance: 5,
        balanceWeakR2Ratio: 0.95, // Impostiamo una soglia alta per triggerare il warning con rumore
      );
      final sb = StringBuffer();
      sb.writeln("METADATA\nENDMETADATA\nus,Fork_mm,Shock_mm");

      final Random rand = Random(42);
      int currentTimeUs = 0;
      for (int c = 0; c < 10; c++) {
        // Cicli con molto rumore casuale
        for (int i = 0; i < 50; i++) {
          double fork = (i * 2.0) + (rand.nextDouble() * 20.0);
          double shock = (i * 2.0) + (rand.nextDouble() * 20.0);
          sb.writeln("$currentTimeUs,$fork,$shock");
          currentTimeUs += 5000;
        }
        for (int i = 50; i > 0; i--) {
          double fork = (i * 2.0) + (rand.nextDouble() * 20.0);
          double shock = (i * 2.0) + (rand.nextDouble() * 20.0);
          sb.writeln("$currentTimeUs,$fork,$shock");
          currentTimeUs += 5000;
        }
      }

      final context = BikeSetupAnalysisContext(
        maxForkTravel: 160,
        wheelTravel: 150,
        maxShockTravel: 60,
      );
      final resultsMap = analyzer.analyzeAll(sb.toString(), context);
      final result = resultsMap[TelemetryChannel.combined]!;

      print("Warnings: ${result.warnings}");
      expect(result.warnings.any((w) => w.contains("accuracy") || w.contains("accuratezza")), isTrue);
    });
  });
}
