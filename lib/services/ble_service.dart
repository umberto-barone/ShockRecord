/*
  * SCOPO: Gestione della comunicazione Bluetooth Low Energy (BLE) con il dispositivo ShockRecord.
  * COSA FA: Gestisce scansione, connessione, invio comandi, ricezione telemetria realtime
  *         e sincronizzazione del setup della bici. Gestisce anche la riconnessione automatica.
  * COLLEGATO A: Utilizzato da ManagerScreen per i file, HomeScreen per il monitoraggio e AnalysisScreen per la configurazione live.
  */

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/models/manager_page_data.dart';
import 'package:package_info_plus/package_info_plus.dart';

class BleService extends ChangeNotifier {
  static final BleService instance = BleService._internal();
  BleService._internal() {
    FlutterBluePlus.adapterState.listen((state) {
      notifyListeners();
    });
    _initPackageInfo();
  }

  static const String _serviceUuid = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
  static const String _rxUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8';
  static const String _txUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a9';

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeCharacteristic;
  StreamSubscription? _notifySubscription;
  StreamSubscription? _connectionSubscription;
  Timer? _pendingDisconnectTimer;
  bool _suppressImmediateDisconnectReset = false;
  bool _bleReconnectInProgress = false;
  String _reconnectionStatus = '';
  String get reconnectionStatus => _reconnectionStatus;

  // --- Riconnessione dopo download (il Core2 spegne il BLE di proposito) ---
  /// Ultimo dispositivo collegato: sopravvive a setConnection(null, ...)
  BluetoothDevice? _reconnectTarget;

  /// True mentre è prevista una caduta del BLE (download via Wi-Fi in corso).
  bool _expectedDisconnect = false;
  bool get expectedDisconnect => _expectedDisconnect;

  /// Da chiamare PRIMA di inviare DOWNLOAD: il BLE cadrà di proposito.
  /// Evita il grace timer da 12 s e il reset dello stato di connessione.
  void beginExpectedDisconnect() {
    _expectedDisconnect = true;
    _pendingDisconnectTimer?.cancel();
    _suppressImmediateDisconnectReset = false;
  }

  List<ScanResult> _scanResults = [];
  List<ScanResult> get scanResults => _scanResults;
  bool _isScanning = false;
  bool get isScanning => _isScanning;
  StreamSubscription? _scanSubscription;

  String _bleRxBuffer = '';
  static const int _maxBleRxBufferLength = 12000;

  final StreamController<Uint8List> _dataStreamController = StreamController<Uint8List>.broadcast();
  Stream<Uint8List> get broadcastStream => _dataStreamController.stream;

  BluetoothDevice? get connectedDevice => _connectedDevice;
  BluetoothCharacteristic? get writeCharacteristic => _writeCharacteristic;
  bool get isConnected => _connectedDevice != null;

  ManagerPageData? _managerData;
  ManagerPageData? get managerData => _managerData;

  List<RideFileInfo> _filesAccum = [];
  final StreamController<ManagerPageData> _sysInfoController =
  StreamController<ManagerPageData>.broadcast();
  Stream<ManagerPageData> get systemInfoStream => _sysInfoController.stream;

  String _firmwareVersion = "Unknown";
  String get firmwareVersion => _firmwareVersion;

  String _appVersion = "0.0.0";
  String get appVersion => _appVersion;

  Future<void> _initPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _appVersion = info.version;
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching app version: $e');
    }
  }

  final List<String> _bleSessionLog = [];
  static const int _maxBleLogEntries = 400;
  List<String> get bleSessionLog => List.unmodifiable(_bleSessionLog);

  // For setup synchronization
  BikeSetup? _activeSetup;
  bool _isSetupSynced = false;
  bool get isSetupSynced => _isSetupSynced;

  void setActiveSetup(BikeSetup? setup, {bool forceSync = false}) {
    final oldSetup = _activeSetup;
    _activeSetup = setup;
    if (isConnected && _activeSetup != null && (_activeSetup != oldSetup || forceSync)) {
      sendCurrentBikeSetup();
    }
  }

  void setConnection(
    BluetoothDevice? device,
    BluetoothCharacteristic? writeChar,
    BluetoothCharacteristic? notifyChar,
  ) {
    _connectionSubscription?.cancel();
    _pendingDisconnectTimer?.cancel();
    _notifySubscription?.cancel();

    _connectedDevice = device;
    _writeCharacteristic = writeChar;

    // Ricorda sempre l'ultimo dispositivo valido per la riconnessione
    if (device != null) {
      _reconnectTarget = device;
    }

    if (device == null && !_suppressImmediateDisconnectReset) {
      _isSetupSynced = false;
      _managerData = null;
      _bleSessionLog.clear();
      _bleRxBuffer = '';
    }

    notifyListeners();

    if (device != null && notifyChar != null) {
      _bleSessionLog.clear();
      _suppressImmediateDisconnectReset = false;
      _bleRxBuffer = '';

      _connectionSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          // Disconnessione prevista (download Wi-Fi): niente grace timer,
          // manteniamo device e stato. La riconnessione la gestisce
          // restoreBleConnectionSilently().
          if (_expectedDisconnect) {
            debugPrint('BLE disconnected (expected, download in progress)');
            notifyListeners();
            return;
          }

          debugPrint('BLE disconnected: starting grace period');

          _pendingDisconnectTimer?.cancel();
          _suppressImmediateDisconnectReset = true;

          _pendingDisconnectTimer = Timer(const Duration(seconds: 12), () {
            debugPrint('BLE disconnect grace period expired: clearing connection');
            _suppressImmediateDisconnectReset = false;
            setConnection(null, null, null);
          });
        } else if (state == BluetoothConnectionState.connected) {
          debugPrint('BLE connected: cancelling pending disconnect reset');

          _pendingDisconnectTimer?.cancel();
          _suppressImmediateDisconnectReset = false;
        }
        notifyListeners();
      });

      _notifySubscription = notifyChar.onValueReceived.listen((value) {
        if (value.isNotEmpty) {
          _handleBleIncomingChunk(Uint8List.fromList(value));
        }
      });

      Future.delayed(const Duration(milliseconds: 600), () {
        if (isConnected) {
          _sendInitialBleCommands();
        }
      });
    }
  }

  void _handleBleIncomingChunk(Uint8List value) {
    if (value.isEmpty) return;

    _dataStreamController.add(Uint8List.fromList(value));

    final String decoded = utf8.decode(value, allowMalformed: true);
    if (decoded.isEmpty) return;

    // Gestione speciale per telemetria realtime (bassa latenza)
    if (decoded.startsWith('RT_DATA:')) {
      _handleBleResponseLine(decoded.trim());
      return;
    }

    // Per tutti gli altri messaggi (inclusi SYS_RES), usiamo il buffer
    // e aspettiamo il carattere '\n' per gestire messaggi lunghi spezzati.
    _bleRxBuffer += decoded;

    if (_bleRxBuffer.length > _maxBleRxBufferLength) {
      _bleRxBuffer = _bleRxBuffer.substring(
        _bleRxBuffer.length - _maxBleRxBufferLength,
      );
    }

    while (_bleRxBuffer.contains('\n')) {
      final int newlineIndex = _bleRxBuffer.indexOf('\n');
      final String line = _bleRxBuffer.substring(0, newlineIndex).trim();
      _bleRxBuffer = _bleRxBuffer.substring(newlineIndex + 1);

      if (line.isEmpty) continue;
      _handleBleResponseLine(line);
    }
  }

  void _handleBleResponseLine(String line) {
    if (line.isEmpty) return;

    _appendBleLog('RX', line);

    if (line.startsWith('RT_DATA:')) {
      return;
    }

    if (line.startsWith('SYS_RES|')) {
      _handleSystemInfoResponse(line);
      return;
    }
    if (line == 'FILES:BEGIN') { _filesAccum = []; return; }
    if (line.startsWith('FILE:')) {
      _filesAccum.addAll(_parseFilesSection('FILES:${line.substring(5)}'));
      return;
    }
    if (line == 'FILES:END') {
      _managerData = (_managerData ??
          ManagerPageData(sdFree: 'N/A', battery: 'N/A', systemStatus: 'N/A', files: []))
          .copyWith(files: List.of(_filesAccum));
      notifyListeners();
      return;
    }


    if (line.startsWith('SD_INFO|') || line.startsWith('FILES:')) {
      _parseManagerDataResponse(line);
      return;
    }

    // Il firmware Core2 risponde "OK:SETUP_SAVED" (vecchio match: "OK:SET_SETUP")
    if (line.startsWith('OK:SETUP_SAVED') || line.startsWith('OK:SET_SETUP')) {
      _isSetupSynced = true;
      notifyListeners();
    }
  }

  void _appendBleLog(String direction, String rawMessage) {
    final String message = rawMessage.trim();
    if (message.isEmpty) return;
    if (direction == 'RX' && message.startsWith('RT_DATA:')) return;

    final now = DateTime.now();
    final timestamp = '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}';

    _bleSessionLog.add('[$timestamp] $direction $message');

    if (_bleSessionLog.length > _maxBleLogEntries) {
      _bleSessionLog.removeAt(0);
    }
    notifyListeners();
  }

  void clearLog() {
    _bleSessionLog.clear();
    notifyListeners();
  }

  Future<void> startScan() async {
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      throw Exception('Bluetooth is turned off');
    }

    _isScanning = true;
    _scanResults.clear();
    notifyListeners();

    try {
      _scanSubscription?.cancel();
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        _scanResults = results.where((r) {
          final name = r.advertisementData.advName.toLowerCase().replaceAll('_', '');
          return name.contains('shockrecord');
        }).toList();

        _scanResults.sort((a, b) {
          final nameA = a.advertisementData.advName;
          final nameB = b.advertisementData.advName;
          if (nameA == 'ShockRecord_BT' && nameB != 'ShockRecord_BT') return -1;
          if (nameA != 'ShockRecord_BT' && nameB == 'ShockRecord_BT') return 1;
          return nameA.compareTo(nameB);
        });
        notifyListeners();
      });

      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
      await Future.delayed(const Duration(seconds: 5));
    } finally {
      _isScanning = false;
      FlutterBluePlus.stopScan();
      notifyListeners();
    }
  }

  Future<void> connectToDevice(BluetoothDevice device) async {
    try {
      await device.connect(timeout: const Duration(seconds: 15));

      // Save device ID for reconnection after download / app restart
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_device_id', device.remoteId.toString());
        debugPrint('💾 Saved device ID to BleService: ${device.remoteId}');
      } catch (e) {
        debugPrint('Error saving device ID: $e');
      }

      await Future.delayed(const Duration(milliseconds: 500));
      final services = await device.discoverServices();

      BluetoothCharacteristic? writeChar;
      BluetoothCharacteristic? notifyChar;

      for (final service in services) {
        if (service.uuid.toString().toLowerCase() != _serviceUuid) continue;
        for (final characteristic in service.characteristics) {
          final uuid = characteristic.uuid.toString().toLowerCase();
          if (uuid == _rxUuid) writeChar = characteristic;
          if (uuid == _txUuid) notifyChar = characteristic;
        }
      }

      if (writeChar == null || notifyChar == null) throw Exception('BLE characteristics not found');

      await notifyChar.setNotifyValue(true);
      setConnection(device, writeChar, notifyChar);
    } catch (e) {
      debugPrint('Connection error: $e');
      try {
        await device.disconnect();
      } catch (_) {}
      rethrow;
    }
  }

  void _handleSystemInfoResponse(String rawData) {
    final List<String> p = rawData.split('|');
    if (p.length < 8) return;

    final String parsedSystemStatus = _normalizeSystemStatus(p[3]);
    final String parsedBattery = _extractBatteryPercent(p[4]);
    final String parsedSdFree = p[5].trim().isNotEmpty ? _extractSdFreePercent(p[5]) : 'N/A';
    _firmwareVersion = p[1].trim();

    _managerData = ManagerPageData(
      sdFree: parsedSdFree,
      battery: parsedBattery,
      systemStatus: parsedSystemStatus,
      files: _managerData?.files ?? [],
      firmware: _firmwareVersion,
      macAddress: p[2].trim(),
      uptime: p[7].trim(),
      totalFiles: p[6].trim(),
    );
    _sysInfoController.add(_managerData!);
    notifyListeners();
  }

  void _parseManagerDataResponse(String rawData) {
    String parsedSdFree = _managerData?.sdFree ?? 'N/A';
    String parsedBattery = _managerData?.battery ?? 'N/A';
    List<RideFileInfo> parsedFiles = _managerData?.files ?? [];
    String parsedSystemStatus = _managerData?.systemStatus ?? 'N/A';

    final List<String> parts = rawData.contains('|') ? rawData.split('|') : [rawData];

    for (String part in parts) {
      part = part.trim();
      if (part.isEmpty || part == 'SD_INFO') continue;

      if (part.startsWith('SD_FREE:')) {
        parsedSdFree = _extractSdFreePercent(part);
      } else if (part.startsWith('CARICA_BATTERIA:')) {
        parsedBattery = _extractBatteryPercent(part);
      } else if (part.startsWith('STATO_SISTEMA:')) {
        parsedSystemStatus = _normalizeSystemStatus(
          part.replaceFirst('STATO_SISTEMA:', '').trim(),
        );
      } else if (part.startsWith('FILE:')) {
        parsedFiles = _parseFilesSection(part);
      }
    }

    _managerData = (_managerData ??
            ManagerPageData(
              sdFree: 'N/A',
              battery: 'N/A',
              systemStatus: 'N/A',
              files: [],
            ))
        .copyWith(
      sdFree: parsedSdFree,
      battery: parsedBattery,
      systemStatus: parsedSystemStatus,
      files: parsedFiles,
    );
    notifyListeners();
  }

  List<RideFileInfo> _parseFilesSection(String filesPart) {
    final List<RideFileInfo> parsedFiles = [];
    final String filesString = filesPart.replaceFirst('FILES:', '').trim();

    if (filesString == 'NONE' || filesString.isEmpty) {
      return parsedFiles;
    }

    final List<String> fileEntries = filesString.split(';');

    for (final String entry in fileEntries) {
      if (entry.trim().isEmpty) continue;

      final List<String> fileAndMeta = entry.split('#');
      if (fileAndMeta.length < 2) {
        parsedFiles.add(
          RideFileInfo(
            name: entry.trim(),
            date: 'N/A',
            setting: 'N/A',
            duration: 'N/A',
            rawMetadata: '',
          ),
        );
        continue;
      }

      final String fileName = fileAndMeta[0].trim();
      final String fullMetadata = fileAndMeta.sublist(1).join('#').trim();

      String date = 'N/A';
      String rawSetting = '';
      String duration = 'N/A';

      if (fullMetadata.contains('*')) {
        final List<String> starParts = fullMetadata.split('*');
        if (starParts.isNotEmpty) {
          date = starParts[0].trim().isNotEmpty ? starParts[0].trim() : 'N/A';
        }
        if (starParts.length > 1) {
          rawSetting = starParts[1].trim();
        }
        if (starParts.length > 2) {
          duration = starParts[2].trim().isNotEmpty ? starParts[2].trim() : 'N/A';
        }
      } else {
        final int firstComma = fullMetadata.indexOf(',');
        final int lastComma = fullMetadata.lastIndexOf(',');
        if (firstComma != -1 && lastComma != -1 && firstComma != lastComma) {
          date = fullMetadata.substring(0, firstComma).trim();
          duration = fullMetadata.substring(lastComma + 1).trim();
          rawSetting = fullMetadata.substring(firstComma + 1, lastComma).trim();
        } else {
          final List<String> legacyParts = fullMetadata.split(',');
          if (legacyParts.isNotEmpty) {
            date = legacyParts[0].trim().isNotEmpty ? legacyParts[0].trim() : 'N/A';
          }
          if (legacyParts.length > 1) {
            rawSetting = legacyParts[1].trim();
          }
          if (legacyParts.length > 2) {
            duration = legacyParts[2].trim().isNotEmpty ? legacyParts[2].trim() : 'N/A';
          }
        }
      }

      parsedFiles.add(
        RideFileInfo(
          name: fileName,
          date: date.replaceAll(RegExp(r'[,\s]+$'), ''),
          setting: _parseSetupName(rawSetting),
          duration: duration.replaceAll(RegExp(r'[,\s]+$'), ''),
          rawMetadata: rawSetting,
        ),
      );
    }
    return parsedFiles;
  }

  String _parseSetupName(String rawMetadata) {
    final String cleaned = rawMetadata.trim();
    if (cleaned.isEmpty || cleaned == 'N/A') return 'UNKNOWN SETUP';
    try {
      final dynamic decoded = jsonDecode(cleaned);
      if (decoded is Map) {
        final dynamic name = decoded['setup_name'] ?? decoded['bikeSetupName'] ?? decoded['name'];
        if (name != null && name.toString().trim().isNotEmpty) {
          return name.toString().trim();
        }
        return 'UNKNOWN SETUP';
      }
    } catch (_) {
      return cleaned;
    }
    return cleaned;
  }

  String _extractBatteryPercent(String rawValue) {
    String cleaned = rawValue.trim();
    cleaned = cleaned.replaceFirst('CARICA_BATTERIA:', '').trim();
    final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(cleaned);
    return match != null ? '${match.group(1)}%' : cleaned;
  }

  String _extractSdFreePercent(String rawValue) {
    String cleaned = rawValue.trim();
    cleaned = cleaned.replaceFirst('SD_FREE:', '').trim();
    final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(cleaned);
    return match != null ? '${match.group(1)}%' : cleaned;
  }

  String _normalizeSystemStatus(String rawStatus) {
    final s = rawStatus.trim().toUpperCase();
    if (s.isEmpty || s == 'N/A') return 'N/A';
    if (s == 'OK' || s == '0' || s == 'ERR0') return 'OK';
    final errMatch = RegExp(r'ERR\s*[:_-]?\s*(\d+)').firstMatch(s);
    if (errMatch != null) {
      final code = int.tryParse(errMatch.group(1)!);
      if (code != null) return code == 0 ? 'OK' : 'ERR$code';
    }
    final numMatch = RegExp(r'(\d+)').firstMatch(s);
    if (numMatch != null) {
      final code = int.tryParse(numMatch.group(1)!);
      if (code != null) return code == 0 ? 'OK' : 'ERR$code';
    }
    return s;
  }

  void sendMessage(String text) async {
    if (_writeCharacteristic != null) {
      try {
        _appendBleLog('TX', text);
        await _writeCharacteristic!.write(
          utf8.encode('$text\n'),
          withoutResponse: false,
        );
      } catch (e) {
        debugPrint('Error sending BLE: $e');
      }
    }
  }

  void _sendInitialBleCommands() {
    sendMessage(BikeSetup.formatSdInfoCommand());
    if (_activeSetup != null) {
      Future.delayed(const Duration(milliseconds: 300), () {
        sendCurrentBikeSetup();
      });
    }
  }

  void sendCurrentBikeSetup() {
    if (isConnected && _activeSetup != null) {
      final String command = _activeSetup!.toBleSyncCommand();
      sendMessage(command);
      debugPrint("Setup sync sent: $command");
      _isSetupSynced = false; // Will be true when we receive OK:SETUP_SAVED
      Future.delayed(const Duration(seconds: 3), () {
        if (isConnected && !_isSetupSynced && _activeSetup != null) {
          sendMessage(_activeSetup!.toBleSyncCommand());
        }
      });
      notifyListeners();
    }
  }

  /// Riconnette al Core2 dopo il download (BLE spento di proposito sul firmware).
  /// Ritorna true se la connessione è ripristinata e configurata.
  Future<bool> restoreBleConnectionSilently() async {
    if (_bleReconnectInProgress) return false;

    // 1) dispositivo corrente, 2) ultimo noto in memoria, 3) ID salvato su disco
    BluetoothDevice? device = _connectedDevice ?? _reconnectTarget;
    if (device == null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final id = prefs.getString('last_device_id');
        if (id != null && id.isNotEmpty) {
          device = BluetoothDevice.fromId(id);
        }
      } catch (e) {
        debugPrint('[BLE] Unable to read last_device_id: $e');
      }
    }

    if (device == null) {
      _expectedDisconnect = false;
      return false;
    }

    // Se il BLE non è mai caduto (es. download fallito prima dello switch Wi-Fi)
    if (device.isConnected && _writeCharacteristic != null) {
      _expectedDisconnect = false;
      return true;
    }

    _bleReconnectInProgress = true;
    try {
      // Il Core2 impiega ~2-3 s a chiudere il Wi-Fi e rifare initBLE
      await Future.delayed(const Duration(seconds: 2));
      return await _reconnectAndConfigureDevice(device);
    } finally {
      _bleReconnectInProgress = false;
      _expectedDisconnect = false;
    }
  }

  Future<bool> _reconnectAndConfigureDevice(BluetoothDevice device) async {
    for (int attempt = 1; attempt <= 15; attempt++) {
      _reconnectionStatus = 'Attempt $attempt/15...';
      notifyListeners();
      debugPrint('[BLE] Reconnection $attempt/15');
      try {
        try {
          await device.disconnect();
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 500));
        await device.connect(timeout: const Duration(seconds: 8), autoConnect: false);
        await Future.delayed(const Duration(milliseconds: 800));

        // Lo stack BLE del Core2 è stato reinizializzato: scarta la cache GATT
        // (solo Android; su iOS può lanciare eccezione, ignorata).
        try {
          await device.clearGattCache();
        } catch (_) {}

        final services = await device.discoverServices();
        BluetoothCharacteristic? writeChar;
        BluetoothCharacteristic? notifyChar;

        for (final service in services) {
          if (service.uuid.toString().toLowerCase() != _serviceUuid) continue;
          for (final characteristic in service.characteristics) {
            final uuid = characteristic.uuid.toString().toLowerCase();
            if (uuid == _rxUuid) {
              writeChar = characteristic;
            } else if (uuid == _txUuid) {
              notifyChar = characteristic;
            }
          }
        }

        if (writeChar == null || notifyChar == null) throw Exception('BLE characteristics not found');

        await _notifySubscription?.cancel();
        _notifySubscription = null;
        await notifyChar.setNotifyValue(true);

        // setConnection programma già _sendInitialBleCommands dopo 600 ms:
        // non va richiamato di nuovo qui (evita SD_INFO/SET_SETUP duplicati).
        setConnection(device, writeChar, notifyChar);

        _reconnectionStatus = 'Connected';
        notifyListeners();
        debugPrint('[BLE] Reconnection completed');
        return true;
      } catch (e) {
        debugPrint('[BLE] Attempt $attempt failed: $e');
        _reconnectionStatus = 'Attempt $attempt failed. Retrying...';
        notifyListeners();
        try {
          await device.disconnect();
        } catch (_) {}
        await Future.delayed(Duration(milliseconds: 1000 + attempt * 300));
      }
    }

    // Fallimento definitivo: azzera la connessione e fai sparire l'overlay
    debugPrint('[BLE] Reconnection failed');
    _reconnectionStatus = 'Failed';
    notifyListeners();
    setConnection(null, null, null);

    Future.delayed(const Duration(seconds: 3), () {
      if (_reconnectionStatus == 'Failed') {
        _reconnectionStatus = '';
        notifyListeners();
      }
    });
    return false;
  }

  @override
  void dispose() {
    _notifySubscription?.cancel();
    _connectionSubscription?.cancel();
    _pendingDisconnectTimer?.cancel();
    _dataStreamController.close();
    super.dispose();
  }
}
