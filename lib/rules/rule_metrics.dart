/// SCOPO: Definire metriche specifiche utilizzate esclusivamente all'interno delle regole.
/// COSA FA: Calcola distribuzioni di posizione, rapporti di velocità e altri indicatori statistici necessari per la diagnosi del setup.
/// COLLEGATO A: SpringRules, ReboundRules, CompressionRules.
import 'dart:math' as math;
import '../models/analysis_result.dart';
import '../utils/stats_utils.dart';

/// Contenitore per la distribuzione della posizione.
class PositionDistribution {
  final List<double> buckets;
  final double sagPct;
  final double medianPct;
  final double p10Pct;
  final double p90Pct;
  final double p95Pct;
  final double peakPct;
  final double widthW;
  final double skewS;
  final double shoulderRatio;
  final double tailLenPct;
  final double? secondPeakPct;
  final bool hasSecondPeak;

  PositionDistribution({
    required this.buckets,
    required this.sagPct,
    required this.medianPct,
    required this.p10Pct,
    required this.p90Pct,
    required this.p95Pct,
    required this.peakPct,
    required this.widthW,
    required this.skewS,
    required this.shoulderRatio,
    required this.tailLenPct,
    this.secondPeakPct,
    required this.hasSecondPeak,
  });
}

/// Calcola la distribuzione della posizione pesata sul tempo.
PositionDistribution? computePositionDistribution({
  required List<double> positionsPct,
  required List<double> weightsSec,
  required double bucketSizePct,
  required double shoulderFromPct,
  required double shoulderToPct,
  required double secondPeakMinRatio,
  required double secondPeakValleyRatio,
  int smoothingBuckets = 1,
}) {
  if (positionsPct.isEmpty || weightsSec.isEmpty || positionsPct.length != weightsSec.length) return null;

  double totalWeight = 0;
  for (final w in weightsSec) {
    totalWeight += w;
  }
  if (totalWeight <= 0) return null;

  // 1. Istogramma (Quota di tempo)
  final int numBuckets = (100.0 / bucketSizePct).ceil();
  final List<double> buckets = List.filled(numBuckets, 0.0);
  
  double weightedSum = 0;
  for (int i = 0; i < positionsPct.length; i++) {
    final p = positionsPct[i];
    final w = weightsSec[i];
    weightedSum += p * w;

    int idx = (p / bucketSizePct).floor();
    if (idx >= numBuckets) idx = numBuckets - 1;
    if (idx < 0) idx = 0;
    buckets[idx] += w;
  }
  
  if (totalWeight > 0) {
    for (int i = 0; i < numBuckets; i++) {
      buckets[i] /= totalWeight;
    }
  }

  final double sagPct = weightedSum / totalWeight;

  // 2. Percentili pesati con interpolazione lineare
  final List<_WeightedPoint> points = [];
  final int len = math.min(positionsPct.length, weightsSec.length);
  for (int i = 0; i < len; i++) {
    points.add(_WeightedPoint(positionsPct[i], weightsSec[i]));
  }
  points.sort((a, b) => a.val.compareTo(b.val));

  double getWeightedPercentile(double p) {
    if (points.isEmpty) return 0;
    double cumWeight = 0;
    final List<double> c = [];
    for (int i = 0; i < points.length; i++) {
      cumWeight += points[i].weight;
      c.add((cumWeight - points[i].weight / 2.0) / totalWeight);
    }

    if (p <= c.first) return points.first.val;
    if (p >= c.last) return points.last.val;

    for (int i = 0; i < points.length - 1; i++) {
      if (p >= c[i] && p < c[i + 1]) {
        double t = (p - c[i]) / (c[i + 1] - c[i]);
        return points[i].val + t * (points[i + 1].val - points[i].val);
      }
    }
    return points.last.val;
  }

  final double medianPct = getWeightedPercentile(0.5);
  final double p10Pct = getWeightedPercentile(0.1);
  final double p90Pct = getWeightedPercentile(0.9);
  final double p95Pct = getWeightedPercentile(0.95);

  // 3. Analisi Picchi
  List<double> smoothed = List.from(buckets);
  if (smoothingBuckets > 1) {
    for (int i = 0; i < numBuckets; i++) {
      double sum = 0;
      int count = 0;
      for (int j = i - smoothingBuckets + 1; j <= i + smoothingBuckets - 1; j++) {
         if (j >= 0 && j < numBuckets) {
           sum += buckets[j];
           count++;
         }
      }
      smoothed[i] = sum / count;
    }
  }

  int mainPeakIdx = 0;
  double mainPeakVal = -1;
  for (int i = 0; i < numBuckets; i++) {
    if (smoothed[i] > mainPeakVal) {
      mainPeakVal = smoothed[i];
      mainPeakIdx = i;
    }
  }
  final double peakPct = (mainPeakIdx + 0.5) * bucketSizePct;

  // Spalla
  double shoulderSum = 0;
  int shoulderCount = 0;
  for (int i = 0; i < numBuckets; i++) {
    double bStart = i * bucketSizePct;
    double bEnd = (i + 1) * bucketSizePct;
    if (bStart >= shoulderFromPct && bEnd <= shoulderToPct) {
      shoulderSum += buckets[i];
      shoulderCount++;
    }
  }
  final double shoulderRatio = (shoulderCount > 0 && mainPeakVal > 0) 
      ? (shoulderSum / shoulderCount) / mainPeakVal 
      : 0;

  // Secondo picco
  double? secondPeakVal;
  int? secondPeakIdx;
  
  for (int i = 0; i < numBuckets; i++) {
    if (i == mainPeakIdx) continue;
    
    // Massimo locale (gestendo i bordi e plateau)
    final double current = smoothed[i];
    final double prev = i > 0 ? smoothed[i - 1] : -1.0;
    final double next = i < numBuckets - 1 ? smoothed[i + 1] : -1.0;

    if (current >= prev && current > next) {
      // Candidato valido per altezza
      if (current >= mainPeakVal * secondPeakMinRatio) {
        // Cerca valle tra i e mainPeakIdx
        int start = math.min(i, mainPeakIdx);
        int end = math.max(i, mainPeakIdx);
        double minValley = double.infinity;
        for (int v = start; v <= end; v++) {
          if (smoothed[v] < minValley) minValley = smoothed[v];
        }
        
        if (minValley <= current * secondPeakValleyRatio) {
          // Filtro per zona: Sag o Active [kTravelZoneExtPct, kTravelZoneDeepPct]
          // Usiamo le costanti globali per garantire coerenza con il resto dell'analisi
          final double posPct = (i + 0.5) * bucketSizePct;
          
          if (posPct >= kTravelZoneExtPct && posPct <= kTravelZoneDeepPct) {
            if (secondPeakVal == null || current > secondPeakVal!) {
              secondPeakVal = current;
              secondPeakIdx = i;
            }
          }
        }
      }
    }
  }

  final double? secondPeakPct = secondPeakIdx != null ? (secondPeakIdx! + 0.5) * bucketSizePct : null;
  final bool hasSecondPeak = secondPeakPct != null;

  return PositionDistribution(
    buckets: buckets,
    sagPct: sagPct,
    medianPct: medianPct,
    p10Pct: p10Pct,
    p90Pct: p90Pct,
    p95Pct: p95Pct,
    peakPct: peakPct,
    widthW: p90Pct - p10Pct,
    skewS: (p90Pct - sagPct) - (sagPct - p10Pct),
    shoulderRatio: shoulderRatio,
    tailLenPct: p95Pct - peakPct,
    secondPeakPct: secondPeakPct,
    hasSecondPeak: hasSecondPeak,
  );
}

  // --- METRICHE LUNGHEZZA URTI (LENGTH STATS) ---

/// Contenitore per le statistiche sulla lunghezza degli urti (es. urti piccoli vs profondi).
class LengthStats {
  final double deepSharePct;
  final double smallSharePct;
  final double smallShoulderRatio;
  final double overlap;
  final double symmetry;

  LengthStats({
    required this.deepSharePct,
    required this.smallSharePct,
    required this.smallShoulderRatio,
    required this.overlap,
    required this.symmetry,
  });
}

/// Calcola le statistiche sulle lunghezze degli urti (compressione vs estensione).
LengthStats computeLengthStats({
  required List<double> compPct,
  required List<double> extPct,
  required double bucketSizePct,
  required double lengthDeepPct,
  required double lengthSmallPct,
  required double shoulderFromPct,
  required double shoulderToPct,
}) {
  double deepCount = 0;
  for (final l in compPct) {
    if (l >= lengthDeepPct) deepCount++;
  }
  final double deepShare = compPct.isNotEmpty ? (deepCount / compPct.length) * 100 : 0;

  double smallCount = 0;
  for (final l in compPct) {
    if (l <= lengthSmallPct) smallCount++;
  }
  final double smallShare = compPct.isNotEmpty ? (smallCount / compPct.length) * 100 : 0;

  // Calcolo spalla per urti piccoli
  int sCount = 0;
  double sSum = 0;
  final int nBuckets = (100 / bucketSizePct).ceil();
  final List<double> buckets = List.filled(nBuckets, 0);
  for (final l in compPct) {
    int idx = (l / bucketSizePct).floor().clamp(0, nBuckets - 1);
    buckets[idx]++;
  }
  for (int i = 0; i < nBuckets; i++) {
    double start = i * bucketSizePct;
    if (start >= shoulderFromPct && start <= shoulderToPct) {
      sSum += buckets[i];
      sCount++;
    }
  }
  final double smallShoulder = (sCount > 0 && compPct.isNotEmpty) ? (sSum / sCount) / compPct.length : 0;

  // Overlap (istogrammi)
  double overlap = 0;
  if (compPct.isNotEmpty && extPct.isNotEmpty) {
    final List<double> bComp = List.filled(nBuckets, 0);
    final List<double> bExt = List.filled(nBuckets, 0);
    for (final l in compPct) bComp[(l / bucketSizePct).floor().clamp(0, nBuckets - 1)]++;
    for (final l in extPct) bExt[(l / bucketSizePct).floor().clamp(0, nBuckets - 1)]++;
    
    double intersection = 0;
    for (int i = 0; i < nBuckets; i++) {
      intersection += math.min(bComp[i] / compPct.length, bExt[i] / extPct.length);
    }
    overlap = intersection;
  }

  return LengthStats(
    deepSharePct: deepShare,
    smallSharePct: smallShare,
    smallShoulderRatio: smallShoulder,
    overlap: overlap,
    symmetry: 1.0, // Placeholder
  );
}

// --- METRICHE VELOCITÀ (SPEED STATS) ---

/// Statistiche per una singola banda di velocità (LS o HS).
class SpeedBandStats {
  final double? cr;
  final int countComp;
  final int countExt;

  SpeedBandStats({this.cr, required this.countComp, required this.countExt});
}

class SpeedRuleStats {
  final double p95CompMmS;
  final double p95ExtMmS;
  final double medianCompMmS;
  final double medianExtMmS;
  
  /// Velocità P95 in percentuale di corsa al secondo (usata dai Gate).
  final double p95CompPctS;
  
  /// Rapporto Compressione/Estensione globale.
  final double globalCr;

  /// Statistiche per bande Low Speed e High Speed.
  final SpeedBandStats ls;
  final SpeedBandStats hs;

  SpeedRuleStats({
    required this.p95CompMmS,
    required this.p95ExtMmS,
    required this.medianCompMmS,
    required this.medianExtMmS,
    required this.p95CompPctS,
    required this.globalCr,
    required this.ls,
    required this.hs,
  });
}

SpeedRuleStats computeSpeedRuleStats({
  required List<double> compPeaks,
  required List<double> extPeaks,
  required double channelMaxTravel,
  required double bandThresholdMmS,
  required int minCycles,
}) {
  double getP95(List<double> list) {
    if (list.isEmpty) return 0;
    final sorted = List<double>.from(list)..sort();
    return sorted[(sorted.length * 0.95).floor().clamp(0, sorted.length - 1)];
  }
  double getMedian(List<double> list) {
    if (list.isEmpty) return 0;
    final sorted = List<double>.from(list)..sort();
    return sorted[sorted.length ~/ 2];
  }

  final p95Comp = getP95(compPeaks);
  final p95Ext = getP95(extPeaks);
  final medComp = getMedian(compPeaks);
  final medExt = getMedian(extPeaks);

  final lsComp = compPeaks.where((v) => v < bandThresholdMmS).toList();
  final hsComp = compPeaks.where((v) => v >= bandThresholdMmS).toList();
  final lsExt = extPeaks.where((v) => v < bandThresholdMmS).toList();
  final hsExt = extPeaks.where((v) => v >= bandThresholdMmS).toList();

  final double lsMedC = getMedian(lsComp);
  final double lsMedE = getMedian(lsExt);

  return SpeedRuleStats(
    p95CompMmS: p95Comp,
    p95ExtMmS: p95Ext,
    medianCompMmS: medComp,
    medianExtMmS: medExt,
    p95CompPctS: channelMaxTravel > 0 ? (p95Comp / channelMaxTravel * 100) : 0,
    globalCr: medExt > 0 ? medComp / medExt : 1.0,
    ls: SpeedBandStats(
      cr: lsMedE > 0 ? lsMedC / lsMedE : null,
      countComp: lsComp.length,
      countExt: lsExt.length,
    ),
    hs: SpeedBandStats(
      cr: (hsExt.isNotEmpty && getMedian(hsExt) > 0) ? getMedian(hsComp) / getMedian(hsExt) : null,
      countComp: hsComp.length,
      countExt: hsExt.length,
    ),
  );
}

class SpeedBalanceExtras {
  final double mLS;
  final double mHS;
  final double redOffDiagSharePct;

  SpeedBalanceExtras({
    required this.mLS,
    required this.mHS,
    required this.redOffDiagSharePct,
  });
}

SpeedBalanceExtras computeSpeedBalanceExtras({
  required List<SpeedBalancePoint> points,
  required double thresholdMmS,
  required double offDiagTol,
  required int minCycles,
  double? mLS,
  double? mHS,
}) {
  int offDiagCount = 0;
  int redOffDiagCount = 0;
  for (final p in points) {
    bool isOffDiag = (p.vComp > thresholdMmS && p.vReb < thresholdMmS) || 
                     (p.vComp < thresholdMmS && p.vReb > thresholdMmS);
    if (isOffDiag) {
      offDiagCount++;
      if (p.vComp > thresholdMmS && p.vReb > thresholdMmS) {
         // Logica semplificata per il test
      }
    }
    if (p.vComp > thresholdMmS && p.vReb > thresholdMmS && 
        (p.vComp/p.vReb - 1.0).abs() > offDiagTol) {
      redOffDiagCount++;
    }
  }

  return SpeedBalanceExtras(
    mLS: mLS ?? 1.0,
    mHS: mHS ?? 1.0,
    redOffDiagSharePct: points.isNotEmpty ? (redOffDiagCount / points.length) * 100 : 0,
  );
}

// --- METRICHE DAMPING ---

class DampingZoneShares {
  final String? dominantZone;
  DampingZoneShares({this.dominantZone});
}

DampingZoneShares computeDampingZoneShares({
  required List<DampingPoint> pts,
  required double channelMaxTravel,
  required double sagPct,
  required double sagHalfWidthPct,
  required double midFromPct,
  required double midToPct,
  required double deepFromPct,
  required double deepToPct,
  required double dominantMinPct,
}) {
  if (pts.isEmpty) return DampingZoneShares();
  
  int sagC = 0, midC = 0, deepC = 0;
  for (final p in pts) {
    final pos = p.position / channelMaxTravel * 100;
    if ((pos - sagPct).abs() <= sagHalfWidthPct) sagC++;
    if (pos >= midFromPct && pos <= midToPct) midC++;
    if (pos >= deepFromPct) deepC++;
  }
  
  String? dom;
  final total = pts.length;
  if (sagC / total > dominantMinPct / 100) dom = 'SAG';
  else if (midC / total > dominantMinPct / 100) dom = 'MID';
  else if (deepC / total > dominantMinPct / 100) dom = 'DEEP';

  return DampingZoneShares(dominantZone: dom);
}

// --- METRICHE COMBINATE ---

class CombinedTravelCompare {
  final double peakDiff;
  final double medianDiff;
  final double p95Diff;
  final double activeDiff;

  CombinedTravelCompare({
    required this.peakDiff,
    required this.medianDiff,
    required this.p95Diff,
    required this.activeDiff,
  });
}

CombinedTravelCompare compareDistributions(
  PositionDistribution fork,
  PositionDistribution shock,
  double forkActive,
  double shockActive,
) {
  return CombinedTravelCompare(
    peakDiff: (fork.peakPct - shock.peakPct).abs(),
    medianDiff: (fork.medianPct - shock.medianPct).abs(),
    p95Diff: (fork.p95Pct - shock.p95Pct).abs(),
    activeDiff: (forkActive - shockActive).abs(),
  );
}

/// Helper per calcolare la percentuale di dati fuori scala (sensore).
double outOfRangePct(List<double> values, double maxVal) {
  if (values.isEmpty) return 0;
  int count = 0;
  for (final v in values) {
    if (v < 0 || v > maxVal * 1.02) count++;
  }
  return (count / values.length) * 100;
}

class _WeightedPoint {
  final double val;
  final double weight;
  _WeightedPoint(this.val, this.weight);
}
