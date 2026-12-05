/**
 * SCOPO: Schermata per la calibrazione dei sensori e la misurazione del SAG statico.
 * COSA FA: Guida l'utente nel processo di azzeramento dei sensori e nel calcolo del SAG, inviando i comandi di calibrazione via Bluetooth all'hardware.
 * COLLEGATO A: BleService, BikeSetupManager, DeviceStatusHeader.
 */
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/models/manager_page_data.dart';
import 'package:shockrecord/services/bike_setup_manager.dart';
import 'package:shockrecord/services/ble_service.dart';
import 'package:shockrecord/utils/device_status_header.dart';

class CalibrationSagScreen extends StatefulWidget {
  final BikeSetup? activeSetup;
  final ManagerPageData? managerData;

  const CalibrationSagScreen({
    super.key,
    this.activeSetup,
    this.managerData,
  });

  @override
  State<CalibrationSagScreen> createState() => _CalibrationSagScreenState();
}

class _CalibrationSagScreenState extends State<CalibrationSagScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _blinkController;

  double _forkTargetSagPercent = 25.0;
  double _shockTargetSagPercent = 30.0;

  @override
  void initState() {
    super.initState();

    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!BikeSetupManager.instance.canCalculateSag) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "No current bike setup selected. Real-time telemetry is available, but SAG values require a bike setup.",
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 5),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _blinkController.dispose();
    super.dispose();
  }

  Color _getSagStatusColor(double currentMm, double targetMm) {
    final diff = (currentMm - targetMm).abs();

    if (diff <= 1.0 && currentMm > 0) return Colors.green;
    if (diff <= 5.0 && currentMm > 0) return Colors.orange;
    return Colors.red;
  }

  void _showSnackBar(String msg, Color color) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bleService = Provider.of<BleService>(context);
    final bool showScanPrompt = !bleService.isConnected;

    if (showScanPrompt) {
      return _buildScanPrompt(bleService);
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          DeviceStatusHeader(
            activeSetup: widget.activeSetup,
            managerData: bleService.managerData,
            blinkAnimation: _blinkController,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _buildLiveSection(bleService),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveSection(BleService bleService) {
    final bool canCalculateSag = BikeSetupManager.instance.canCalculateSag;

    final double maxForkTravel = widget.activeSetup?.maxForkTravel ?? 170.0;
    final double maxShockTravel = widget.activeSetup?.maxShockTravel ?? 65.0;

    final double forkTargetSagMM =
        (maxForkTravel * _forkTargetSagPercent) / 100.0;
    final double shockTargetSagMM =
        (maxShockTravel * _shockTargetSagPercent) / 100.0;

    return StreamBuilder<Uint8List>(
      stream: bleService.broadcastStream,
      builder: (context, snapshot) {
        double forkCurrentVal = 0.0;
        double shockCurrentVal = 0.0;

        if (snapshot.hasData && snapshot.data != null) {
          try {
            // Aggiungiamo '!' perché snapshot.data non è nullo qui
            final String raw = utf8.decode(snapshot.data!).trim();

            if (raw.startsWith('RT_DATA:')) {
              final payload = raw.split(':');
              final valuesPart = payload.length > 1 ? payload[1].trim() : '';
              final values = valuesPart.split('|');

              if (values.length >= 2) {
                forkCurrentVal = double.tryParse(values[0].trim()) ?? 0.0;
                shockCurrentVal = double.tryParse(values[1].trim()) ?? 0.0;
              }
            }
          } catch (e) {
            debugPrint('Parsing Error: $e');
          }
        }

        return Column(
          children: [
            Expanded(
              child: Opacity(
                opacity: canCalculateSag ? 1.0 : 0.3,
                child: _buildSagSection(
                  title: 'Fork',
                  currentVal: forkCurrentVal,
                  maxTravel: maxForkTravel,
                  targetSagPercent: _forkTargetSagPercent,
                  targetSagMm: forkTargetSagMM,
                  onDecrement: canCalculateSag
                      ? () => setState(() {
                    _forkTargetSagPercent =
                        (_forkTargetSagPercent - 1).clamp(15.0, 35.0);
                  })
                      : null,
                  onIncrement: canCalculateSag
                      ? () => setState(() {
                    _forkTargetSagPercent =
                        (_forkTargetSagPercent + 1).clamp(15.0, 35.0);
                  })
                      : null,
                  onSagChanged: canCalculateSag
                      ? (v) => setState(() => _forkTargetSagPercent = v)
                      : null,
                ),
              ),
            ),
            Expanded(
              child: Opacity(
                opacity: canCalculateSag ? 1.0 : 0.3,
                child: _buildSagSection(
                  title: 'Shock',
                  currentVal: shockCurrentVal,
                  maxTravel: maxShockTravel,
                  targetSagPercent: _shockTargetSagPercent,
                  targetSagMm: shockTargetSagMM,
                  onDecrement: canCalculateSag
                      ? () => setState(() {
                    _shockTargetSagPercent =
                        (_shockTargetSagPercent - 1).clamp(15.0, 35.0);
                  })
                      : null,
                  onIncrement: canCalculateSag
                      ? () => setState(() {
                    _shockTargetSagPercent =
                        (_shockTargetSagPercent + 1).clamp(15.0, 35.0);
                  })
                      : null,
                  onSagChanged: canCalculateSag
                      ? (v) => setState(() => _shockTargetSagPercent = v)
                      : null,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSagSection({
    required String title,
    required double currentVal,
    required double maxTravel,
    required double targetSagPercent,
    required double targetSagMm,
    required VoidCallback? onDecrement,
    required VoidCallback? onIncrement,
    required ValueChanged<double>? onSagChanged,
  }) {
    final double currentPercent = maxTravel > 0
        ? ((currentVal / maxTravel) * 100).clamp(0.0, 100.0)
        : 0.0;

    final Color statusColor = _getSagStatusColor(currentVal, targetSagMm);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: AbsorbPointer(
        absorbing: onSagChanged == null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$title SECTION',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'LIVE TRAVEL',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        currentVal.toStringAsFixed(0),
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                      const Text(
                        'mm',
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                  _buildSagCircle(
                    currentVal: currentVal,
                    maxTravel: maxTravel,
                    targetMM: targetSagMm,
                    statusColor: statusColor,
                    currentPercent: currentPercent,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TARGET SAG: ${targetSagPercent.toInt()}%',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '(${targetSagMm.toStringAsFixed(1)} mm)',
                  style: const TextStyle(
                    color: Colors.blueGrey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                IconButton(
                  onPressed: onDecrement,
                  icon: const Icon(Icons.remove_circle_outline),
                  color: Colors.orange,
                  tooltip: 'Decrease SAG',
                ),
                Expanded(
                  child: Slider(
                    value: targetSagPercent,
                    min: 15.0,
                    max: 35.0,
                    divisions: 20,
                    label: '${targetSagPercent.toInt()}%',
                    activeColor: Colors.orange,
                    onChanged: onSagChanged,
                  ),
                ),
                IconButton(
                  onPressed: onIncrement,
                  icon: const Icon(Icons.add_circle_outline),
                  color: Colors.orange,
                  tooltip: 'Increase SAG',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSagCircle({
    required double currentVal,
    required double maxTravel,
    required double targetMM,
    required Color statusColor,
    required double currentPercent,
  }) {
    final double currentPerc =
    maxTravel > 0 ? (currentVal / maxTravel).clamp(0.0, 1.0) : 0.0;

    final double targetPerc =
    maxTravel > 0 ? (targetMM / maxTravel).clamp(0.0, 1.0) : 0.0;

    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: 90,
          height: 90,
          child: CircularProgressIndicator(
            value: currentPerc,
            strokeWidth: 10,
            color: statusColor,
            backgroundColor: Colors.grey.shade200,
          ),
        ),
        SizedBox(
          width: 105,
          height: 105,
          child: CircularProgressIndicator(
            value: targetPerc,
            strokeWidth: 2,
            color: Colors.black12,
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${currentPercent.toInt()}%',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
            const Text(
              'ACTUAL',
              style: TextStyle(
                fontSize: 8,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildScanPrompt(BleService bleService) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.bluetooth_searching,
            size: 60,
            color: Colors.orange,
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: bleService.isScanning
                ? null
                : () async {
              try {
                await bleService.startScan();
              } catch (e) {
                _showSnackBar(e.toString(), Colors.redAccent);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(
                horizontal: 30,
                vertical: 15,
              ),
            ),
            child: Text(
              bleService.isScanning ? 'SEARCHING...' : 'CONNECT TO SHOCKRECORD',
            ),
          ),
          const SizedBox(height: 20),
          if (bleService.scanResults.isNotEmpty)
            ...bleService.scanResults.map(
                  (r) => ListTile(
                title: Text(
                  r.device.platformName.isEmpty
                      ? 'Unknown Device'
                      : r.device.platformName,
                ),
                subtitle: Text(r.device.remoteId.toString()),
                trailing: const Icon(Icons.link, color: Colors.orange),
                onTap: () async {
                  try {
                    await bleService.connectToDevice(r.device);
                    _showSnackBar('Connected!', Colors.green);
                  } catch (e) {
                    _showSnackBar('Connection error: $e', Colors.red);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}
