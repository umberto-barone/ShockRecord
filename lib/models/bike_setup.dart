/**
 * SCOPO: Definizione del modello dati per il setup della bicicletta.
 * COSA FA: Rappresenta le impostazioni di forcella e ammortizzatore, gestisce la generazione 
 *          di comandi BLE per la sincronizzazione e la conversione JSON.
 * COLLEGATO A: BikeSetupManager (persistenza), BikeSetupScreen (UI), BleService (comunicazione).
 */
import 'dart:convert';
import 'package:intl/intl.dart';

/// Modello che rappresenta il setup completo della bici
class BikeSetup {
  final int? id;

  // --- Campi Obbligatori (Sempre visibili in UI) ---
  final String bikeSetupName; // Label UI: "Bike Setup"
  final String forkName;       // Label UI: "Fork"
  final double maxForkTravel;  // Label UI: "Max Travel"
  final String shockName;      // Label UI: "Shock"
  final double maxShockTravel; // Label UI: "Max Travel"
  final double wheelTravel;    // Label UI: "Wheel Travel"

  // --- Campi Opzionali Forcella (A scomparsa) ---
  final String? forkHsc;
  final String? forkHsr;
  final String? forkLsc;
  final String? forkLsr;
  final String? forkTokens;
  final String? forkPsi;

  // --- Campi Opzionali Shock (A scomparsa) ---
  final String? shockHsc;
  final String? shockHsr;
  final String? shockLsc;
  final String? shockLsr;
  final String? shockTokens;
  final String? shockPsi;

  // --- Leverage Ratio Opzionali (A scomparsa) ---
  final double? lrStart;
  final double? lrSag;
  final double? lrEnd;

  BikeSetup({
    this.id,
    required this.bikeSetupName,
    required this.forkName,
    required this.maxForkTravel,
    required this.shockName,
    required this.maxShockTravel,
    required this.wheelTravel,
    this.forkHsc,
    this.forkHsr,
    this.forkLsc,
    this.forkLsr,
    this.forkTokens,
    this.forkPsi,
    this.shockHsc,
    this.shockHsr,
    this.shockLsc,
    this.shockLsr,
    this.shockTokens,
    this.shockPsi,
    this.lrStart,
    this.lrSag,
    this.lrEnd,
  });

  // --- Campo Calcolato: LRavg = wheelTravel / maxShockTravel ---
  // Sola lettura, sicuro contro divisione per zero e valori null
  double get lrAvg {
    if (maxShockTravel <= 0) return 0.0;
    return wheelTravel / maxShockTravel;
  }

  // Formattazione coerente (es. 3 decimali)
  String get lrAvgFormatted => lrAvg.toStringAsFixed(3);

  // --- Metodi per Protocollo BLE ---

  /// Genera il comando di sincronizzazione completo in formato JSON
  String toBleSyncCommand() => "SET_SETUP:${jsonEncode(toMap())}";

  /// Genera il comando SD_INFO con la data e orario corrente formattati dd-MM-yy HH:mm
  static String formatSdInfoCommand() {
    return "SD_INFO:${DateFormat('dd-MM-yy HH:mm').format(DateTime.now())}";
  }

  // Alias per compatibilità con il resto del codice che cerca setupName o maxTravel (riferiti alla forcella)
  String get setupName => bikeSetupName;
  double get maxTravel => maxForkTravel;

  factory BikeSetup.fromMap(Map<String, dynamic> map) {
    double ft = (map['maxForkTravel'] ?? map['maxTravel'] ?? 0.0).toDouble();
    double mt = (map['maxShockTravel'] ?? 0.0).toDouble();
    double wt = (map['wheelTravel'] ?? 0.0).toDouble();

    if (ft <= 0 || mt <= 0 || wt <= 0) {
      throw const FormatException("Incomplete setup: maxForkTravel, maxShockTravel and wheelTravel must be > 0");
    }

    return BikeSetup(
      id: map['id'] as int?,
      bikeSetupName: (map['bikeSetupName'] ?? map['setupName'] ?? 'New Setup') as String,
      forkName: (map['forkName'] ?? 'Fork') as String,
      maxForkTravel: ft,
      shockName: (map['shockName'] ?? 'Shock') as String,
      maxShockTravel: mt,
      wheelTravel: wt,
      forkHsc: map['forkHsc'] as String?,
      forkHsr: map['forkHsr'] as String?,
      forkLsc: map['forkLsc'] as String?,
      forkLsr: map['forkLsr'] as String?,
      forkTokens: (map['forkTokens'] ?? map['tokens']) as String?,
      forkPsi: (map['forkPsi'] ?? map['psi']) as String?,
      shockHsc: map['shockHsc'] as String?,
      shockHsr: map['shockHsr'] as String?,
      shockLsc: map['shockLsc'] as String?,
      shockLsr: map['shockLsr'] as String?,
      shockTokens: map['shockTokens'] as String?,
      shockPsi: map['shockPsi'] as String?,
      lrStart: (map['lrStart'] as num?)?.toDouble(),
      lrSag: (map['lrSag'] as num?)?.toDouble(),
      lrEnd: (map['lrEnd'] as num?)?.toDouble(),
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'bikeSetupName': bikeSetupName,
      'forkName': forkName,
      'maxForkTravel': maxForkTravel,
      'shockName': shockName,
      'maxShockTravel': maxShockTravel,
      'wheelTravel': wheelTravel,
      'averageLeverageRatio': lrAvg, // Salva il valore calcolato per compatibilità
      'lrStart': lrStart,
      'lrSag': lrSag,
      'lrEnd': lrEnd,
      'forkPsi': forkPsi,
      'forkTokens': forkTokens,
      'forkHsc': forkHsc,
      'forkLsc': forkLsc,
      'forkHsr': forkHsr,
      'forkLsr': forkLsr,
      'shockPsi': shockPsi,
      'shockTokens': shockTokens,
      'shockHsc': shockHsc,
      'shockHsr': shockHsr,
      'shockLsc': shockLsc,
      'shockLsr': shockLsr,
    };
  }
}
