/**
 * SCOPO: Schermata per la gestione del dispositivo hardware e dei file.
 * COSA FA: Gestisce la connessione BLE, il download dei file via Wi-Fi dall'ESP32, 
 *          la visualizzazione dei log di telemetria e la manutenzione della memoria SD.
 * COLLEGATO A: BleService, WifiService per la comunicazione, ManagerPageData per i dati.
 */
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shockrecord/services/wifi_service.dart';
import 'package:shockrecord/services/ble_service.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/models/manager_page_data.dart';
import 'package:shockrecord/utils/device_status_header.dart';
import 'package:provider/provider.dart';
import 'package:shockrecord/services/csv_import_service.dart';

class ManagerScreen extends StatefulWidget {
  final BikeSetup? activeSetup;
  final Function(String) onSendBleCommand;

  const ManagerScreen({
    super.key,
    this.activeSetup,
    required this.onSendBleCommand,
  });

  @override
  State<ManagerScreen> createState() => _ManagerScreenState();
}

class _LocalDownloadResult {
  final bool success;
  final String fileName;
  final int receivedBytes;
  final int? expectedBytes;
  final String? errorMessage;

  const _LocalDownloadResult({
    required this.success,
    required this.fileName,
    required this.receivedBytes,
    required this.expectedBytes,
    this.errorMessage,
  });
}

class _EndResponseResult {
  final bool success;
  final int statusCode;
  final String body;

  const _EndResponseResult({
    required this.success,
    required this.statusCode,
    required this.body,
  });
}

class _ManagerScreenState extends State<ManagerScreen> with SingleTickerProviderStateMixin {
  late AnimationController _blinkController;

  bool _isDownloading = false;
  String? _downloadingFileName;
  String _downloadStatusText = 'Ready';

  int _receivedDownloadBytes = 0;
  int? _expectedDownloadBytes;

  @override
  void initState() {
    super.initState();
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _blinkController.dispose();
    super.dispose();
  }

  void _setDownloadStatus(String text) {
    if (!mounted) return;
    setState(() {
      _downloadStatusText = text;
    });
  }

  void _sendMessage(String text) {
    widget.onSendBleCommand(text);
  }

  Future<void> _startScan() async {
    final ble = BleService.instance;
    try {
      await ble.startScan();
    } catch (e) {
      _showSnackBar('Scan error: $e', Colors.red);
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    final ble = BleService.instance;
    try {
      await ble.connectToDevice(device);
      _showSnackBar('Connected!', Colors.green);
    } catch (e) {
      _showSnackBar('Connection error: $e', Colors.red);
    }
  }

  Future<void> downloadFile(String fileName) async {
    if (_isDownloading) return;

    final ble = BleService.instance;

    setState(() {
      _isDownloading = true;
      _downloadingFileName = fileName;
      _downloadStatusText = 'Sending DOWNLOAD command...';
      _receivedDownloadBytes = 0;
      _expectedDownloadBytes = null;
    });
    
    final Completer<bool> completer = Completer<bool>();
    StreamSubscription? tempSub;

    try {
      debugPrint('🚀 START DOWNLOAD: $fileName');

      tempSub = ble.broadcastStream.listen((Uint8List data) {
        final msg = utf8.decode(data).trim();
        debugPrint('BLE recv: $msg');

        if (!completer.isCompleted) {
          final normalized = msg.toUpperCase().trim();
          if (normalized.contains('OK:WIFI_STARTING') || normalized.contains('OK:WIFI_READY')) {
            completer.complete(true);
          } else if (normalized.startsWith('ERR:')) {
            completer.complete(false);
          }
        }
      });

      await Future.delayed(const Duration(milliseconds: 120));
      ble.beginExpectedDisconnect();            // <-- nuovo
      _sendMessage('DOWNLOAD:$fileName');

      bool wifiReady;
      try {
        wifiReady = await completer.future.timeout(const Duration(seconds: 10));
      } on TimeoutException {
        wifiReady = false;
      }

      await tempSub.cancel();

      if (!wifiReady) throw Exception('The device did not start Wi-Fi.');

      _setDownloadStatus('The device is starting Wi-Fi. Please wait...');
      await Future.delayed(const Duration(seconds: 4));

      _setDownloadStatus('Device Wi-Fi ready. Switching network...');
      final bool wifiConnected = await WifiService.instance.connectToDeviceWifi(
        onStatusUpdate: _setDownloadStatus,
        context: context,
      );
      if (!wifiConnected) throw Exception('Unable to connect to device Wi-Fi.');

      await Future.delayed(const Duration(seconds: 2));
      final bool httpReady = await WifiService.instance.waitForEspHttpReady();
      if (!httpReady) throw Exception('Device HTTP server not responding.');

      _setDownloadStatus('Download in progress...');
      final localResult = await _downloadFileHttpStreaming(fileName);

      if (!localResult.success) throw Exception(localResult.errorMessage ?? 'Download failed.');

      _setDownloadStatus('Download completed. Confirming archival on device...');
      final endResult = await _confirmDownloadOnCore2();

      if (endResult.success) {
        _setDownloadStatus('File archived by device.');
        _showSnackBar('✅ $fileName downloaded and archived!', Colors.green);
      } else {
        final String errorMsg = _mapEndErrorToMessage(endResult.statusCode, endResult.body);
        _showSnackBar('File saved, but: $errorMsg', Colors.orange);
      }
    } catch (e) {
      debugPrint('💥 DOWNLOAD FAILED: $e');
      _showSnackBar('❌ Download failed: $e', Colors.red);
    } finally {
      await tempSub?.cancel();
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadingFileName = null;
          _downloadStatusText = 'Ready';
        });
      }

      debugPrint('📡 Download process finished. Restoring BLE...');
      final bool restored = await ble.restoreBleConnectionSilently();
      if (restored) {
        _sendMessage('SYNC');
      }
    }
  }

  Future<_LocalDownloadResult> _downloadFileHttpStreaming(String fileName) async {
    final http.Client client = http.Client();
    RandomAccessFile? rasFile;
    String? tempPath;
    String? finalPath;

    try {
      final uri = Uri.parse('http://${WifiService.host}/download');
      final request = http.Request('GET', uri);
      final response = await client.send(request).timeout(const Duration(seconds: 60));

      if (response.statusCode != 200) {
        return _LocalDownloadResult(
          success: false, fileName: fileName, receivedBytes: 0, expectedBytes: null,
          errorMessage: 'Download rejected by device (status ${response.statusCode}).',
        );
      }

      final int? contentLength = response.contentLength;
      _expectedDownloadBytes = contentLength;
      _receivedDownloadBytes = 0;

      final dir = await getApplicationDocumentsDirectory();
      tempPath = '${dir.path}/$fileName.part';
      finalPath = '${dir.path}/$fileName';

      final tempFile = File(tempPath);
      rasFile = await tempFile.open(mode: FileMode.write);

      await for (final List<int> chunk in response.stream) {
        await rasFile.writeFrom(chunk);
        _receivedDownloadBytes += chunk.length;
        if (mounted) {
          setState(() {
            _downloadStatusText = 'Download: $_receivedDownloadBytes / ${contentLength ?? '?'} bytes';
          });
        }
      }

      await rasFile.flush();
      await rasFile.close();
      rasFile = null;

      if (contentLength != null && _receivedDownloadBytes != contentLength) {
        try { await tempFile.delete(); } catch (_) {}
        return _LocalDownloadResult(
          success: false, fileName: fileName, receivedBytes: _receivedDownloadBytes, expectedBytes: contentLength,
          errorMessage: 'Incomplete download.',
        );
      }

      // Sanitizzazione del file scaricato per rimuovere artefatti hardware (es. virgole in coda)
      try {
        final rawContent = await tempFile.readAsString();
        final sanitizedContent = CsvImportService.sanitize(rawContent);
        await tempFile.writeAsString(sanitizedContent);
      } catch (e) {
        debugPrint('Sanitization failed for $fileName: $e');
      }

      tempFile.renameSync(File(finalPath).path);
      return _LocalDownloadResult(success: true, fileName: fileName, receivedBytes: _receivedDownloadBytes, expectedBytes: contentLength);
    } catch (e) {
      if (rasFile != null) { try { await rasFile.flush(); await rasFile.close(); } catch (_) {} }
      if (tempPath != null) { try { await File(tempPath).delete(); } catch (_) {} }
      return _LocalDownloadResult(success: false, fileName: fileName, receivedBytes: _receivedDownloadBytes, expectedBytes: _expectedDownloadBytes, errorMessage: 'Error: $e');
    } finally {
      client.close();
    }
  }

  Future<_EndResponseResult> _confirmDownloadOnCore2() async {
    try {
      final r = await http.get(Uri.parse('http://${WifiService.host}/end')).timeout(const Duration(seconds: 5));
      return _EndResponseResult(success: r.statusCode == 200 && r.body.trim() == 'END_OK', statusCode: r.statusCode, body: r.body.trim());
    } catch (e) {
      return _EndResponseResult(success: false, statusCode: 0, body: 'ERROR: $e');
    }
  }

  String _mapEndErrorToMessage(int statusCode, String body) {
    final String b = body.trim().toUpperCase();
    if (statusCode == 400 && b == 'NO_FILE_SELECTED') return 'no file selected on device.';
    if (statusCode == 409 && b == 'DOWNLOAD_NOT_COMPLETED') return 'device does not consider download completed.';
    if (statusCode == 500 && b == 'SD_NOT_AVAILABLE') return 'device SD card not available.';
    if (statusCode == 500 && b == 'MOVE_FAILED') return 'file move on device failed.';
    if (statusCode == 500 && b == 'CANNOT_REMOVE_IMPORTED_FILE') return 'device could not update Imported folder.';
    if (statusCode == 503 && b == 'SERVER_NOT_READY') return 'device server not ready.';
    return 'archival not confirmed ($statusCode $body).';
  }

  Future<void> _deleteFile(String fileName) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text('CONFIRM DELETE', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
          content: Text('Are you sure you want to permanently delete "$fileName"?', style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('CANCEL', style: TextStyle(color: Colors.grey))),
            ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.of(context).pop(true), child: const Text('OK', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
          ],
        );
      },
    );

    if (confirm == true) {
      _sendMessage('DELETE:$fileName');
      _showSnackBar('File "$fileName" deleted', Colors.redAccent);
    }
  }

  void _refreshFileList() {
    _sendMessage('SYNC');
    _showSnackBar('Syncing files...', Colors.orange);
  }

  void _showSnackBar(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color, duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BleService>(
      builder: (context, ble, child) {
        if (!ble.isConnected && !_isDownloading) {
          return _buildScanPrompt(ble);
        }

        return Scaffold(
          backgroundColor: Colors.white,
          body: Stack(
            children: [
              Column(
                children: [
                  DeviceStatusHeader(
                    activeSetup: widget.activeSetup,
                    managerData: ble.managerData,
                    blinkAnimation: _blinkController,
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('TELEMETRY LOGS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.blueGrey)),
                        IconButton(icon: const Icon(Icons.refresh, size: 20), onPressed: _isDownloading ? null : _refreshFileList),
                      ],
                    ),
                  ),
                  Expanded(child: _buildFileTable(ble.managerData?.files ?? [])),
                ],
              ),
              if (_isDownloading || ble.reconnectionStatus.isNotEmpty && ble.reconnectionStatus != 'Connected') 
                _buildDownloadOverlay(ble.reconnectionStatus),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDownloadOverlay(String? reconStatus) {
    return Container(
      color: Colors.black.withValues(alpha: 0.35),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(height: 16),
              Text(_isDownloading ? 'Downloading CSV' : 'Reconnecting...', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              if (_isDownloading && _downloadingFileName != null)
                Text(_downloadingFileName!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
              const SizedBox(height: 10),
              Text(_isDownloading ? _downloadStatusText : (reconStatus ?? ''), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFileTable(List<RideFileInfo> files) {
    if (files.isEmpty) {
      return const Center(child: Text('No files found on SD card.\nSync to refresh.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)));
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final f = files[index];
        final bool isCurrentDownload = _isDownloading && _downloadingFileName == f.name;

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          elevation: 0.5,
          shape: RoundedRectangleBorder(side: BorderSide(color: Colors.grey.shade100), borderRadius: BorderRadius.circular(8)),
          child: ListTile(
            dense: true,
            title: Text(f.name.replaceAll('.csv', ''), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Date: ${f.date} • Setup: ${f.setting}', style: const TextStyle(fontSize: 10)),
                if (f.duration.isNotEmpty) Text('Duration: ${f.duration}', style: const TextStyle(fontSize: 10, color: Colors.blueGrey)),
                if (isCurrentDownload) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Downloading...', style: TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold))),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(icon: isCurrentDownload ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cloud_download_outlined, color: Colors.blue, size: 20), onPressed: _isDownloading ? null : () => downloadFile(f.name)),
                IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20), onPressed: _isDownloading ? null : () => _deleteFile(f.name)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildScanPrompt(BleService ble) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.bluetooth_searching, size: 60, color: Colors.orange),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: ble.isScanning ? null : _startScan,
            style: ElevatedButton.styleFrom(backgroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15)),
            child: Text(ble.isScanning ? 'SEARCHING...' : 'CONNECT TO SHOCKRECORD'),
          ),
          const SizedBox(height: 20),
          if (ble.scanResults.isNotEmpty)
            ...ble.scanResults.map((r) {
              final bool isShockBT = r.advertisementData.advName == 'ShockRecord_BT';
              return ListTile(
                leading: Icon(isShockBT ? Icons.bluetooth_connected : Icons.bluetooth, color: isShockBT ? Colors.green : Colors.orange),
                title: Text(r.device.platformName.isEmpty ? 'Unknown Device' : r.device.platformName, style: TextStyle(fontWeight: isShockBT ? FontWeight.bold : FontWeight.normal, color: isShockBT ? Colors.green[800] : Colors.black87)),
                subtitle: Text(r.device.remoteId.toString()),
                trailing: const Icon(Icons.link, color: Colors.orange),
                onTap: () => _connectToDevice(r.device),
              );
            }),
        ],
      ),
    );
  }
}
