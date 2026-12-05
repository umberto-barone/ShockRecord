/*
  * SCOPO: Gestione del setup attivo della bicicletta e sua persistenza.
  * COSA FA: Mantiene in memoria il setup corrente, lo salva su database locale e SharedPreferences,
  *         e coordina la sincronizzazione dei parametri verso il dispositivo tramite BLE.
  * COLLEGATO A: Utilizzato da SettingScreen per le modifiche, BleService per la sincronizzazione
  *         e ShockAnalyzer per i calcoli basati sulle escursioni nominali.
  */

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/utils/database_helper.dart';

/// Risultato di un'operazione di salvataggio o caricamento con sincronizzazione.
enum BikeSetupSyncResult {
  success,    // Successo locale e sincronizzazione BLE avvenuta
  localOnly,  // Successo locale, ma on-board device non connesso
  error       // Errore durante l'operazione
}

/// Gestore centralizzato per il setup attivo della bici.
/// Gestisce la persistenza del setup corrente e la logica di sincronizzazione.
class BikeSetupManager {
  static final BikeSetupManager instance = BikeSetupManager._internal();
  BikeSetupManager._internal();

  BikeSetup? _activeSetup;
  bool _isSynced = false;

  BikeSetup? get activeSetup => _activeSetup;
  bool get isSynced => _isSynced;

  /// Inizializza il manager caricando l'ultimo setup dalle preferenze.
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final String? setupName = prefs.getString('last_bike_setup');
    if (setupName != null) {
      _activeSetup = await DatabaseHelper.instance.getBikeSetupByName(setupName);
      _isSynced = false; // All'avvio consideriamo non sincronizzato finché non verifichiamo il BLE
    }
  }

  /// Imposta il setup come attivo e lo persiste.
  Future<void> _setActive(BikeSetup setup) async {
    _activeSetup = setup;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_bike_setup', setup.bikeSetupName);
  }

  /// Salva un setup nel database e tenta la sincronizzazione.
  Future<BikeSetupSyncResult> saveAndSync({
    required BikeSetup setup,
    required bool isConnected,
    required Function(String) onSendMessage,
  }) async {
    try {
      // 1. Salvataggio locale
      await DatabaseHelper.instance.saveBikeSetup(setup);
      await _setActive(setup);

      // 2. Sincronizzazione BLE
      if (isConnected) {
        onSendMessage(setup.toBleSyncCommand());
        _isSynced = true;
        return BikeSetupSyncResult.success;
      } else {
        _isSynced = false;
        return BikeSetupSyncResult.localOnly;
      }
    } catch (e) {
      debugPrint("Errore in saveAndSync: $e");
      return BikeSetupSyncResult.error;
    }
  }

  /// Carica un setup e tenta la sincronizzazione.
  Future<BikeSetupSyncResult> loadAndSync({
    required BikeSetup setup,
    required bool isConnected,
    required Function(String) onSendMessage,
  }) async {
    try {
      await _setActive(setup);

      if (isConnected) {
        onSendMessage(setup.toBleSyncCommand());
        _isSynced = true;
        return BikeSetupSyncResult.success;
      } else {
        _isSynced = false;
        return BikeSetupSyncResult.localOnly;
      }
    } catch (e) {
      debugPrint("Errore in loadAndSync: $e");
      return BikeSetupSyncResult.error;
    }
  }

  /// Metodo per aggiornare lo stato di sincronizzazione (es. dopo una riconnessione).
  void markAsSynced(bool status) {
    _isSynced = status;
  }

  /// Rimuove il setup attivo (usato quando il database è vuoto).
  void clearActive() {
    _activeSetup = null;
    _isSynced = false;
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('last_bike_setup');
    });
  }
  
  /// Ritorna true se il setup corrente permette il calcolo del SAG.
  bool get canCalculateSag {
    if (_activeSetup == null) return false;
    // Il SAG richiede le escursioni massime valide
    return _activeSetup!.maxForkTravel > 0 && _activeSetup!.maxShockTravel > 0;
  }
}
