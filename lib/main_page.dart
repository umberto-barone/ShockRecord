/**
 * SCOPO: Gestione della navigazione principale e del layout di base (Scaffold, Drawer, BottomBar).
 * COSA FA: Coordina il passaggio tra le varie schermate dell'app, gestisce il menù laterale (Drawer) 
 *          con le funzioni hardware e la barra di navigazione inferiore.
 * COLLEGATO A: Tutti i file in lib/screens, BleService per lo stato hardware, BikeSetupManager.
 */
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Necessario per SystemNavigator
import 'package:provider/provider.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/screens/home_screen.dart';
import 'package:shockrecord/screens/setting_screen.dart';
import 'package:shockrecord/screens/bike_setup_screen.dart';
import 'package:shockrecord/screens/manager_screen.dart';
import 'package:shockrecord/screens/calibration_sag_screen.dart';
import 'package:shockrecord/screens/analysis_screen.dart';
import 'package:shockrecord/screens/help_guide_screen.dart';
import 'package:shockrecord/services/ble_service.dart';
import 'package:shockrecord/services/bike_setup_manager.dart';
import 'package:shockrecord/services/csv_import_service.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class CompactShockRecordDrawerHeader extends StatelessWidget {
// ...
  const CompactShockRecordDrawerHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Container(
      color: Colors.black,
      padding: EdgeInsets.fromLTRB(16, topPadding + 8, 16, 10),
      child: const Align(
        alignment: Alignment.bottomLeft,
        child: Text(
          'SHOCK RECORD',
          style: TextStyle(
            color: Colors.orange,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class _MainPageState extends State<MainPage> {
  final BleService _bleService = BleService.instance;

  int _selectedIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  BikeSetup? _activeSetup;
  bool _isSetupSynced = false;

  String? _selectedAnalysisFileName;
  String? _selectedCsvPreview;

  bool get _hasCsvPreview => _selectedAnalysisFileName != null && _selectedCsvPreview != null && _selectedCsvPreview!.isNotEmpty;

  void _showBleLogDialog() {
// ...
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          title: const Row(
            children: [
              Icon(Icons.receipt_long, color: Colors.orange),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'BLE SESSION LOG',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(dialogContext).size.height * 0.65,
            child: _bleService.bleSessionLog.isEmpty
                ? const Center(
                    child: Text(
                      'No log messages in current BLE session.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  )
                : SingleChildScrollView(
                    child: SelectableText(
                      _bleService.bleSessionLog.join('\n'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                _bleService.clearLog();
                Navigator.of(dialogContext).pop();
              },
              child: const Text(
                'CLEAR',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(
                'CLOSE',
                style: TextStyle(color: Colors.orange),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _bleService.addListener(_onBleServiceChanged);
    _initManagers();
  }

  void _onBleServiceChanged() {
    if (mounted) {
      setState(() {
        _isSetupSynced = _bleService.isSetupSynced;
        _activeSetup = BikeSetupManager.instance.activeSetup;
      });
    }
  }

  Future<void> _initManagers() async {
    await BikeSetupManager.instance.init();
    if (!mounted) return;

    setState(() {
      _activeSetup = BikeSetupManager.instance.activeSetup;
      _bleService.setActiveSetup(_activeSetup);
    });
  }

  @override
  void dispose() {
    _bleService.removeListener(_onBleServiceChanged);
    super.dispose();
  }


  /// Invia un comando testuale all'on-board device
  void _sendMessage(String text) {
    _bleService.sendMessage(text);
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
      _activeSetup = BikeSetupManager.instance.activeSetup;
      _bleService.setActiveSetup(_activeSetup);
    });
  }

  /// Dialogo di conferma per chiudere l'app
  Future<void> _showAboutDialog() async {
    String changelog = "No changelog available.";
    try {
      String fullContent = await rootBundle.loadString('CHANGELOG.md');
      List<String> lines = fullContent.split('\n');
      changelog = lines.take(50).join('\n');
      if (lines.length > 50) {
        changelog += "\n\n... (mostrate le prime 50 righe)";
      }
    } catch (e) {
      debugPrint("Errore caricamento changelog: $e");
    }

    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Row(
            children: [
              Icon(Icons.info_outline, color: Colors.orange),
              SizedBox(width: 10),
              Text('ABOUT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Consumer<BleService>(
                  builder: (context, ble, child) => Text(
                    'App Version: ${ble.appVersion}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 15),
                const Text('CHANGELOG:',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange, fontSize: 12)),
                const SizedBox(height: 5),
                Container(
                  width: double.maxFinite,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Text(
                    changelog,
                    style: const TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: Colors.white60,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(color: Colors.white24),
                const SizedBox(height: 10),
                const Center(
                  child: Text(
                    'Umberto Barone (c) 2026',
                    style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('CLOSE', style: TextStyle(color: Colors.orange)),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleCsvImport() async {
    final result = await CsvImportService.importCsv();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success ? Colors.green : Colors.red,
        ),
      );
      if (result.success) {
        // If we are already on the analysis screen, we might need to refresh it.
        // Since we're using a simple index-based navigation, we just switch to it.
        setState(() {
          _selectedIndex = 5;
        });
      }
    }
  }

  Future _showExitDialog() async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text('EXIT APP', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
          content: const Text('Are you sure you want to close ShockRecord?', style: TextStyle(color: Colors.white70)),
          actions: [
            TextButton(child: const Text('CANCEL', style: TextStyle(color: Colors.grey)), onPressed: () => Navigator.of(context).pop()),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
              child: const Text('EXIT', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
              onPressed: () => SystemNavigator.pop(),
            ),
          ],
        );
      },
    );
  }

  // Funzione di utilità per creare righe di testo nel popup
  Widget _buildInfoRow(String label, String value, {Color valueColor = Colors.white70}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          Text(value, style: TextStyle(color: valueColor, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  void _showClearSDConfirmDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Clear SD Card?"),
        content: const Text("All recorded ride files will be permanently deleted."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
          TextButton(
              onPressed: () {
                _sendMessage('CLEAR_SD');
                Navigator.pop(context); // Chiude il dialogo
                Navigator.pop(context); // Chiude il drawer
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Memory clear command sent'), backgroundColor: Colors.red));
              },
              child: const Text("CLEAR EVERYTHING", style: TextStyle(color: Colors.red))),
        ],
      ),
    );
  }

  void _showCsvPreviewDialog() {
    if (!_hasCsvPreview) return;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(dialogContext).size.height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'VIEW CSV',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _selectedAnalysisFileName ?? '',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.blueGrey,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      _selectedCsvPreview ?? '',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Questa funzione recupera i dati dal servizio BLE e li mostra in un dialogo reattivo
  void _showSystemInfoDialog() {
    // Inviamo il comando per richiedere i dati aggiornati alla ESP32
    _bleService.sendMessage('SYSTEM_INFO');

    showDialog(
      context: context,
      builder: (BuildContext context) {
        // Usiamo Consumer per rendere il dialogo reattivo ai dati in arrivo
        return Consumer<BleService>(
          builder: (context, ble, child) {
            final data = ble.managerData;
            
            return AlertDialog(
              backgroundColor: Colors.grey[900],
              title: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.orange),
                  SizedBox(width: 10),
                  Text(
                    "SYSTEM INFO",
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildSystemInfoRow("Firmware Version", data?.firmware ?? "Reading..."),
                    _buildSystemInfoRow("MAC Address", data?.macAddress ?? "Reading..."),
                    _buildSystemInfoRow("System Status", data?.systemStatus ?? "Reading..."),
                    _buildSystemInfoRow("Battery Level", data?.battery ?? "Reading..."),
                    _buildSystemInfoRow("SD Free Space", data?.sdFree ?? "Reading..."),
                    _buildSystemInfoRow("Files Saved", data?.totalFiles ?? "0"),
                    _buildSystemInfoRow("Uptime", data?.uptime ?? "0 min"),

                    const SizedBox(height: 20),
                    const Divider(color: Colors.white24),
                    const Text(
                      "Data is updated via Bluetooth Low Energy",
                      style: TextStyle(color: Colors.grey, fontSize: 10, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("CLOSE", style: TextStyle(color: Colors.orange)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Funzione helper per creare righe di testo stilizzate (Key: Value)
  Widget _buildSystemInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace', // Usiamo un font tecnico per i dati
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerSubItem({required IconData icon, required String title, required VoidCallback onTap, Color color = Colors.orangeAccent}) {
    return Padding(
      padding: const EdgeInsets.only(left: 16.0),
      child: ListTile(
        dense: true,
        leading: Icon(icon, size: 20, color: color),
        title: Text(title, style: const TextStyle(fontSize: 13)),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bleService = Provider.of<BleService>(context);

    List<Widget> widgetOptions = [
      HomeScreen(
        isConnected: bleService.isConnected,
        onNavigate: _onItemTapped,
        activeSetup: _activeSetup,
        isSetupSynced: _isSetupSynced,
      ),
      const SettingScreen(),
      BikeSetupScreen(
        isConnected: bleService.isConnected,
        currentSetting: _activeSetup,
        onSendMessage: _sendMessage,
        onSetupSynced: (setup) {
          setState(() {
            _activeSetup = setup;
            _bleService.setActiveSetup(_activeSetup);
          });
        },
      ),
      ManagerScreen(
        activeSetup: _activeSetup,
        onSendBleCommand: _sendMessage,
      ),
      CalibrationSagScreen(
        activeSetup: _activeSetup,
        managerData: bleService.managerData,
      ),
      AnalysisScreen(
        currentSetupName: _activeSetup?.setupName,
        onCsvPreviewReady: (fileName, csvPreview) {
          setState(() {
            _selectedAnalysisFileName = fileName;
            _selectedCsvPreview = csvPreview;
          });
        },
        onAnalysisClosed: () {
          // opzionale:
          // se vuoi nascondere la voce quando chiudi l’analisi, decommenta:
          /*
    setState(() {
      _selectedAnalysisFileName = null;
      _selectedCsvPreview = null;
    });
    */
        },
      ),
    ];

    const List<String> widgetTitles = ['HOME', 'APP SETTING', 'BIKE SETUP', 'MANAGER', 'CALIBRATION & SAG', 'ANALYSIS'];

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.menu), onPressed: () => _scaffoldKey.currentState?.openDrawer()),
        title: Text(widgetTitles[_selectedIndex]),
        centerTitle: true,
        actions: [IconButton(icon: const Icon(Icons.exit_to_app), tooltip: 'Exit App', onPressed: _showExitDialog)],
      ),
// ... (mantenere gli import e le classi precedenti invariati)

      drawer: Drawer(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const CompactShockRecordDrawerHeader(),
                  // HELP
                  ListTile(
                    leading: const Icon(Icons.help_outline),
                    title: const Text('Help'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const HelpGuideScreen(),
                          fullscreenDialog: true,
                        ),
                      );
                    },
                  ),
                  const Divider(),

                  // 1. APP SETTING
                  ListTile(
                      leading: const Icon(Icons.settings),
                      title: const Text('App Setting'),
                      onTap: () {
                        _onItemTapped(1);
                        Navigator.pop(context);
                      }),

                  // 2. BIKE SETUP
                  ListTile(
                      leading: const Icon(Icons.tune),
                      title: const Text('Bike Setup'),
                      onTap: () {
                        _onItemTapped(2);
                        Navigator.pop(context);
                      }),

                  // 3. MANAGER
                  ListTile(
                      leading: const Icon(Icons.developer_board),
                      title: const Text('Manager'),
                      onTap: () {
                        _onItemTapped(3);
                        Navigator.pop(context);
                      }),

                  // Sottomenu del Manager (visibili solo se connesso)
                  if (bleService.isConnected) ...[
                    _buildDrawerSubItem(
                      icon: Icons.info_outline,
                      title: 'System Info',
                      onTap: () {
                        Navigator.pop(context); // Chiude il drawer
                        _showSystemInfoDialog(); // Apre la finestra pop-up
                      },
                    ),
                    _buildDrawerSubItem(
                      icon: Icons.receipt_long,
                      title: 'BLE Session Log',
                      onTap: () {
                        Navigator.pop(context);
                        _showBleLogDialog();
                      },
                    ),
                    _buildDrawerSubItem(
                      icon: Icons.refresh,
                      title: 'Reset Log Counter',
                      onTap: () {
                        _sendMessage('RESETCOUNTER');
                        Navigator.pop(context);
                      },
                    ),
                    _buildDrawerSubItem(
                      icon: Icons.system_update,
                      title: 'Start OTA Update',
                      onTap: () {
                        _sendMessage('startOTA');
                        Navigator.pop(context);
                      },
                    ),
                    _buildDrawerSubItem(
                      icon: Icons.delete_sweep,
                      title: 'Clear Memory',
                      color: Colors.redAccent,
                      onTap: () => _showClearSDConfirmDialog(),
                    ),
                  ],

                  const Divider(), // Separatore tra hardware e analisi

                  // 4. CALIBRATION & SAG
                  ListTile(
                      leading: const Icon(Icons.speed),
                      title: const Text('Calibration & Sag'),
                      onTap: () {
                        _onItemTapped(4);
                        Navigator.pop(context);
                      }),

                  // 5. ANALYSIS
                  ListTile(
                      leading: const Icon(Icons.analytics),
                      title: const Text('Analysis'),
                      onTap: () {
                        _onItemTapped(5);
                        Navigator.pop(context);
                      }),

                  // CSV IMPORT
                  ListTile(
                    leading: const Icon(Icons.file_upload),
                    title: const Text('Import Ride Data'),
                    onTap: () {
                      Navigator.pop(context);
                      _handleCsvImport();
                    },
                  ),

                  // DEBUG: View CSV (Compare sotto Analysis solo se c'è un file caricato)
                  if (_hasCsvPreview)
                    _buildDrawerSubItem(
                      icon: Icons.description_outlined,
                      title: 'View CSV',
                      color: Colors.blueAccent,
                      onTap: () {
                        Navigator.pop(context);
                        _showCsvPreviewDialog();
                      },
                    ),

                  const Divider(),
                  // ABOUT
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('About'),
                    onTap: () {
                      Navigator.pop(context);
                      _showAboutDialog();
                    },
                  ),
                ],
              ),
            ),
            // Footer con SafeArea per evitare sovrapposizioni con la navigation bar di Android
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.grey[900],
                  border: const Border(top: BorderSide(color: Colors.white10)),
                ),
                child: Consumer<BleService>(
                  builder: (context, ble, child) {
                    return Row(
                      children: [
                        const Icon(Icons.info_outline, size: 14, color: Colors.grey),
                        const SizedBox(width: 8),
                        Text(
                          'v${ble.appVersion} - ShockRecord',
                          style: const TextStyle(color: Colors.grey, fontSize: 11),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),

      body: Center(child: widgetOptions.elementAt(_selectedIndex)),
      bottomNavigationBar: BottomNavigationBar(
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.tune), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.developer_board), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.speed), label: ''),
          BottomNavigationBarItem(icon: Icon(Icons.analytics), label: ''),
        ],
        currentIndex: _selectedIndex == 0 ? 0 : _selectedIndex - 1,
        onTap: (index) => _onItemTapped(index + 1),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.orange,
        showSelectedLabels: false,
        showUnselectedLabels: false,
      ),
    );
  }
}
