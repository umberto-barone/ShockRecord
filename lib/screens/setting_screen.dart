/**
 * SCOPO: Schermata delle impostazioni dell'applicazione.
 * COSA FA: Permette all'utente di configurare i parametri di analisi (soglie, modalità avanzata) 
 *          e visualizzare le impostazioni del firmware. Gestisce il salvataggio persistente tramite AppConfig.
 * COLLEGATO A: AppConfig per la persistenza, HelpTopics per la guida contestuale.
 */
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shockrecord/utils/help_topics_en.dart';
import 'package:shockrecord/services/app_config.dart'; // Importato per gestire le impostazioni globali

class SettingScreen extends StatefulWidget {
  const SettingScreen({super.key});

  @override
  State<SettingScreen> createState() => _SettingScreenState();
}

class _SettingScreenState extends State<SettingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _bottomOutThresholdController = TextEditingController();
  final _cycleLengthThresholdPctController = TextEditingController();
  final _timeThresholdMsController = TextEditingController(); // Controller per la soglia durata ciclo
  final _speedThresholdController = TextEditingController();
  final _balanceTimeTolerancePctController = TextEditingController();
  final _packDownMaxGapMsController = TextEditingController();
  final _packDownRecoveryThresholdController = TextEditingController();
  final _maxRecordingDurationController = TextEditingController();
  final _samplingFrequencyController = TextEditingController();
  bool _isAdvancedMode = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _bottomOutThresholdController.dispose();
    _cycleLengthThresholdPctController.dispose();
    _timeThresholdMsController.dispose();
    _speedThresholdController.dispose();
    _balanceTimeTolerancePctController.dispose();
    _packDownMaxGapMsController.dispose();
    _packDownRecoveryThresholdController.dispose();
    _maxRecordingDurationController.dispose();
    _samplingFrequencyController.dispose();
    super.dispose();
  }

  // Carica le impostazioni attuali da AppConfig
  Future<void> _loadSettings() async {
    final config = AppConfig.instance;
    if (mounted) {
      setState(() {
        // Usiamo i valori correnti presenti in memoria (caricati all'avvio dell'app)
        _isAdvancedMode = config.isAdvancedMode;
        _bottomOutThresholdController.text = config.bottomOutThreshold.toStringAsFixed(0);
        _cycleLengthThresholdPctController.text = config.cycleLengthThresholdPct.toStringAsFixed(1);
        _timeThresholdMsController.text = config.timeThresholdMs.toStringAsFixed(0);
        _speedThresholdController.text = config.speedThreshold.toStringAsFixed(0);
        _balanceTimeTolerancePctController.text = config.balanceTimeTolerancePct.toStringAsFixed(0);
        _packDownMaxGapMsController.text = config.packDownMaxGapMs.toString();
        _packDownRecoveryThresholdController.text = (config.packDownRecoveryThreshold * 100).toStringAsFixed(0);
        
        // Questi valori al momento sono gestiti via SharedPreferences per semplicità
        _loadFirmwareDefaults();
      });
    }
  }

  // Carica i parametri firmware (read-only in questa schermata)
  Future<void> _loadFirmwareDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _maxRecordingDurationController.text = (prefs.getInt('maxRecordingDuration') ?? 10).toString();
      _samplingFrequencyController.text = (prefs.getInt('samplingFrequency') ?? 200).toString();
    });
  }

  // Salva le impostazioni e le applica immediatamente all'analisi
  Future<void> _saveSettings() async {
    if (_formKey.currentState!.validate()) {
      final config = AppConfig.instance;
      
      // Aggiorniamo AppConfig: questo salva su disco e aggiorna le variabili in memoria
      await config.updateIsAdvancedMode(_isAdvancedMode);
      await config.updateBottomOutThreshold(double.tryParse(_bottomOutThresholdController.text) ?? 95.0);
      await config.updateCycleLengthThresholdPct(double.tryParse(_cycleLengthThresholdPctController.text) ?? 3.0);
      await config.updateTimeThresholdMs(double.tryParse(_timeThresholdMsController.text) ?? 30.0);
      await config.updateSpeedThreshold(double.tryParse(_speedThresholdController.text) ?? 200.0);
      await config.updateBalanceTimeTolerancePct(double.tryParse(_balanceTimeTolerancePctController.text) ?? 20.0);
      await config.updatePackDownMaxGapMs(int.tryParse(_packDownMaxGapMsController.text) ?? 800);
      await config.updatePackDownRecoveryThreshold((double.tryParse(_packDownRecoveryThresholdController.text) ?? 80.0) / 100.0);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('App settings saved and applied')),
        );
      }
    }
  }

  // Ripristina i valori di fabbrica nei campi di testo
  void _resetToDefaults() {
    setState(() {
      _isAdvancedMode = false;
      _bottomOutThresholdController.text = "95";
      _cycleLengthThresholdPctController.text = "3.0";
      _timeThresholdMsController.text = "30";
      _speedThresholdController.text = "200";
      _balanceTimeTolerancePctController.text = "20";
      _packDownMaxGapMsController.text = "800";
      _packDownRecoveryThresholdController.text = "80";
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Default values loaded. Press SAVE to apply.')),
    );
  }

  HelpTopicText? _getHelpTopicById(String id) {
    try {
      return helpTopicTexts.firstWhere((topic) => topic.id == id);
    } catch (_) {
      return null;
    }
  }

  void _showQuickHelpDialog(String topicId) {
    final topic = _getHelpTopicById(topicId);
    if (topic == null) return;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.grey.shade900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        titlePadding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        title: Row(
          children: [
            Expanded(
              child: Text(
                topic.title,
                style: const TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white70),
              tooltip: 'Close',
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        ),
        content: Text(
          topic.shortText,
          style: const TextStyle(
            color: Colors.white70,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    final buttonStyle = ElevatedButton.styleFrom(
      backgroundColor: Colors.orange,
      foregroundColor: Colors.black,
    );

    // Stile comune per rendere i campi più compatti
    const inputDecoration = InputDecoration(
      isDense: true, // Riduce l'altezza intrinseca del campo
      contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 0), // Riduce lo spazio interno
    );

    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Area principale scorrevole
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: screenWidth * 0.05,
                    vertical: screenHeight * 0.01,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'App Options',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.info_outline, color: Colors.orange),
                            tooltip: 'Help',
                            onPressed: () => _showQuickHelpDialog('settings.app_settings'),
                          ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Advanced Mode',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        subtitle: const Text('Show detailed analysis and expert settings',
                            style: TextStyle(fontSize: 11)),
                        value: _isAdvancedMode,
                        activeThumbColor: Colors.orange,
                        onChanged: (bool value) async {
                          setState(() {
                            _isAdvancedMode = value;
                          });
                          await AppConfig.instance.updateIsAdvancedMode(value);
                        },
                      ),
                      SizedBox(height: screenHeight * 0.005),
                      TextFormField(
                        controller: _bottomOutThresholdController,
                        decoration: inputDecoration.copyWith(labelText: 'Bottom Out Threshold (%)'),
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          if (value == null || value.isEmpty) return 'Required';
                          final val = double.tryParse(value);
                          if (val == null) return 'Invalid number';
                          if (val < AppConfig.bottomOutThresholdMinPct ||
                              val > AppConfig.bottomOutThresholdMaxPct) {
                            return 'Range: ${AppConfig.bottomOutThresholdMinPct.toInt()}-${AppConfig.bottomOutThresholdMaxPct.toInt()}%';
                          }
                          return null;
                        },
                      ),
                      SizedBox(height: screenHeight * 0.01),
                      TextFormField(
                        controller: _speedThresholdController,
                        decoration: inputDecoration.copyWith(labelText: 'LS/HS Threshold (mm/s)'),
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          if (value == null || value.isEmpty) return 'Required';
                          final val = double.tryParse(value);
                          if (val == null) return 'Invalid number';
                          if (val < 150 || val > 500) return 'Range: 150-500 mm/s';
                          return null;
                        },
                      ),
                      SizedBox(height: screenHeight * 0.01),
                      TextFormField(
                        controller: _cycleLengthThresholdPctController,
                        decoration:
                            inputDecoration.copyWith(labelText: 'Cycle Length Threshold (%)'),
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          if (value == null || value.isEmpty) return 'Required';
                          final val = double.tryParse(value);
                          if (val == null) return 'Invalid number';
                          if (val < 1.0 || val > 10.0) return 'Range: 1.0-10.0%';
                          return null;
                        },
                      ),
                      SizedBox(height: screenHeight * 0.01),
                      TextFormField(
                        controller: _timeThresholdMsController,
                        decoration:
                            inputDecoration.copyWith(labelText: 'Cycle Time Threshold (ms)'),
                        keyboardType: TextInputType.number,
                        validator: (value) {
                          if (value == null || value.isEmpty) return 'Required';
                          final val = double.tryParse(value);
                          if (val == null) return 'Invalid number';
                          if (val < 10 || val > 200) return 'Range: 10-200 ms';
                          return null;
                        },
                      ),
                      if (_isAdvancedMode) ...[
                        SizedBox(height: screenHeight * 0.01),
                        TextFormField(
                          controller: _balanceTimeTolerancePctController,
                          decoration: inputDecoration.copyWith(labelText: 'Balance Time Tolerance (%)'),
                          keyboardType: TextInputType.number,
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Required';
                            final val = double.tryParse(value);
                            if (val == null) return 'Invalid number';
                            if (val < 5 || val > 50) return 'Range: 5-50%';
                            return null;
                          },
                        ),
                        SizedBox(height: screenHeight * 0.01),
                        TextFormField(
                          controller: _packDownMaxGapMsController,
                          decoration: inputDecoration.copyWith(labelText: 'Pack-down Max Gap (ms)'),
                          keyboardType: TextInputType.number,
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Required';
                            final val = int.tryParse(value);
                            if (val == null) return 'Invalid number';
                            if (val < 100 || val > 2000) return 'Range: 100-2000 ms';
                            return null;
                          },
                        ),
                        SizedBox(height: screenHeight * 0.01),
                        TextFormField(
                          controller: _packDownRecoveryThresholdController,
                          decoration:
                              inputDecoration.copyWith(labelText: 'Pack-down Recovery (%)'),
                          keyboardType: TextInputType.number,
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Required';
                            final val = double.tryParse(value);
                            if (val == null) return 'Invalid number';
                            if (val < 10 || val > 100) return 'Range: 10-100%';
                            return null;
                          },
                        ),
                      ],
                      SizedBox(height: screenHeight * 0.02),
                      Text('Firmware Options', style: Theme.of(context).textTheme.titleLarge),
                      SizedBox(height: screenHeight * 0.005),
                      TextFormField(
                        controller: _maxRecordingDurationController,
                        readOnly: true,
                        decoration:
                            inputDecoration.copyWith(labelText: 'Max Recording Duration (m)'),
                        keyboardType: TextInputType.number,
                      ),
                      SizedBox(height: screenHeight * 0.01),
                      TextFormField(
                        controller: _samplingFrequencyController,
                        readOnly: true,
                        decoration: inputDecoration.copyWith(labelText: 'Sampling Frequency (Hz)'),
                        keyboardType: TextInputType.number,
                      ),
                      SizedBox(height: screenHeight * 0.005),
                      const Text(
                        'on-board device settings to be modified directly from the device, if enabled',
                        style: TextStyle(
                            fontSize: 11, fontStyle: FontStyle.italic, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ),
              // Pulsanti fissi in basso per prevenire l'overflow e migliorare l'usabilità
              Padding(
                padding: EdgeInsets.fromLTRB(
                  screenWidth * 0.05,
                  8,
                  screenWidth * 0.05,
                  8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _resetToDefaults,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.orange,
                          side: const BorderSide(color: Colors.orange),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('DEFAULT'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saveSettings,
                        style: buttonStyle.copyWith(
                          padding: WidgetStateProperty.all(
                            const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                        child: const Text('SAVE'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}