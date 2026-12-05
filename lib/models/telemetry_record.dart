/**
 * SCOPO: Definizione dell'unità base dei dati telemetrici.
 * COSA FA: Rappresenta un singolo istante di campionamento con posizione e velocità di forcella, 
 *          ammortizzatore e ruota posteriore. Gestisce le conversioni tra canali.
 * COLLEGATO A: ShockAnalyzer (popolamento), AnalysisResult (collezione di record).
 */
enum TelemetryChannel { fork, shock, combined }


class TelemetryRecord {
  final int timestampUs;
  final double forkMm;
  final double shockMm;
  final double rearWheelMm;

  // Velocities in mm/s
  final double forkMmS;
  final double shockMmS;
  final double rearWheelMmS;

  TelemetryRecord({
    required this.timestampUs,
    required this.forkMm,
    required this.shockMm,
    required this.rearWheelMm,
    this.forkMmS = 0.0,
    this.shockMmS = 0.0,
    this.rearWheelMmS = 0.0,
  });

  TelemetryRecord copyWith({
    int? timestampUs,
    double? forkMm,
    double? shockMm,
    double? rearWheelMm,
    double? forkMmS,
    double? shockMmS,
    double? rearWheelMmS,
  }) {
    return TelemetryRecord(
      timestampUs: timestampUs ?? this.timestampUs,
      forkMm: forkMm ?? this.forkMm,
      shockMm: shockMm ?? this.shockMm,
      rearWheelMm: rearWheelMm ?? this.rearWheelMm,
      forkMmS: forkMmS ?? this.forkMmS,
      shockMmS: shockMmS ?? this.shockMmS,
      rearWheelMmS: rearWheelMmS ?? this.rearWheelMmS,
    );
  }

  // Legacy compat getters
  int get timestampMs => timestampUs ~/ 1000;
  double get forkVelocity => forkMmS;
  double get shockVelocity => shockMmS;
  double get rearWheelVelocity => rearWheelMmS;
  double displacementFor(TelemetryChannel channel) {
    switch (channel) {
      case TelemetryChannel.fork:
        return forkMm;
      case TelemetryChannel.shock:
        return shockMm;
      case TelemetryChannel.combined:
        throw ArgumentError("Combined channel has no physical displacement/velocity");
    }
  }

  double velocityFor(TelemetryChannel channel) {
    switch (channel) {
      case TelemetryChannel.fork:
        return forkMmS;
      case TelemetryChannel.shock:
        return shockMmS;
      case TelemetryChannel.combined:
        throw ArgumentError("Combined channel has no physical displacement/velocity");
    }
  }
}
