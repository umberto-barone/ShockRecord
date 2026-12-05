/*
  * SCOPO: Funzioni matematiche e statistiche per l'elaborazione dei dati di telemetria.
  * COSA FA: Implementa algoritmi per il calcolo di percentili (anche pesati sul tempo), 
  *         regressione lineare robusta (Theil-Sen), istogrammi di escursione e statistiche di velocità.
  * COLLEGATO A: Utilizzato intensamente da ShockAnalyzer per estrarre metriche significative dai dati grezzi.
  */

import 'dart:math' as math;

const double kTravelZoneExtPct = 15.0;
const double kTravelZoneSagPct = 35.0;
const double kTravelZoneDeepPct = 85.0;

/// Calcola la media aritmetica di una lista di valori.
double mean(List<double> values) {
  if (values.isEmpty) return 0.0;
  return values.reduce((a, b) => a + b) / values.length;
}

/// Calcola il percentile specificato (p tra 0 e 1) per una lista di valori.
double percentile(List<double> values, double p) {
  if (values.isEmpty) return 0.0;
  final sorted = List<double>.from(values)..sort();
  
  if (p <= 0) return sorted.first;
  if (p >= 1) return sorted.last;

  final index = p * (sorted.length - 1);
  final lower = index.floor();
  final upper = index.ceil();
  final weight = index - lower;

  if (lower == upper) return sorted[lower];
  return sorted[lower] * (1 - weight) + sorted[upper] * weight;
}

/// Calcola la mediana (50° percentile).
double median(List<double> values) => percentile(values, 0.5);

/// Calcola il percentile pesato sul tempo.
double timeWeightedPercentile(List<double> values, List<double> dts, double p) {
  if (values.isEmpty || values.length != dts.length) return 0.0;

  final List<_ValTime> pairs = [];
  double totalTime = 0;
  for (int i = 0; i < values.length; i++) {
    if (dts[i] <= 0) continue;
    pairs.add(_ValTime(values[i], dts[i]));
    totalTime += dts[i];
  }
  
  if (pairs.isEmpty || totalTime <= 0) return 0.0;
  
  pairs.sort((a, b) => a.v.compareTo(b.v));
  
  final target = p * totalTime;
  double cumulative = 0;
  
  for (int i = 0; i < pairs.length; i++) {
    final prevCum = cumulative;
    cumulative += pairs[i].t;
    
    if (cumulative >= target) {
      if (i == 0) return pairs[i].v;
      final tDiff = pairs[i].t;
      final weight = tDiff <= 0 ? 0.0 : (target - prevCum) / tDiff;
      return pairs[i - 1].v + weight * (pairs[i].v - pairs[i - 1].v);
    }
  }
  return pairs.last.v;
}

class _ValTime {
  final double v;
  final double t;
  _ValTime(this.v, this.t);
}

/// Risultato di una regressione lineare robusta.
class TheilSenResult {
  final double slope;
  final double intercept;
  final double r2;

  TheilSenResult({
    required this.slope,
    required this.intercept,
    required this.r2,
  });
}

/// Esegue la regressione di Theil-Sen. 
/// Supporta la modalità 'throughOrigin' (solo pendenza, usata per rapporti di bilanciamento).
TheilSenResult? theilSen(
  List<math.Point<double>> pts, {
  bool throughOrigin = false,
  double minDxFraction = 0.01,
  int maxPairs = 20000,
  int seed = 42,
}) {
  if (pts.length < 2) return null;

  double slope;
  double intercept;

  if (throughOrigin) {
    // Median of y/x ratios
    final validPts = pts.where((p) => p.x != 0).toList();
    if (validPts.isEmpty) return null;
    final slopes = validPts.map((p) => p.y / p.x).toList();
    slope = median(slopes);
    intercept = 0.0;
  } else {
    // Standard Theil-Sen: Median of slopes between pairs
    double minX = pts[0].x;
    double maxX = pts[0].x;
    for (final p in pts) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
    }
    final minDx = minDxFraction * (maxX - minX);

    final List<double> slopes = [];
    final totalPossiblePairs = (pts.length * (pts.length - 1)) ~/ 2;

    if (totalPossiblePairs <= maxPairs) {
      for (int i = 0; i < pts.length; i++) {
        for (int j = i + 1; j < pts.length; j++) {
          final dx = pts[j].x - pts[i].x;
          if (dx.abs() >= minDx) {
            slopes.add((pts[j].y - pts[i].y) / dx);
          }
        }
      }
    } else {
      final rand = math.Random(seed);
      int found = 0;
      int attempts = 0;
      while (found < maxPairs && attempts < maxPairs * 5) {
        attempts++;
        final i = rand.nextInt(pts.length);
        final j = rand.nextInt(pts.length);
        if (i == j) continue;
        final dx = pts[j].x - pts[i].x;
        if (dx.abs() >= minDx) {
          slopes.add((pts[j].y - pts[i].y) / dx);
          found++;
        }
      }
    }

    if (slopes.isEmpty) return null;
    slope = median(slopes);
    final intercepts = pts.map((p) => p.y - slope * p.x).toList();
    intercept = median(intercepts);
  }

  // Calcolo R² (Coefficiente di Determinazione)
  double ssRes = 0;
  double ySum = 0;
  for (final p in pts) {
    final pred = slope * p.x + intercept;
    ssRes += math.pow(p.y - pred, 2);
    ySum += p.y;
  }
  final yMean = ySum / pts.length;
  double ssTot = 0;
  for (final p in pts) {
    ssTot += math.pow(p.y - yMean, 2);
  }

  final r2 = ssTot == 0 ? 0.0 : math.max(0.0, 1.0 - (ssRes / ssTot));

  return TheilSenResult(slope: slope, intercept: intercept, r2: r2);
}

/// Contenitore per le statistiche sull'escursione.
class TravelStats {
  final Map<int, double> histogram;
  final double extPct;
  final double sagPct;
  final double activePct;
  final double deepPct;
  final double medianPct;
  final double peakPct;
  final double p95Pct;

  TravelStats({
    required this.histogram,
    required this.extPct,
    required this.sagPct,
    required this.activePct,
    required this.deepPct,
    required this.medianPct,
    required this.peakPct,
    required this.p95Pct,
  });
}

/// Calcola istogramma e zone di escursione in un unico passaggio O(N).
/// Se viene fornita la lista [exclude], i campioni con exclude[i] == true vengono ignorati.
/// Se viene fornita la lista [durations], il calcolo dell'istogramma e delle zone è pesato sul tempo.
TravelStats computeTravelStats(
  List<double> positions, 
  double maxTravel, {
  double bucketSize = 5.0,
  List<bool>? exclude,
  List<double>? durations,
}) {
  if (positions.isEmpty || maxTravel <= 0 || bucketSize <= 0) {
    return TravelStats(
      histogram: {}, 
      extPct: 0, sagPct: 0, activePct: 0, deepPct: 0,
      medianPct: 0, peakPct: 0, p95Pct: 0,
    );
  }

  final Map<int, double> bins = {};
  for (double i = bucketSize; i <= 100.001; i += bucketSize) {
    bins[i.round()] = 0;
  }

  double extCount = 0;
  double sagCount = 0;
  double activeCount = 0;
  double deepCount = 0;
  int validSamples = 0;
  
  final List<double> validPositions = [];
  final List<double> validDurations = [];

  for (int i = 0; i < positions.length; i++) {
    if (exclude != null && i < exclude.length && exclude[i]) continue;
    
    final p = positions[i];
    validSamples++;
    final pPct = (p / maxTravel * 100.0).clamp(0.0, 100.0);
    
    final double weight = (durations != null && i < durations.length) ? durations[i] : 1.0;
    
    validPositions.add(pPct);
    validDurations.add(weight);

    // Calcolo del bin
    int bin = ((pPct / bucketSize).ceil() * bucketSize).round();
    if (bin <= 0) bin = bucketSize.round();
    if (bin > 100) bin = 100;

    bins[bin] = (bins[bin] ?? 0) + weight;

    if (pPct < kTravelZoneExtPct) {
      extCount += weight;
    } else if (pPct < kTravelZoneSagPct) {
      sagCount += weight;
    } else if (pPct <= kTravelZoneDeepPct) {
      activeCount += weight;
    } else {
      deepCount += weight;
    }
  }

  if (validSamples == 0) {
    return TravelStats(
      histogram: {}, 
      extPct: 0, sagPct: 0, activePct: 0, deepPct: 0,
      medianPct: 0, peakPct: 0, p95Pct: 0,
    );
  }

  double totalWeight = 0;
  for (var w in validDurations) totalWeight += w;

  // Percentili time-weighted
  final medianPct = timeWeightedPercentile(validPositions, validDurations, 0.5);
  final p95Pct = timeWeightedPercentile(validPositions, validDurations, 0.95);
  
  // Picco (centro del bin massimo)
  int peakBin = bins.keys.first;
  double maxBinVal = -1;
  for (var entry in bins.entries) {
    if (entry.value > maxBinVal) {
      maxBinVal = entry.value;
      peakBin = entry.key;
    }
  }
  final peakPct = peakBin - bucketSize / 2.0;

  return TravelStats(
    histogram: bins.map((k, v) => MapEntry(k, v / totalWeight)),
    extPct: (extCount / totalWeight) * 100,
    sagPct: (sagCount / totalWeight) * 100,
    activePct: (activeCount / totalWeight) * 100,
    deepPct: (deepCount / totalWeight) * 100,
    medianPct: medianPct,
    peakPct: peakPct,
    p95Pct: p95Pct,
  );
}

/// Statistiche di base per canali di velocità (Low/High speed).
class ChannelStats {
  final int count;
  final double max;
  final double meanVal;
  final double medianVal;
  final double p95;

  ChannelStats({
    required this.count,
    required this.max,
    required this.meanVal,
    required this.medianVal,
    required this.p95,
  });

  factory ChannelStats.compute(List<double> values) {
    if (values.isEmpty) {
      return ChannelStats(count: 0, max: 0, meanVal: 0, medianVal: 0, p95: 0);
    }
    return ChannelStats(
      count: values.length,
      max: values.reduce(math.max),
      meanVal: mean(values),
      medianVal: median(values),
      p95: percentile(values, 0.95),
    );
  }
}

/// Raggruppa le statistiche di velocità per compressione ed estensione.
class SpeedStats {
  final ChannelStats comp;
  final ChannelStats ext;
  final double? crRatio;

  final ChannelStats compLS;
  final ChannelStats extLS;
  final double? crRatioLS;

  final ChannelStats compHS;
  final ChannelStats extHS;
  final double? crRatioHS;

  SpeedStats({
    required this.comp,
    required this.ext,
    this.crRatio,
    required this.compLS,
    required this.extLS,
    this.crRatioLS,
    required this.compHS,
    required this.extHS,
    this.crRatioHS,
  });

  static double? _calcRatio(double c, double e) {
    if (e == 0) return null;
    return c / e;
  }

  factory SpeedStats.compute(List<double> compV, List<double> extV, double threshold) {
    final cLSList = compV.where((v) => v < threshold).toList();
    final cHSList = compV.where((v) => v >= threshold).toList();
    final eLSList = extV.where((v) => v < threshold).toList();
    final eHSList = extV.where((v) => v >= threshold).toList();

    final c = ChannelStats.compute(compV);
    final e = ChannelStats.compute(extV);
    final cLS = ChannelStats.compute(cLSList);
    final eLS = ChannelStats.compute(eLSList);
    final cHS = ChannelStats.compute(cHSList);
    final eHS = ChannelStats.compute(eHSList);

    return SpeedStats(
      comp: c,
      ext: e,
      crRatio: _calcRatio(c.medianVal, e.medianVal),
      compLS: cLS,
      extLS: eLS,
      crRatioLS: _calcRatio(cLS.medianVal, eLS.medianVal),
      compHS: cHS,
      extHS: eHS,
      crRatioHS: _calcRatio(cHS.medianVal, eHS.medianVal),
    );
  }
}
