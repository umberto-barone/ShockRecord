/*
  * SCOPO: Gestione della connessione Wi-Fi al dispositivo ShockRecord per il download rapido dei dati.
  * COSA FA: Tenta la connessione automatica all'Access Point del dispositivo, gestisce il fallback manuale
  *         tramite dialoghi UI e verifica la disponibilità del server HTTP sull'ESP32.
  * COLLEGATO A: Utilizzato da ManagerScreen durante la procedura di download dei file di telemetria.
  */

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:plugin_wifi_connect/plugin_wifi_connect.dart';
import 'package:app_settings/app_settings.dart';

class WifiService {
  static final WifiService instance = WifiService._internal();
  WifiService._internal();

  static const String ssid = 'ShockRecord_WiFi';
  static const String password = 'ShockRecord';
  static const String host = '192.168.4.1';

  Future<bool> connectToDeviceWifi({
    required Function(String) onStatusUpdate,
    required BuildContext context,
  }) async {
    onStatusUpdate('Connecting to ShockRecord WiFi...');
    debugPrint('Connecting to WiFi SSID $ssid');

    // Helper to remove quotes introduced by Android on SSID
    String cleanSsid(String? rawSsid) {
      return rawSsid?.replaceAll('"', '').trim() ?? '';
    }

    try {
      final String currentSsid = cleanSsid(await PluginWifiConnect.ssid);
      debugPrint('Current SSID before connect: $currentSsid');

      if (currentSsid == ssid) {
        debugPrint('Already connected to ShockRecord WiFi');
        return true;
      }
    } on PlatformException catch (e) {
      debugPrint('Unable to read current SSID: $e');
    }

    // AUTOMATIC ATTEMPT
    bool autoConnected = false;
    for (int attempt = 1; attempt <= 2; attempt++) {
      onStatusUpdate('Connecting to AP (Attempt $attempt/2)...');
      try {
        await PluginWifiConnect.connectToSecureNetwork(
          ssid,
          password,
          saveNetwork: true,
        );
      } catch (e) {
        debugPrint('WiFi connect error: $e');
      }

      // Polling to verify
      for (int i = 0; i < 10; i++) {
        await Future.delayed(const Duration(seconds: 1));
        try {
          final String currentSsid = cleanSsid(await PluginWifiConnect.ssid);
          if (currentSsid == ssid) {
            autoConnected = true;
            break;
          }
        } catch (e) {
          debugPrint('SSID poll error: $e');
        }
        if (autoConnected) break;
      }

      if (autoConnected) {
        onStatusUpdate('WiFi connected. Starting HTTP transfer...');
        return true;
      }
    }

    // MANUAL FALLBACK
    onStatusUpdate('Auto-connect blocked. Action required.');
    
    bool userConfirmed = false;
    if (context.mounted) {
      userConfirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return AlertDialog(
            backgroundColor: Colors.grey[900],
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            title: const Row(
              children: [
                Icon(Icons.wifi_password, color: Colors.orange),
                SizedBox(width: 10),
                Text('Action Required', style: TextStyle(color: Colors.orange, fontSize: 20)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Android blocked the automatic connection.\n\n'
                      '1. Open WiFi settings.\n'
                      '2. Tap the network $ssid.\n'
                      '3. If asked to keep the connection, tap YES.\n\n'
                      'Come back here when connected.',
                  style: TextStyle(color: Colors.white, fontSize: 16, height: 1.4),
                ),
                const SizedBox(height: 20),
                Center(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.settings, color: Colors.white),
                    label: const Text('Open WiFi Settings', style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueGrey,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onPressed: () {
                      AppSettings.openAppSettings(type: AppSettingsType.wifi);
                    },
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
                onPressed: () => Navigator.of(context).pop(false),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.black,
                  elevation: 0,
                ),
                child: const Text('DONE, I AM CONNECTED!', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          );
        },
      ) ?? false;
    }

    if (userConfirmed) {
      onStatusUpdate('Verifying manual connection...');
      for (int i = 0; i < 8; i++) {
        await Future.delayed(const Duration(seconds: 1));
        try {
          final String currentSsid = cleanSsid(await PluginWifiConnect.ssid);
          if (currentSsid == ssid) {
            if (await isReallyOnShockRecordNetwork()) {
              onStatusUpdate('WiFi verified. Starting HTTP transfer...');
              return true;
            }
          }
        } catch (e) {
          debugPrint('Manual verification error: $e');
        }
      }
      if (await isReallyOnShockRecordNetwork()) {
        onStatusUpdate('WiFi verified by HTTP. Starting transfer...');
        return true;
      }
    }

    return false;
  }

  Future<bool> isReallyOnShockRecordNetwork() async {
    try {
      final r = await http
          .get(Uri.parse('http://$host/ping'))
          .timeout(const Duration(seconds: 2));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> waitForEspHttpReady() async {
    for (int attempt = 1; attempt <= 10; attempt++) {
      try {
        final r = await http
            .get(Uri.parse('http://$host/ping'))
            .timeout(const Duration(seconds: 2));
        if (r.statusCode == 200) return true;
      } catch (_) {}
      await Future.delayed(const Duration(seconds: 1));
    }
    return false;
  }
}
