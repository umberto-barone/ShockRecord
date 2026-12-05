/**
 * SCOPO: Schermata per la creazione, modifica e gestione dei setup della bicicletta.
 * COSA FA: Gestisce i parametri fisici (escursioni, LR) e le tarature (click) delle sospensioni.
 *          Si occupa del salvataggio su DB e della sincronizzazione hardware via BLE.
 * COLLEGATO A: BikeSetup, BikeSetupManager, DatabaseHelper, Validators.
 */
import 'package:flutter/material.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/services/bike_setup_manager.dart';
import 'package:shockrecord/utils/database_helper.dart';
import 'package:shockrecord/utils/validators.dart';
import 'package:shockrecord/utils/help_topics_en.dart';

class BikeSetupScreen extends StatefulWidget {
  final bool isConnected;
  final BikeSetup? currentSetting;
  final Function(String) onSendMessage;
  final Function(BikeSetup) onSetupSynced;

  const BikeSetupScreen({
    super.key,
    required this.isConnected,
    this.currentSetting,
    required this.onSendMessage,
    required this.onSetupSynced,
  });

  @override
  State<BikeSetupScreen> createState() => _BikeSetupScreenState();
}

class _BikeSetupScreenState extends State<BikeSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  BikeSetup? _editingSetup;
  // Controller per i campi obbligatori
  final _setupNameController = TextEditingController();
  final _forkNameController = TextEditingController();
  final _maxForkTravelController = TextEditingController();
  final _shockNameController = TextEditingController();
  final _maxShockTravelController = TextEditingController();
  final _wheelTravelController = TextEditingController();

  // Controller per i campi opzionali (Advanced)
  final _forkPsiController = TextEditingController();
  final _forkTokensController = TextEditingController();
  final _shockPsiController = TextEditingController();
  final _shockTokensController = TextEditingController();
  final _lrStartController = TextEditingController();
  final _lrSagController = TextEditingController();
  final _lrEndController = TextEditingController();

  // Variabili per i registri idraulici
  String _forkHsc = 'N.A.';
  String _forkLsc = 'N.A.';
  String _forkHsr = 'N.A.';
  String _forkLsr = 'N.A.';
  String _shockHsc = 'N.A.';
  String _shockLsc = 'N.A.';
  String _shockHsr = 'N.A.';
  String _shockLsr = 'N.A.';

  late final List<String> clickOptions;

  @override
  void initState() {
    super.initState();
    clickOptions = ['N.A.', ...List.generate(31, (index) => index.toString())];

    // Aggiorna LRavg mentre l'utente scrive
    _maxShockTravelController.addListener(() => setState(() {}));
    _wheelTravelController.addListener(() => setState(() {}));

    if (widget.currentSetting != null) {
      _loadSettingData(widget.currentSetting!);
    }
  }

  void _loadSettingData(BikeSetup s) {
    _editingSetup = s;
    _setupNameController.text = s.bikeSetupName;
    _forkNameController.text = s.forkName;
    _maxForkTravelController.text = s.maxForkTravel.toString();
    _shockNameController.text = s.shockName;
    _maxShockTravelController.text = s.maxShockTravel.toString();
    _wheelTravelController.text = s.wheelTravel.toString();
    _forkPsiController.text = s.forkPsi ?? '';
    _forkTokensController.text = s.forkTokens ?? '';
    _forkHsc = s.forkHsc ?? 'N.A.';
    _forkLsc = s.forkLsc ?? 'N.A.';
    _forkHsr = s.forkHsr ?? 'N.A.';
    _forkLsr = s.forkLsr ?? 'N.A.';
    _shockPsiController.text = s.shockPsi ?? '';
    _shockTokensController.text = s.shockTokens ?? '';
    _shockHsc = s.shockHsc ?? 'N.A.';
    _shockLsc = s.shockLsc ?? 'N.A.';
    _shockHsr = s.shockHsr ?? 'N.A.';
    _shockLsr = s.shockLsr ?? 'N.A.';
    _lrStartController.text = s.lrStart?.toString() ?? '';
    _lrSagController.text = s.lrSag?.toString() ?? '';
    _lrEndController.text = s.lrEnd?.toString() ?? '';
  }

  void _resetForm() {
    setState(() {
      _editingSetup = null;
      _setupNameController.clear();
      _forkNameController.clear();
      _maxForkTravelController.clear();
      _shockNameController.clear();
      _maxShockTravelController.clear();
      _wheelTravelController.clear();
      _forkPsiController.clear();
      _forkTokensController.clear();
      _shockPsiController.clear();
      _shockTokensController.clear();
      _lrStartController.clear();
      _lrSagController.clear();
      _lrEndController.clear();
      _forkHsc = _forkLsc = _forkHsr = _forkLsr = 'N.A.';
      _shockHsc = _shockLsc = _shockHsr = _shockLsr = 'N.A.';
    });
  }

  void _saveSetting() async {
    if (!_formKey.currentState!.validate()) return;

    double? parse(String text) {
      final t = text.trim();
      if (t.isEmpty) return null;
      return double.tryParse(t.replaceAll(',', '.'));
    }

    final sLR = _lrStartController.text.trim();
    final mLR = _lrSagController.text.trim();
    final eLR = _lrEndController.text.trim();

    bool allEmpty = sLR.isEmpty && mLR.isEmpty && eLR.isEmpty;
    bool allFilled = sLR.isNotEmpty && mLR.isNotEmpty && eLR.isNotEmpty;

    if (!allEmpty && !allFilled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('LR: fill in all three values or none'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (allFilled) {
      final vS = parse(sLR) ?? 0;
      final vM = parse(mLR) ?? 0;
      final vE = parse(eLR) ?? 0;
      if (vS <= 0 || vM <= 0 || vE <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('LR: values must be greater than zero'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    final double mt = parse(_maxShockTravelController.text) ?? 0;
    final double wt = parse(_wheelTravelController.text) ?? 0;

    if (wt <= mt) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wheel Travel must be greater than Max Shock Travel'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final String newName = _setupNameController.text.trim();
    final String? currentName = _editingSetup?.bikeSetupName.trim();

    final bool isEditing = _editingSetup != null;
    final bool isRename = isEditing && currentName != newName;

    try {
      final bool alreadyExists = await DatabaseHelper.instance.bikeSetupNameExists(
        newName,
        excludeId: isEditing && !isRename ? _editingSetup!.id : null,
      );

      if (alreadyExists) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('A bike setup with this name already exists.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final BikeSetup setupToSave = BikeSetup(
        id: isEditing && !isRename ? _editingSetup!.id : null,
        bikeSetupName: newName,
        forkName: _forkNameController.text.trim(),
        maxForkTravel: parse(_maxForkTravelController.text) ?? 0,
        shockName: _shockNameController.text.trim(),
        maxShockTravel: mt,
        wheelTravel: wt,
        forkHsc: _forkHsc,
        forkHsr: _forkHsr,
        forkLsc: _forkLsc,
        forkLsr: _forkLsr,
        forkTokens: _forkTokensController.text.trim().isEmpty
            ? null
            : _forkTokensController.text.trim().replaceAll(',', '.'),
        forkPsi: _forkPsiController.text.trim().isEmpty
            ? null
            : _forkPsiController.text.trim().replaceAll(',', '.'),
        shockHsc: _shockHsc,
        shockHsr: _shockHsr,
        shockLsc: _shockLsc,
        shockLsr: _shockLsr,
        shockTokens: _shockTokensController.text.trim().isEmpty
            ? null
            : _shockTokensController.text.trim().replaceAll(',', '.'),
        shockPsi: _shockPsiController.text.trim().isEmpty
            ? null
            : _shockPsiController.text.trim().replaceAll(',', '.'),
        lrStart: parse(_lrStartController.text),
        lrSag: parse(_lrSagController.text),
        lrEnd: parse(_lrEndController.text),
      );

      final result = await BikeSetupManager.instance.saveAndSync(
        setup: setupToSave,
        isConnected: widget.isConnected,
        onSendMessage: widget.onSendMessage,
      );

      if (result == BikeSetupSyncResult.error) {
        throw Exception('saveAndSync error');
      }

      final BikeSetup? savedSetup =
      await DatabaseHelper.instance.getBikeSetupByName(newName);

      if (savedSetup == null) {
        throw Exception('Setup salvato ma non riletto dal database');
      }

      if (!mounted) return;

      setState(() {
        _loadSettingData(savedSetup);
      });

      widget.onSetupSynced(savedSetup);

      String message;
      Color snackColor;

      switch (result) {
        case BikeSetupSyncResult.success:
          message = isRename
              ? 'New bike setup saved and set as current.'
              : 'Bike setup updated successfully.';
          snackColor = Colors.green;
          break;

        case BikeSetupSyncResult.localOnly:
          message = isRename
              ? 'New bike setup saved and set as current. Sync pending.'
              : 'Bike setup updated. Sync pending.';
          snackColor = Colors.orange;
          break;

        case BikeSetupSyncResult.error:
          message = 'Error saving bike setup.';
          snackColor = Colors.red;
          break;
      }

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: snackColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving bike setup: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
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

  // --- UI HELPERS ---

  Widget _buildTextField(String label, TextEditingController controller, {bool isNumeric = false, bool isReadOnly = false, String? Function(String?)? validator}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: TextFormField(
        controller: controller,
        readOnly: isReadOnly,
        keyboardType: isNumeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          labelText: label,
          labelStyle: const TextStyle(fontSize: 12, color: Colors.blueGrey),
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          filled: isReadOnly,
          fillColor: isReadOnly ? Colors.grey[100] : null,
        ),
        validator: validator,
      ),
    );
  }

  Widget _buildDropdown(String label, String value, List<String> items, ValueChanged<String?> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
        DropdownButton<String>(
          value: value,
          isExpanded: true,
          style: const TextStyle(fontSize: 13, color: Colors.black),
          underline: Container(height: 1, color: Colors.orange.withValues(alpha: 0.5)),
          items: items.map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Area principale scorrevole per i campi di input
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'SUSPENSION SETTING',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.info_outline, color: Colors.orange),
                            tooltip: 'Help',
                            onPressed: () => _showQuickHelpDialog('bike_setup.suspension_settings'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      // Nome Setup (Sempre Visibile)
                      _buildTextField('Setup Name (e.g. My Enduro Bike)', _setupNameController,
                          validator: Validators.requiredString),

                      // --- SEZIONE FORK ---
                      _buildSectionHeader('FORK'),
                      _buildTextField('Fork Model', _forkNameController,
                          validator: Validators.requiredString),
                      const SizedBox(height: 4),
                      _buildTextField('Max Fork Travel (mm)', _maxForkTravelController,
                          isNumeric: true, validator: Validators.requiredPositiveNumber),

                      // Advanced Fork (A scomparsa)
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          title: const Text('Fork Advanced Settings',
                              style: TextStyle(fontSize: 12, color: Colors.orange)),
                          tilePadding: EdgeInsets.zero,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                    child: _buildTextField('PSI', _forkPsiController,
                                        isNumeric: true,
                                        validator: Validators.optionalNonNegativeNumber)),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: _buildTextField('Tokens', _forkTokensController,
                                        isNumeric: true,
                                        validator: Validators.optionalNonNegativeNumber)),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                    child: _buildDropdown('HSC', _forkHsc, clickOptions,
                                        (v) => setState(() => _forkHsc = v!))),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: _buildDropdown('LSC', _forkLsc, clickOptions,
                                        (v) => setState(() => _forkLsc = v!))),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                    child: _buildDropdown('HSR', _forkHsr, clickOptions,
                                        (v) => setState(() => _forkHsr = v!))),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: _buildDropdown('LSR', _forkLsr, clickOptions,
                                        (v) => setState(() => _forkLsr = v!))),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const Divider(height: 8),

                      // --- SEZIONE SHOCK ---
                      _buildSectionHeader('SHOCK & Leverage Ratio'),
                      _buildTextField('Shock Model', _shockNameController,
                          validator: Validators.requiredString),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                              child: _buildTextField('Max Shock Travel', _maxShockTravelController,
                                  isNumeric: true, validator: Validators.requiredPositiveNumber)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _buildTextField('Wheel Travel', _wheelTravelController,
                                  isNumeric: true, validator: Validators.requiredPositiveNumber)),
                        ],
                      ),

                      // Advanced Shock (A scomparsa)
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          title: const Text('Shock Advanced Settings',
                              style: TextStyle(fontSize: 12, color: Colors.orange)),
                          tilePadding: EdgeInsets.zero,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                    child: _buildTextField('PSI', _shockPsiController,
                                        isNumeric: true,
                                        validator: Validators.optionalNonNegativeNumber)),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: _buildTextField('Tokens', _shockTokensController,
                                        isNumeric: true,
                                        validator: Validators.optionalNonNegativeNumber)),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                    child: _buildDropdown('HSC', _shockHsc, clickOptions,
                                        (v) => setState(() => _shockHsc = v!))),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: _buildDropdown('LSC', _shockLsc, clickOptions,
                                        (v) => setState(() => _shockLsc = v!))),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                    child: _buildDropdown('HSR', _shockHsr, clickOptions,
                                        (v) => setState(() => _shockHsr = v!))),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: _buildDropdown('LSR', _shockLsr, clickOptions,
                                        (v) => setState(() => _shockLsr = v!))),
                              ],
                            ),
                            // LR Curve Points
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                      child: _buildTextField('LR Start', _lrStartController,
                                          isNumeric: true,
                                          validator: Validators.optionalPositiveNumber)),
                                  const SizedBox(width: 4),
                                  Expanded(
                                      child: _buildTextField('LR Sag (30%)', _lrSagController,
                                          isNumeric: true,
                                          validator: Validators.optionalPositiveNumber)),
                                  const SizedBox(width: 4),
                                  Expanded(
                                      child: _buildTextField('LR End', _lrEndController,
                                          isNumeric: true,
                                          validator: Validators.optionalPositiveNumber)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Bottoni Azione fissi in basso
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCircleButton(Icons.save, Colors.green, 'SAVE', _saveSetting),
                    _buildCircleButton(Icons.folder_open, Colors.blue, 'LOAD', _showLoadDialog),
                    _buildCircleButton(Icons.add, Colors.orange, 'NEW', _resetForm),
                    _buildCircleButton(Icons.delete_forever, Colors.red, 'DEL', _deleteSetting),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildCircleButton(IconData icon, Color color, String label, VoidCallback onTap) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 1.5),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  void _showLoadDialog() async {
    final setups = await DatabaseHelper.instance.readAllBikeSetups();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('LOAD BIKE SETUP'),
        content: SizedBox(
          width: double.maxFinite,
          child: setups.isEmpty
              ? const Padding(padding: EdgeInsets.all(16.0), child: Text("No setups found."))
              : ListView.builder(
            shrinkWrap: true,
            itemCount: setups.length,
            itemBuilder: (context, index) {
              final s = setups[index];
              // Verifichiamo se questo setup è quello attualmente attivo
              final bool isCurrent = _editingSetup?.id == s.id;

              return ListTile(
                // Spunta posizionata a sinistra (leading) e colorata di arancione
                leading: isCurrent
                    ? const Icon(Icons.check_circle, color: Colors.orange)
                    : const Icon(Icons.circle_outlined, color: Colors.grey, size: 20),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Se è il setup corrente, mostriamo l'etichetta piccola arancione
                    if (isCurrent)
                      const Text(
                        'CURRENT SETUP',
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    Text(s.bikeSetupName, style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                subtitle: Text('${s.forkName} / ${s.shockName}'),
                onTap: () async {
                  // Carichiamo i dati nel form
                  _loadSettingData(s);
                  
                  // Proviamo a sincronizzare con la centralina ESP32
                  final result = await BikeSetupManager.instance.loadAndSync(
                    setup: s,
                    isConnected: widget.isConnected,
                    onSendMessage: widget.onSendMessage,
                  );

                  String message;
                  Color snackColor;

                  switch (result) {
                    case BikeSetupSyncResult.success:
                      message = "Bike setup loaded and set as current. Synchronized with the on-board device.";
                      snackColor = Colors.green;
                      break;
                    case BikeSetupSyncResult.localOnly:
                      message = "Bike setup loaded and set as current. The on-board device is not connected, so synchronization was not performed.";
                      snackColor = Colors.orange;
                      break;
                    case BikeSetupSyncResult.error:
                      message = "Error loading bike setup.";
                      snackColor = Colors.red;
                      break;
                  }

                  widget.onSetupSynced(s);
                  if (mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(message), backgroundColor: snackColor),
                    );
                  }
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _deleteSetting() async {
    final nameToDelete = _setupNameController.text.trim();
    if (nameToDelete.isEmpty) return;

    // 1. Verifichiamo se il nome esiste nel database
    final exists = await DatabaseHelper.instance.bikeSetupNameExists(nameToDelete);
    if (!exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Setup not saved'), backgroundColor: Colors.orange),
      );
      return;
    }

    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: const Text('DELETE SETUP', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
        content: Text('Vuoi eliminare definitivamente "$nameToDelete"?', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL', style: TextStyle(color: Colors.grey))),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // 2. Individuiamo il setup da caricare dopo la cancellazione
    List<BikeSetup> allSetups = await DatabaseHelper.instance.readAllBikeSetups();
    BikeSetup? nextToLoad;

    if (allSetups.isNotEmpty) {
      int currentIndex = allSetups.indexWhere((s) => s.bikeSetupName == nameToDelete);
      if (currentIndex != -1) {
        if (allSetups.length > 1) {
          if (currentIndex < allSetups.length - 1) {
            nextToLoad = allSetups[currentIndex + 1];
          } else {
            nextToLoad = allSetups[currentIndex - 1];
          }
        }
      }
    }

    // 3. Eliminazione
    await DatabaseHelper.instance.deleteBikeSetup(nameToDelete);

    if (!mounted) return;

    if (nextToLoad != null) {
      _loadSettingData(nextToLoad);

      final syncResult = await BikeSetupManager.instance.loadAndSync(
        setup: nextToLoad,
        isConnected: widget.isConnected,
        onSendMessage: widget.onSendMessage,
      );

      widget.onSetupSynced(nextToLoad);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Setup "$nameToDelete" eliminato. Caricato "${nextToLoad.bikeSetupName}"'),
          backgroundColor: syncResult == BikeSetupSyncResult.localOnly ? Colors.orange : Colors.green,
        ),
      );
    } else {
      // 4. Lista vuota
      _resetForm();
      BikeSetupManager.instance.clearActive();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Setup eliminato. Nessun setup disponibile'), backgroundColor: Colors.blueGrey),
      );
    }
  }
}
