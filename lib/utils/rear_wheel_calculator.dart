/// SCOPO: Tradurre la corsa misurata dallo shock nella corsa effettiva alla ruota posteriore.
/// COSA FA: Applica il Leverage Ratio (LR) o la curva di progressione per calcolare la posizione della ruota. Rileva gap nei dati e avvisa in caso di discrepanze tra setup e dati reali.
/// COLLEGATO A: TelemetryRecord, AnalysisResult, ShockAnalyzer, BikeSetupAnalysisContext.
import '../models/telemetry_record.dart';
import '../models/analysis_result.dart';

class RearWheelCalculationResult {
  final List<TelemetryRecord> records;
  final double calculatedRearWheelTravelMm;
  final double maxTravelWheelMm;
  final double lrAvg;
  final String? travelMismatchWarning;
  final int gapCount;
  final double maxGapMs;
  final List<bool> velocityUndefined;
  final List<bool> isIntervalGap;

  RearWheelCalculationResult({
    required this.records,
    required this.calculatedRearWheelTravelMm,
    required this.maxTravelWheelMm,
    required this.lrAvg,
    this.travelMismatchWarning,
    required this.gapCount,
    this.maxGapMs = 0.0,
    this.velocityUndefined = const [],
    this.isIntervalGap = const [],
  });
}

class RearWheelCalculator {
  static RearWheelCalculationResult process(
    List<TelemetryRecord> inputRecords,
    BikeSetupAnalysisContext? setup, {
    double lrPointPct = 30.0,
    double lrConsistencyTolerancePct = 2.0,
    double gapFactor = 4.0,
  }) {
    final int n = inputRecords.length;
    if (n == 0) {
      return RearWheelCalculationResult(
        records: [],
        calculatedRearWheelTravelMm: 0,
        maxTravelWheelMm: 0,
        lrAvg: 0.0,
        gapCount: 0,
        maxGapMs: 0.0,
        velocityUndefined: [],
        isIntervalGap: [],
      );
    }

    // 1. Gap Detection
    final List<double> dts = [];
    for (int i = 0; i < n - 1; i++) {
      double dt = (inputRecords[i + 1].timestampUs - inputRecords[i].timestampUs) / 1000000.0;
      if (dt > 0) dts.add(dt);
    }

    double dtNominale = 0.020; // Default ragionevole se mancano dati
    if (dts.isNotEmpty) {
      dts.sort();
      dtNominale = dts[dts.length ~/ 2];
    }
    final double gapThreshold = gapFactor * dtNominale;

    int gapCount = 0;
    double maxGapMs = 0;
    final List<bool> isIntervalGap = List.filled(n - 1, false);
    for (int i = 0; i < n - 1; i++) {
      double dt = (inputRecords[i + 1].timestampUs - inputRecords[i].timestampUs) / 1000000.0;
      if (dt > gapThreshold || dt <= 0) {
        isIntervalGap[i] = true;
        gapCount++;
        if (dt > 0 && dt * 1000 > maxGapMs) maxGapMs = dt * 1000;
      }
    }

    // 2. Velocity Mask
    final List<bool> velocityUndefined = List.filled(n, false);
    for (int i = 0; i < n; i++) {
      if (i < 2 || i >= n - 2) {
        velocityUndefined[i] = true;
      } else {
        if (isIntervalGap[i - 2] || isIntervalGap[i - 1] || isIntervalGap[i] || isIntervalGap[i + 1]) {
          velocityUndefined[i] = true;
        }
      }
    }

    // 3. Setup Validation & LR Logic
    if (setup == null || setup.maxShockTravel <= 0 || setup.wheelTravel <= 0) {
      throw ArgumentError("Invalid bike setup: maxShockTravel and wheelTravel must be > 0");
    }

    final double sMax = setup.maxShockTravel;
    final double wMaxDeclared = setup.wheelTravel;

    final bool hasDetailedLR = setup.lrStart != null && setup.lrStart! > 0 &&
        setup.lrSag != null && setup.lrSag! > 0 &&
        setup.lrEnd != null && setup.lrEnd! > 0;

    final double lrAvg = wMaxDeclared / sMax;

    // 4. W(s) Calculation
    final List<double> wPositions = [];
    double calculatedMaxTravelMm = 0;

    if (hasDetailedLR) {
      final double lrStart = setup.lrStart!;
      final double lrSag = setup.lrSag!;
      final double lrEnd = setup.lrEnd!;
      final double sPoint = (lrPointPct / 100.0) * sMax;

      final double k1 = (lrSag - lrStart) / (2 * sPoint);
      final double wSPoint = lrStart * sPoint + k1 * sPoint * sPoint;
      final double k2 = (lrEnd - lrSag) / (2 * (sMax - sPoint));

      for (int i = 0; i < n; i++) {
        double s = inputRecords[i].shockMm.clamp(0.0, sMax);
        if (s <= sPoint) {
          wPositions.add(lrStart * s + k1 * s * s);
        } else {
          double ds = s - sPoint;
          wPositions.add(wSPoint + lrSag * ds + k2 * ds * ds);
        }
      }
      double dsMax = sMax - sPoint;
      calculatedMaxTravelMm = wSPoint + lrSag * dsMax + k2 * dsMax * dsMax;
    } else {
      for (int i = 0; i < n; i++) {
        wPositions.add(inputRecords[i].shockMm.clamp(0.0, sMax) * lrAvg);
      }
      calculatedMaxTravelMm = sMax * lrAvg;
    }

    // Travel inconsistency warning
    String? mismatchWarning;
    if (hasDetailedLR && wMaxDeclared > 0) {
      double relDiff = (calculatedMaxTravelMm - wMaxDeclared).abs() / wMaxDeclared;
      if (relDiff > (lrConsistencyTolerancePct / 100.0)) {
        mismatchWarning = "Calculated wheel travel from LR differs by more than $lrConsistencyTolerancePct% from declared wheel travel.";
      }
    }

    double maxTravelWheelMm = wMaxDeclared;

    // 5. Build Records with Velocity
    final List<TelemetryRecord> output = [];
    for (int i = 0; i < n; i++) {
      double vRear = 0.0;
      double vShock = 0.0;
      // Differenza centrale su 5 campioni: (x[i+2] - x[i-2]) / (t[i+2] - t[i-2])
      if (i >= 2 && i < n - 2 && !velocityUndefined[i]) {
        double tStart = inputRecords[i - 2].timestampUs / 1000000.0;
        double tEnd = inputRecords[i + 2].timestampUs / 1000000.0;
        double dt = tEnd - tStart;
        if (dt > 0) {
          vRear = (wPositions[i + 2] - wPositions[i - 2]) / dt;
          vShock = (inputRecords[i + 2].shockMm - inputRecords[i - 2].shockMm) / dt;
        }
      }

      final r = inputRecords[i];
      output.add(TelemetryRecord(
        timestampUs: r.timestampUs,
        forkMm: r.forkMm,
        shockMm: r.shockMm,
        rearWheelMm: wPositions[i],
        forkMmS: r.forkMmS,
        shockMmS: vShock,
        rearWheelMmS: vRear,
      ));
    }

    return RearWheelCalculationResult(
      records: output,
      calculatedRearWheelTravelMm: calculatedMaxTravelMm,
      maxTravelWheelMm: maxTravelWheelMm,
      lrAvg: lrAvg,
      travelMismatchWarning: mismatchWarning,
      gapCount: gapCount,
      maxGapMs: maxGapMs,
      velocityUndefined: velocityUndefined,
      isIntervalGap: isIntervalGap,
    );
  }
}
