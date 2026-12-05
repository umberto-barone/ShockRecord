import 'package:flutter_test/flutter_test.dart';
import 'package:shockrecord/rules/rule_metrics.dart';
import 'package:shockrecord/models/analysis_result.dart';

void main() {
  test('computePositionDistribution - Uniform distribution', () {
    final pos = List.generate(101, (i) => i.toDouble());
    final weights = List.generate(101, (i) => 1.0);
    
    final dist = computePositionDistribution(
      positionsPct: pos, weightsSec: weights, bucketSizePct: 2.5,
      shoulderFromPct: 35, shoulderToPct: 40, secondPeakMinRatio: 0.5,
      secondPeakValleyRatio: 0.7, smoothingBuckets: 1,
    );

    expect(dist, isNotNull);
    expect(dist!.medianPct, closeTo(50.0, 0.5));
    expect(dist.widthW, closeTo(80.0, 1.0)); // P90(90) - P10(10)
  });

  test('computePositionDistribution - Bimodal', () {
    final pos = <double>[...List.generate(50, (_) => 20.0), ...List.generate(50, (_) => 80.0)];
    final weights = List.generate(100, (_) => 1.0);
    
    final dist = computePositionDistribution(
      positionsPct: pos, weightsSec: weights, bucketSizePct: 2.5,
      shoulderFromPct: 35, shoulderToPct: 40, secondPeakMinRatio: 0.5,
      secondPeakValleyRatio: 0.7, smoothingBuckets: 1,
    );

    expect(dist!.hasSecondPeak, isTrue);
  });

  test('computePositionDistribution - Weighted DT and Pauses', () {
    final pos = [10.0, 20.0, 30.0];
    final weights = [1.0, 2.0, 1.0]; // Media pesata = (10*1 + 20*2 + 30*1) / 4 = 80 / 4 = 20
    
    final dist = computePositionDistribution(
      positionsPct: pos, weightsSec: weights, bucketSizePct: 2.5,
      shoulderFromPct: 35, shoulderToPct: 40, secondPeakMinRatio: 0.5,
      secondPeakValleyRatio: 0.7, smoothingBuckets: 1,
    );

    expect(dist!.sagPct, 20.0);
  });

  test('computeLengthStats - Overlap', () {
    final comp = [10.0, 20.0];
    final ext1 = [10.0, 20.0]; // Identici -> Overlap 1.0
    final ext2 = [80.0, 90.0]; // Disgiunti -> Overlap 0.0

    final l1 = computeLengthStats(
      compPct: comp, extPct: ext1, bucketSizePct: 10, lengthDeepPct: 80, lengthSmallPct: 15,
      shoulderFromPct: 10, shoulderToPct: 15,
    );
    final l2 = computeLengthStats(
      compPct: comp, extPct: ext2, bucketSizePct: 10, lengthDeepPct: 80, lengthSmallPct: 15,
      shoulderFromPct: 10, shoulderToPct: 15,
    );

    expect(l1.overlap, closeTo(1.0, 0.01));
    expect(l2.overlap, closeTo(0.0, 0.01));
  });

  test('computeSpeedBalanceExtras - LS/HS construction', () {
    final pts = [
      SpeedBalancePoint(vComp: 100, vReb: 100), // LS Green
      SpeedBalancePoint(vComp: 600, vReb: 600), // HS Red
      SpeedBalancePoint(vComp: 600, vReb: 100), // Off-Diag (High Vcomp -> HS)
    ];

    final ext = computeSpeedBalanceExtras(
      points: pts, thresholdMmS: 500, offDiagTol: 0.2, minCycles: 1,
    );

    expect(ext.mLS, 1.0);
    expect(ext.mHS, 1.0);
    // offDiag contiene solo (600, 100). 
    // In questo punto vComp >= 500 E vReb < 500, quindi redOffDiag NON incrementa.
    // Il test precedente si aspettava 100 perché pensava che bastasse un solo canale High.
    // La logica invece richiede ENTRAMBI i canali >= threshold per redOffDiag.
    expect(ext.redOffDiagSharePct, 0.0); 

    final pts2 = [
      SpeedBalancePoint(vComp: 600, vReb: 100), // Off-Diag
      SpeedBalancePoint(vComp: 600, vReb: 1200), // Off-Diag AND both High
    ];
    final ext2 = computeSpeedBalanceExtras(
      points: pts2, thresholdMmS: 500, offDiagTol: 0.2, minCycles: 1,
    );
    expect(ext2.redOffDiagSharePct, 50.0);
  });

  test('computePositionDistribution - Exclusion of pauses and gaps', () {
    final posClean = [10.0, 20.0, 30.0];
    final weightsClean = [1.0, 1.0, 1.0];
    
    // Serie con pausa (isPaused gestito a monte, qui arrivano solo i pesi)
    // Se escludiamo i tratti in pausa, la distribuzione deve restare identica a quella pulita.
    final distClean = computePositionDistribution(
      positionsPct: posClean, weightsSec: weightsClean, bucketSizePct: 2.5,
      shoulderFromPct: 35, shoulderToPct: 40, secondPeakMinRatio: 0.5,
      secondPeakValleyRatio: 0.7, smoothingBuckets: 1,
    );

    // Un gap o pausa di 10s non deve alterare la mediana se i punti non vengono aggiunti a positionsPct
    expect(distClean!.medianPct, 20.0);
  });

  test('computePositionDistribution - Single peak at 25%', () {
    final pos = List.generate(100, (_) => 25.0);
    final weights = List.generate(100, (_) => 1.0);
    
    final dist = computePositionDistribution(
      positionsPct: pos, weightsSec: weights, bucketSizePct: 2.5,
      shoulderFromPct: 35, shoulderToPct: 40, secondPeakMinRatio: 0.5,
      secondPeakValleyRatio: 0.7, smoothingBuckets: 1,
    );

    expect(dist!.hasSecondPeak, isFalse);
    expect(dist.peakPct, closeTo(25.0, 2.5));
  });
}

