/// SCOPO: Visualizzare lo stato di connessione e i dati vitali del dispositivo telemetrico nell'intestazione.
/// COSA FA: Mostra il nome della bici attiva, lo stato Bluetooth, il livello della batteria e lo stato della connessione WiFi/SD card.
/// COLLEGATO A: BikeSetup, ManagerPageData, HomeScreen, RecordingScreen.
import 'package:flutter/material.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/models/manager_page_data.dart';


class DeviceStatusHeader extends StatelessWidget {
  final BikeSetup? activeSetup;
  final ManagerPageData? managerData;
  final Animation<double> blinkAnimation;
  final bool showBluetoothIcon;

  const DeviceStatusHeader({
    super.key,
    required this.activeSetup,
    required this.managerData,
    required this.blinkAnimation,
    this.showBluetoothIcon = true,
  });

  Color _getBatteryColor(String batteryStr) {
    final int level = int.tryParse(batteryStr.replaceAll('%', '')) ?? 0;

    if (level >= 75) return Colors.green;
    if (level >= 50) return Colors.orange;
    if (level >= 25) return Colors.redAccent;
    return Colors.red;
  }

  ({String label, Color color}) _parseSystemStatus(String raw) {
    final value = raw.trim();

    if (value.isEmpty || value == 'N/A') {
      return (label: 'N/A', color: Colors.white70);
    }

    final parts = value.split(',');

    if (parts.isEmpty) {
      return (label: value, color: Colors.white70);
    }

    final status = parts[0].trim().toUpperCase();

    if (status == 'OK') {
      return (label: 'OK', color: Colors.green);
    }

    if (status == 'ERR') {
      final code = parts.length > 1 ? parts[1].trim() : '?';
      return (label: 'ERR$code', color: Colors.redAccent);
    }

    return (label: value, color: Colors.white70);
  }

  @override
  Widget build(BuildContext context) {
    final batteryStr = managerData?.battery ?? '0%';
    final sdFree = managerData?.sdFree ?? 'N/A';
    final setupName = activeSetup?.setupName.toUpperCase() ?? 'NO SETUP';
    final systemStatusRaw = managerData?.systemStatus ?? 'N/A';

    final int batteryLevel =
        int.tryParse(batteryStr.replaceAll('%', '')) ?? 0;
    final Color batteryColor = _getBatteryColor(batteryStr);
    final parsedStatus = _parseSystemStatus(systemStatusRaw);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(color: Colors.black),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'SETUP: $setupName',
              style: const TextStyle(
                color: Colors.orange,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            children: [
              batteryLevel < 5
                  ? AnimatedBuilder(
                animation: blinkAnimation,
                builder: (context, child) {
                  return Opacity(
                    opacity: blinkAnimation.value,
                    child: Icon(
                      Icons.battery_alert,
                      color: batteryColor,
                      size: 14,
                    ),
                  );
                },
              )
                  : Icon(
                batteryLevel >= 100
                    ? Icons.battery_full
                    : Icons.battery_std,
                color: batteryColor,
                size: 14,
              ),
              const SizedBox(width: 2),
              Text(
                batteryStr,
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.sd_storage, color: Colors.blue, size: 14),
              const SizedBox(width: 2),
              Text(
                sdFree,
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
              if (showBluetoothIcon) ...[
                const SizedBox(width: 12),
                const Icon(
                  Icons.bluetooth_connected,
                  color: Colors.blue,
                  size: 18,
                ),
              ],
              const SizedBox(width: 12),
              const Icon(Icons.info_outline, color: Colors.orangeAccent, size: 14),
              const SizedBox(width: 4),
              Text(
                parsedStatus.label,
                style: TextStyle(
                  color: parsedStatus.color,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}