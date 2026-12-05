/**
 * SCOPO: Schermata principale per l'analisi dei dati telemetrici.
 * COSA FA: Carica i file CSV, esegue i calcoli (in un Isolate separato), visualizza grafici 
 *          interattivi e applica il motore di regole per fornire suggerimenti sul setup.
 * COLLEGATO A: ShockAnalyzer per il calcolo, AnalysisResult per i dati, RuleEngine per la diagnostica.
 */
import 'dart:io';
import 'dart:math';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shockrecord/models/analysis_result.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:shockrecord/utils/shock_analyzer.dart';
import 'package:shockrecord/utils/lttb_downsampler.dart';
import 'package:shockrecord/services/app_config.dart';
import 'package:shockrecord/models/bike_setup.dart';
import 'package:shockrecord/services/bike_setup_manager.dart';
import 'package:shockrecord/utils/stats_utils.dart';
import 'package:shockrecord/widgets/analysis_widgets.dart';
import 'package:share_plus/share_plus.dart'; // Per la condivisione di sistema

import 'package:shockrecord/rules/rule_engine.dart';

import 'package:shockrecord/rules/rule_texts.dart';
import 'package:shockrecord/rules/rule_input.dart';
import 'package:shockrecord/services/csv_import_service.dart';

/// Classe di supporto per passare i dati all'Isolate (thread separato)
class _AnalysisInput {
  final String csvData;
  final double gridSize;
  final double bottomOutPercentage;
  final double cycleLengthThresholdPct;
  final double timeThresholdMs;
  final int bottomOutMinGapMs;
  final double aMinForkMm;
  final double aMinShockMm;
  final int nConfirm;
  final int packDownMaxGapMs;
  final double packDownRecoveryThreshold;
  final double packDownMinAmplitudePct;
  final double packDownMaxAmplitudePct;
  final int packDownMinSequencePairs;
  final int packDownMinEvents;
  final double speedBalanceTargetSlope;
  final double speedBalanceScoreDMax;
  final double balanceWeakR2Ratio;
  final int minCyclesForBalance;
  final double deadBandOnForkMmS;
  final double deadBandOnShockMmS;
  final double deadBandOffFactor;
  final double dampingGridSizeMm;
  final double dampingGridSizeV;
  final double balanceCycleThreshold;
  final double pauseMinSeconds;
  final bool excludePausesFromMetrics;
  final int pauseThresholdMs;
  final BikeSetupAnalysisContext setupContext;

  _AnalysisInput({
    required this.csvData,
    required this.gridSize,
    required this.bottomOutPercentage,
    required this.cycleLengthThresholdPct,
    required this.timeThresholdMs,
    required this.bottomOutMinGapMs,
    required this.aMinForkMm,
    required this.aMinShockMm,
    required this.nConfirm,
    required this.packDownMaxGapMs,
    required this.packDownRecoveryThreshold,
    required this.packDownMinAmplitudePct,
    required this.packDownMaxAmplitudePct,
    required this.packDownMinSequencePairs,
    required this.packDownMinEvents,
    required this.speedBalanceTargetSlope,
    required this.speedBalanceScoreDMax,
    required this.balanceWeakR2Ratio,
    required this.minCyclesForBalance,
    required this.deadBandOnForkMmS,
    required this.deadBandOnShockMmS,
    required this.deadBandOffFactor,
    required this.dampingGridSizeMm,
    required this.dampingGridSizeV,
    required this.balanceCycleThreshold,
    required this.pauseMinSeconds,
    required this.excludePausesFromMetrics,
    required this.pauseThresholdMs,
    required this.setupContext,
  });
}

/// Funzione globale per l'analisi: eseguita in background
Map<TelemetryChannel, AnalysisResult> _performAnalysisTask(_AnalysisInput input) {
  final analyzer = ShockAnalyzer(
    gridSize: input.gridSize,
    bottomOutPercentage: input.bottomOutPercentage,
    cycleLengthThresholdPct: input.cycleLengthThresholdPct,
    timeThresholdMs: input.timeThresholdMs,
    bottomOutMinGapMs: input.bottomOutMinGapMs,
    aMinForkMm: input.aMinForkMm,
    aMinShockMm: input.aMinShockMm,
    nConfirm: input.nConfirm,
    packDownMaxGapMs: input.packDownMaxGapMs,
    packDownRecoveryThreshold: input.packDownRecoveryThreshold,
    packDownMinAmplitudePct: input.packDownMinAmplitudePct,
    packDownMaxAmplitudePct: input.packDownMaxAmplitudePct,
    packDownMinSequencePairs: input.packDownMinSequencePairs,
    packDownMinEvents: input.packDownMinEvents,
    speedBalanceTargetSlope: input.speedBalanceTargetSlope,
    speedBalanceScoreDMax: input.speedBalanceScoreDMax,
    balanceWeakR2Ratio: input.balanceWeakR2Ratio,
    minCyclesForBalance: input.minCyclesForBalance,
    deadBandOnForkMmS: input.deadBandOnForkMmS,
    deadBandOnShockMmS: input.deadBandOnShockMmS,
    deadBandOffFactor: input.deadBandOffFactor,
    dampingGridSizeMm: input.dampingGridSizeMm,
    dampingGridSizeV: input.dampingGridSizeV,
    balanceCycleThreshold: input.balanceCycleThreshold,
    pauseMinSeconds: input.pauseMinSeconds,
    excludePausesFromMetrics: input.excludePausesFromMetrics,
    setup: input.setupContext,
  );
  return analyzer.analyzeAll(input.csvData, input.setupContext);
}

enum AnalysisSection {
  summary,
  travel,
  speed,
  damping,
  extra,
  travelCloud,
  dynamicBalance,
}

class AnalysisScreen extends StatefulWidget {
  final String? currentSetupName;
  final void Function(String fileName, String csvPreview)? onCsvPreviewReady;
  final VoidCallback? onAnalysisClosed;

  const AnalysisScreen({
    super.key,
    this.currentSetupName,
    this.onCsvPreviewReady,
    this.onAnalysisClosed,
  });

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  List<File> _files = [];
  AnalysisResult? _analysisResult;
  String? _currentFileName;
  String? _analyzedFileSetup;
  RuleEngineResult? _ruleResult; // Cache per i risultati del motore

  TelemetryChannel _selectedChannel = TelemetryChannel.fork;
  AnalysisSection _activeSection = AnalysisSection.summary;
  bool _isAnalyzing = false;
  File? _lastAnalyzedFile;
  //String? _lastCsvData;
  final Map<TelemetryChannel, AnalysisResult> _resultsCache = {};
  
  // Cache per i metadati dei file
  final Map<String, _FileMetadataCache> _metadataCache = {};

  @override
  void initState() {
    super.initState();
    _refreshFileList();
  }

  // --- LOGICA FILE ---
  Future<void> _refreshFileList() async {
    final directory = await getApplicationDocumentsDirectory();
    final files = directory.listSync().whereType<File>().where((f) => f.path.endsWith('.csv')).toList();

    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));

    setState(() {
      _files = files;
    });
  }

  Future<Map<String, String>> _readMetadata(File file) async {
    try {
      final String path = file.path;
      final DateTime lastMod = file.statSync().modified;
      
      if (_metadataCache.containsKey(path)) {
        final cache = _metadataCache[path]!;
        if (cache.lastModified == lastMod) {
          return cache.metadata;
        }
      }

      final Map<String, String> meta = {};
      final stream = file.openRead();
      final lines = stream.transform(utf8.decoder).transform(const LineSplitter());

      int lineCount = 0;
      await for (var line in lines) {
        lineCount++;
        final trimmed = line.trim();
        if (trimmed == "ENDMETADATA" || lineCount > 200) break;

        if (trimmed.contains(':')) {
          final parts = line.split(':');
          if (parts.length >= 2) {
            meta[parts[0].trim().toLowerCase()] = parts.sublist(1).join(':').trim();
          }
        }
      }

      _metadataCache[path] = _FileMetadataCache(lastModified: lastMod, metadata: meta);
      return meta;
    } catch (e) {
      return {};
    }
  }

  String _getDisplaySetupName(String? rawMetadata) {
    final String cleaned = rawMetadata?.trim() ?? '';
    if (cleaned.isEmpty || cleaned == 'N/A' || cleaned == 'Default') return 'Default';
    
    // Prova prima a riparare il JSON se rotto (es. Excel/trailing commas)
    final repaired = CsvImportService.repairConfigLine(cleaned);

    try {
      final decoded = jsonDecode(repaired);
      if (decoded is Map) return (decoded['setup_name'] ?? decoded['bikeSetupName'] ?? decoded['name'] ?? 'UNKNOWN').toString();
    } catch (_) {}
    return cleaned;
  }

  /// Estrae il modello BikeSetup dal metadata JSON se presente
  BikeSetup? _extractBikeSetupFromMetadata(Map<String, String> meta) {
    final String? configJson = meta['config'] ?? meta['setup'];
    if (configJson == null || configJson.isEmpty || configJson == 'N/A') return null;
    
    // Ripara il JSON prima del parsing
    final repaired = CsvImportService.repairConfigLine(configJson);

    try {
      final decoded = jsonDecode(repaired);
      if (decoded is Map<String, dynamic>) {
        return BikeSetup.fromMap(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _deleteFile(File file) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Session"),
        content: const Text("Are you sure?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Delete", style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm == true) {
      await file.delete();
      _refreshFileList();
    }
  }

  Future<void> _renameFile(File file, String newName) async {
    try {
      final String dir = file.parent.path;
      final String newPath = "$dir/$newName.csv";

      if (await File(newPath).exists()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Error: A file with this name already exists")),
          );
        }
        return;
      }

      await file.rename(newPath);
      await _refreshFileList();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("File renamed successfully")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Rename error: $e")),
        );
      }
    }
  }

  void _showRenameDialog(File file, String currentNameRaw) {
    final String currentNameNoExt = currentNameRaw.replaceAll('.csv', '');
    final nameController = TextEditingController(text: currentNameNoExt);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Rename Session"),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: "New Name",
            hintText: "Enter file name without extension",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              final newName = nameController.text.trim();

              if (newName.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Name cannot be empty")),
                );
                return;
              }

              if (newName.toLowerCase().endsWith(".csv")) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Do not include .csv extension")),
                );
                return;
              }

              final RegExp invalidChars = RegExp(r'[\\/:*?"<>|]');
              if (invalidChars.hasMatch(newName)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Name contains invalid characters")),
                );
                return;
              }

              final confirm = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text("Confirm Rename"),
                  content: const Text("This action is irreversible. Proceed?"),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Cancel")),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: const Text("Confirm")),
                  ],
                ),
              );

              if (confirm == true) {
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                await _renameFile(file, newName);
              }
            },
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  void _showTrimDialog(File file, String name, String currentDuration) {
    // Calcoliamo la durata totale in secondi dalla stringa dei metadati (es. "3m 45s")
    double totalSec = 0;
    try {
      final parts = currentDuration.split(' ');
      for (var p in parts) {
        if (p.endsWith('m')) {
          totalSec += (double.tryParse(p.replaceAll('m', '')) ?? 0) * 60;
        } else if (p.endsWith('s')) {
          totalSec += (double.tryParse(p.replaceAll('s', '')) ?? 0);
        }
      }
    } catch (_) {}

    final startController = TextEditingController(text: "0");
    final endController = TextEditingController(text: totalSec.toStringAsFixed(1));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          // Calcolo dinamico della nuova durata per la UI
          final sVal = double.tryParse(startController.text) ?? 0;
          final eVal = double.tryParse(endController.text) ?? totalSec;
          final newDur = eVal - sVal;
          final displayDur = newDur > 0 ? "${(newDur ~/ 60)}m ${(newDur % 60).toInt()}s" : "0m 0s";

          return AlertDialog(
            title: const Text("Trim Ride Session"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("File: $name", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text("Original Duration: $currentDuration", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: startController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: "Start (sec)",
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: endController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: "End (sec)",
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      "New Duration: $displayDur",
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
              ElevatedButton(
                onPressed: () async {
                  final s = double.tryParse(startController.text) ?? 0;
                  final e = double.tryParse(endController.text) ?? totalSec;

                  if (e <= s) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Error: End must be greater than Start")),
                    );
                    return;
                  }

                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text("Confirm Trim"),
                      content: const Text("This will create a new trimmed file. Proceed?"),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text("Cancel")),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text("Confirm")),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    await _trimCsvFile(file, s, e);
                  }
                },
                child: const Text("Trim"),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _trimCsvFile(File file, double trimStartSec, double trimEndSec) async {
    try {
      // Leggiamo tutte le righe del file originale
      final lines = await file.readAsLines();
      if (lines.isEmpty) return;

      // Identifichiamo la fine del blocco metadati
      int metaEndIdx = -1;
      for (int i = 0; i < lines.length; i++) {
        if (lines[i].trim() == "ENDMETADATA") {
          metaEndIdx = i;
          break;
        }
      }
      if (metaEndIdx == -1) return;

      // L'intestazione delle colonne è subito dopo i metadati
      final headerIdx = metaEndIdx + 1;
      if (headerIdx >= lines.length) return;

      final header = lines[headerIdx];
      final List<String> dataLines = lines.sublist(headerIdx + 1);
      if (dataLines.isEmpty) return;

      // Il timestamp è sempre nella prima colonna (indice 0)
      const int tsColIdx = 0;

      // Estraiamo tutti i timestamp (microsecondi) per trovare il riferimento temporale
      List<int> timestamps = [];
      for (var line in dataLines) {
        final vals = line.split(',');
        if (vals.length > tsColIdx) {
          timestamps.add(int.tryParse(vals[tsColIdx]) ?? 0);
        }
      }

      if (timestamps.isEmpty) return;

      // Il tempo '0' del file è il primo timestamp registrato
      final int baseTs = timestamps.first;
      
      // Calcoliamo i nuovi limiti in microsecondi assoluti rispetto al file
      final int minTs = baseTs + (trimStartSec * 1000000).toInt();
      final int maxTs = baseTs + (trimEndSec * 1000000).toInt();

      // Filtriamo i dati mantenendo solo la finestra temporale selezionata
      final List<String> filteredData = [];
      int finalStartTs = -1;
      int finalEndTs = -1;

      for (int i = 0; i < dataLines.length; i++) {
        if (timestamps[i] >= minTs && timestamps[i] <= maxTs) {
          filteredData.add(dataLines[i]);
          if (finalStartTs == -1) finalStartTs = timestamps[i];
          finalEndTs = timestamps[i];
        }
      }

      // Se il range è errato o troppo stretto, annulliamo
      if (filteredData.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Error: Trim range excludes all data")),
          );
        }
        return;
      }

      // Ricalcoliamo la durata reale del nuovo segmento per i metadati
      final double newDurationSec = (finalEndTs - finalStartTs) / 1000000.0;
      final int m = newDurationSec ~/ 60;
      final int s = (newDurationSec % 60).toInt();
      final String durationStr = "${m}m ${s}s";

      // Prepariamo i nuovi metadati aggiornando solo il campo duration
      final List<String> newMeta = [];
      for (int i = 0; i <= metaEndIdx; i++) {
        String line = lines[i];
        if (line.toLowerCase().startsWith("duration:")) {
          newMeta.add("duration: $durationStr");
        } else {
          newMeta.add(line);
        }
      }

      // Generiamo il percorso del file trimmato
      final String originalPath = file.path;
      final String newPath = originalPath.replaceAll('.csv', '_trim.csv');

      // Ricostruiamo il contenuto completo del file CSV
      final newContent = [...newMeta, header, ...filteredData].join('\n');
      await File(newPath).writeAsString(newContent);

      // Rinfreschiamo la lista per mostrare il nuovo file
      await _refreshFileList();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Trimmed file saved: ${newPath.split('/').last}")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Trim error: $e")),
        );
      }
    }
  }

// --- LOGICA ANALISI ---

  String _resolveDisplayedSetupName(
    Map<String, String> meta,
    BikeSetup? resolvedSetup,
  ) {
    final String? configJson = meta['config'] ?? meta['setup'];
    final String metaName = _getDisplaySetupName(configJson).trim();

    final String upperMetaName = metaName.toUpperCase();

    final bool hasValidMetaName = metaName.isNotEmpty &&
        upperMetaName != 'DEFAULT' &&
        upperMetaName != 'N/A' &&
        upperMetaName != 'UNKNOWN' &&
        upperMetaName != 'UNKNOWN SETUP' &&
        upperMetaName != 'NULL';

    if (hasValidMetaName) {
      return metaName;
    }

    final String resolvedName = resolvedSetup?.setupName.trim() ?? '';
    if (resolvedName.isNotEmpty) {
      return resolvedName;
    }

    return 'Default';
  }

  List<AnalysisSection> _sectionsFor(TelemetryChannel channel) {
    final bool isAdvanced = AppConfig.instance.isAdvancedMode;

    if (channel == TelemetryChannel.combined) {
      if (isAdvanced) {
        return [
          AnalysisSection.summary,
          AnalysisSection.travel,
          AnalysisSection.travelCloud, // Only Advanced
          AnalysisSection.speed, // Speed Cloud - Only Advanced
          AnalysisSection.dynamicBalance,
        ];
      } else {
        return [
          AnalysisSection.summary,
          AnalysisSection.travel,
          AnalysisSection.dynamicBalance,
        ];
      }
    } else {
      // Single Channel (Fork/Shock)
      if (isAdvanced) {
        return [
          AnalysisSection.summary,
          AnalysisSection.travel,
          AnalysisSection.speed,
          AnalysisSection.damping, // Only Advanced
          AnalysisSection.extra, // Only Advanced
        ];
      } else {
        return [
          AnalysisSection.summary,
          AnalysisSection.travel,
          AnalysisSection.speed,
        ];
      }
    }
  }

  Future<void> _runAnalysis(File file, {TelemetryChannel? channel}) async {
    if (channel != null && _lastAnalyzedFile?.path == file.path && _resultsCache.containsKey(channel)) {
      setState(() {
        _selectedChannel = channel;
        _analysisResult = _resultsCache[channel];
        final available = _sectionsFor(_selectedChannel);
        if (!available.contains(_activeSection)) {
          if (_selectedChannel == TelemetryChannel.combined) {
            if (_activeSection == AnalysisSection.summary) {
              _activeSection = AnalysisSection.travel;
            } else if (_activeSection == AnalysisSection.damping) {
              _activeSection = AnalysisSection.travelCloud;
            } else {
              _activeSection = available.first;
            }
          } else {
            if (_activeSection == AnalysisSection.travelCloud) {
              _activeSection = AnalysisSection.travel;
            } else if (_activeSection == AnalysisSection.dynamicBalance) {
              _activeSection = AnalysisSection.summary;
            } else {
              _activeSection = available.first;
            }
          }
        }
      });
      return;
    }

    setState(() {
      _resultsCache.clear();
      _isAnalyzing = true;
      if (channel != null) {
        _selectedChannel = channel;
      }
    });

    try {
      final settings = AppConfig.instance;
      final String csvData = await file.readAsString();

      // Extract the name and make it uppercase for consistency with the table
      final String fileName = file.path.split('/').last.replaceAll('.csv', '').toUpperCase();

      // Limit the preview to the first 500 lines efficiently
      String limitedPreview = "";
      try {
        final stream = file.openRead();
        final lines = await stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .take(500)
            .toList();
        limitedPreview = lines.join('\n');
      } catch (e) {
        // Fallback if the stream fails
        final List<String> allLines = const LineSplitter().convert(csvData);
        limitedPreview = allLines.take(500).join('\n');
      }
      widget.onCsvPreviewReady?.call(fileName, limitedPreview);

      // 1. Setup Resolution (Priority: Metadata, Fallback: ActiveSetup)
      final meta = await _readMetadata(file);
      final metaSetup = _extractBikeSetupFromMetadata(meta);
      final BikeSetup? resolvedSetup = metaSetup ?? BikeSetupManager.instance.activeSetup;

      if (resolvedSetup == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Missing setup: select or create a setup")),
          );
        }
        setState(() {
          _isAnalyzing = false;
        });
        return;
      }

      final setupCtx = BikeSetupAnalysisContext(
        maxForkTravel: resolvedSetup.maxForkTravel,
        wheelTravel: resolvedSetup.wheelTravel,
        maxShockTravel: resolvedSetup.maxShockTravel,
        lrStart: resolvedSetup.lrStart,
        lrSag: resolvedSetup.lrSag,
        lrEnd: resolvedSetup.lrEnd,
      );

      final input = _AnalysisInput(
        csvData: csvData,
        gridSize: settings.gridSize,
        bottomOutPercentage: settings.bottomOutThreshold / 100.0,
        cycleLengthThresholdPct: settings.cycleLengthThresholdPct,
        timeThresholdMs: settings.timeThresholdMs,
        bottomOutMinGapMs: settings.bottomOutMinGapMs,
        aMinForkMm: settings.aMinForkMm,
        aMinShockMm: settings.aMinShockMm,
        nConfirm: settings.nConfirm,
        packDownMaxGapMs: settings.packDownMaxGapMs,
        packDownRecoveryThreshold: settings.packDownRecoveryThreshold,
        packDownMinAmplitudePct: settings.packDownMinAmplitudePct,
        packDownMaxAmplitudePct: settings.packDownMaxAmplitudePct,
        packDownMinSequencePairs: settings.packDownMinSequencePairs,
        packDownMinEvents: settings.packDownMinEvents,
        speedBalanceTargetSlope: settings.speedBalanceTargetRatio,
        speedBalanceScoreDMax: settings.speedBalanceScoreDMax,
        balanceWeakR2Ratio: AppConfig.balanceWeakR2Ratio,
        minCyclesForBalance: settings.minCyclesForBalance,
        deadBandOnForkMmS: settings.deadBandOnForkMmS,
        deadBandOnShockMmS: settings.deadBandOnShockMmS,
        deadBandOffFactor: settings.deadBandOffFactor,
        dampingGridSizeMm: settings.dampingGridSizeMm,
        dampingGridSizeV: settings.dampingGridSizeV,
        balanceCycleThreshold: settings.balanceTimeTolerancePct / 100.0,
        pauseMinSeconds: settings.pauseMinSeconds,
        excludePausesFromMetrics: settings.excludePausesFromMetrics,
        pauseThresholdMs: (settings.pauseMinSeconds * 1000).toInt(),
        setupContext: setupCtx,
      );

      final resultsMap = await compute(_performAnalysisTask, input);

      if (resolvedSetup != null && mounted) {
        final ruleInput = RuleInput.fromAnalysis(resultsMap, resolvedSetup, AppConfig.instance);
        final ruleResult = RuleEngine.run(ruleInput);
        setState(() {
          _ruleResult = ruleResult;
        });
      }

      if (!mounted) return;
      
      setState(() {
        _lastAnalyzedFile = file;
        _resultsCache.clear();
        _resultsCache.addAll(resultsMap);
        _currentFileName = fileName;
        _analyzedFileSetup = _resolveDisplayedSetupName(meta, resolvedSetup);
        _analysisResult = _resultsCache[_selectedChannel];
        _isAnalyzing = false;
        
        // Final section adjustment for new channel
        final available = _sectionsFor(_selectedChannel);
        if (!available.contains(_activeSection)) {
          _activeSection = available.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Analysis failed: $e")),
      );
    }
  }

  // --- UI BUILDING ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: SafeArea(
        child: Column(
          children: [
            if (_analysisResult != null) _buildAnalysisHeader(),
            Expanded(
              child: _isAnalyzing
                  ? const Center(child: CircularProgressIndicator(color: Colors.orange))
                  : _analysisResult == null
                      ? _buildFileTable()
                      : _buildAnalysisDashboard(),
            ),
          ],
        ),
      ),
    );
  }

  // Header ottimizzato: File e Setup in colonna (stesso font), pulsanti sotto
  Widget _buildAnalysisHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _currentFileName ?? "",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    Text(
                      "Setup: $_analyzedFileSetup",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _analysisResult = null;
                    _ruleResult = null;
                  });
                  widget.onAnalysisClosed?.call();
                },
                child: const Icon(Icons.close, size: 28, color: Colors.black54),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Riga selettori: Insight Button + Canali
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildInsightButton(),
                const SizedBox(width: 16), // Separazione visiva
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.all(2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: TelemetryChannel.values.map((c) {
                      final isSelected = _selectedChannel == c;
                      String label;
                      switch (c) {
                        case TelemetryChannel.fork:
                          label = "FORK";
                          break;
                        case TelemetryChannel.shock:
                          label = "SHOCK";
                          break;
                        case TelemetryChannel.combined:
                          label = "COMBINED";
                          break;
                      }
                      return GestureDetector(
                        onTap: () {
                          if (_lastAnalyzedFile != null) _runAnalysis(_lastAnalyzedFile!, channel: c);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? Colors.orange : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isSelected ? Colors.white : Colors.grey[600],
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightButton() {
    return GestureDetector(
      onTap: _showQuickInsight,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.indigo.shade400, Colors.purple.shade600],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.indigo.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: const Icon(
          Icons.auto_awesome,
          color: Colors.white,
          size: 20,
        ),
      ),
    );
  }

  void _showQuickInsight() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildInsightSheet(),
    );
  }

  Widget _buildInsightSheet() {
    final forkRes = _resultsCache[TelemetryChannel.fork];
    final shockRes = _resultsCache[TelemetryChannel.shock];
    final combRes = _resultsCache[TelemetryChannel.combined];

    final sessionWarnings = forkRes?.sessionWarnings ?? shockRes?.sessionWarnings ?? combRes?.sessionWarnings ?? [];

    final bool noIssues = _ruleResult != null && _ruleResult!.actions.isEmpty && _ruleResult!.notes.isEmpty && sessionWarnings.isEmpty;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: ListView(
          controller: controller,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const Text("Quick Insights", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),

            // 1. WARNINGS (Motore di regole)
            if (_ruleResult != null && _ruleResult!.warnings.isNotEmpty) ...[
              const _InsightHeader(title: "SYSTEM ALERTS", color: Colors.orange),
              ..._ruleResult!.warnings.map((w) {
                final displayId = RuleTexts.displayId(w.ruleId);
                final prefix = displayId.isNotEmpty ? "($displayId) " : "";
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text("• $prefix${w.title}: ${w.message}",
                      style: const TextStyle(fontSize: 12, color: Colors.redAccent, fontWeight: FontWeight.w500)),
                );
              }),
              const SizedBox(height: 16),
            ],

            // SESSION ALERTS (Global recording events)
            if (sessionWarnings.isNotEmpty) ...[
              const _InsightHeader(title: "SESSION ALERTS", color: Colors.redAccent),
              ...sessionWarnings.map((w) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text("• $w", style: const TextStyle(fontSize: 12, color: Colors.redAccent, fontWeight: FontWeight.w500)),
              )),
              const SizedBox(height: 16),
            ],

            // FORK DATA
            if (forkRes != null) ...[
              const _InsightHeader(title: "FORK SUMMARY", color: Colors.blue),
              _insightRow("Dynamic SAG", "${forkRes.dynamicSag.toInt()} mm (${(forkRes.dynamicSag / forkRes.forkMaxTravel * 100).toInt()}% )"),
              _insightRow("Max Travel", "${forkRes.maxDisplacement.toInt()} mm (${(forkRes.maxDisplacement / forkRes.forkMaxTravel * 100).toInt()}% )"),
              _insightRow("Bottom out / Full", "${forkRes.bottomOutCount} / ${forkRes.fullBottomOutCount}"),
              _insightRow("P95 Speed (C/R)", "${percentile(forkRes.compressionPeakSpeeds, 0.95).toInt()} / ${percentile(forkRes.extensionPeakSpeeds, 0.95).toInt()} mm/s"),
              _insightRow("C/R Ratio", (percentile(forkRes.extensionPeakSpeeds, 0.5) > 0) 
                  ? (percentile(forkRes.compressionPeakSpeeds, 0.5) / percentile(forkRes.extensionPeakSpeeds, 0.5)).toStringAsFixed(2)
                  : "N/A"),
              ...forkRes.warnings.map((w) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text("• $w", style: const TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold)),
              )),
              const SizedBox(height: 16),
            ],

            // SHOCK DATA
            if (shockRes != null) ...[
              const _InsightHeader(title: "SHOCK SUMMARY", color: Colors.green),
              _insightRow("Dynamic SAG", "${shockRes.dynamicSag.toInt()} mm (${(shockRes.dynamicSag / shockRes.wheelMaxTravel * 100).toInt()}% )"),
              _insightRow("Max Travel", "${shockRes.maxDisplacement.toInt()} mm (${(shockRes.maxDisplacement / shockRes.wheelMaxTravel * 100).toInt()}% )"),
              _insightRow("Bottom out / Full", "${shockRes.bottomOutCount} / ${shockRes.fullBottomOutCount}"),
              _insightRow("P95 Speed (C/R)", "${percentile(shockRes.compressionPeakSpeeds, 0.95).toInt()} / ${percentile(shockRes.extensionPeakSpeeds, 0.95).toInt()} mm/s"),
              _insightRow("C/R Ratio", (percentile(shockRes.extensionPeakSpeeds, 0.5) > 0) 
                  ? (percentile(shockRes.compressionPeakSpeeds, 0.5) / percentile(shockRes.extensionPeakSpeeds, 0.5)).toStringAsFixed(2)
                  : "N/A"),
              ...shockRes.warnings.map((w) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text("• $w", style: const TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold)),
              )),
              const SizedBox(height: 16),
            ],

            // COMBINED DATA
            if (combRes != null) ...[
              const _InsightHeader(title: "BALANCE INSIGHTS", color: Colors.purple),
              _insightRow(
                "C/R Balance Score", 
                "${combRes.dynamicBalance.isCompressionAvailable ? combRes.dynamicBalance.compressionScore.toInt() : 'N/A'} / ${combRes.dynamicBalance.isReboundAvailable ? combRes.dynamicBalance.reboundScore.toInt() : 'N/A'} pts"
              ),
              _insightRow("Time Balanced", "${combRes.balanceTime.balancedPct.toInt()}% of ride"),
              ...combRes.warnings.map((w) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text("• $w", style: const TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold)),
              )),
              const SizedBox(height: 16),
            ],

            // 2. SUGGESTIONS
            if (_ruleResult != null && _ruleResult!.actions.isNotEmpty) ...[
              const _InsightHeader(title: "SUGGESTIONS", color: Colors.indigo),
              Text(RuleEngine.adviceFooter, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              Text(RuleEngine.prudenceWarning, style: const TextStyle(fontSize: 10, color: Colors.grey)),
              const SizedBox(height: 8),
              ..._ruleResult!.actions.map((r) => _buildSuggestionCard(r)),
              const SizedBox(height: 16),
            ],

            // 3. NOTES
            if (_ruleResult != null && _ruleResult!.notes.isNotEmpty) ...[
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: true,
                  title: const Text("Additional Notes", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey)),
                  childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                  children: _ruleResult!.notes.map((n) {
                    final displayId = RuleTexts.displayId(n.ruleId);
                    final titleText = displayId.isNotEmpty ? "($displayId) ${n.title}" : n.title;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(titleText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87))),
                              if (n.experimental) _buildBadge(RuleTexts.experimentalBadge, Colors.purple),
                              if (n.smallSample) _buildBadge(RuleTexts.smallSampleBadge, Colors.orange),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(n.message, style: const TextStyle(fontSize: 12, color: Colors.black87)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],

            if (noIssues)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text("No issues found for this ride.", style: TextStyle(color: Colors.grey, fontSize: 13)),
                ),
              ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // Helper per la card dei suggerimenti
  Widget _buildSuggestionCard(RuleResponse r) {
    final displayId = RuleTexts.displayId(r.ruleId);
    final titleText = displayId.isNotEmpty ? "($displayId) ${r.title}" : r.title;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(titleText, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.indigo))),
                if (r.experimental) _buildBadge(RuleTexts.experimentalBadge, Colors.purple),
                if (r.smallSample) _buildBadge(RuleTexts.smallSampleBadge, Colors.orange),
              ],
            ),
            const SizedBox(height: 12),
            Text(RuleTexts.whyHeader, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
            ...r.metrics.entries.map((e) => Text("• ${e.key}: ${e.value}", style: const TextStyle(fontSize: 12))),
            const SizedBox(height: 12),
            Text(RuleTexts.whatToDoHeader, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
            Text(r.message, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            if (r.feelKey != null) ...[
              const SizedBox(height: 12),
              Text(RuleTexts.howItFeelsHeader, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
              Text(RuleTexts.getFeeling(r.feelKey), style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(4), border: Border.all(color: color.withOpacity(0.5))),
      child: Text(text, style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: color)),
    );
  }

  Widget _insightRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  // --- UI: TABELLA DEI FILE LOCALI  ---

  Widget _buildFileTable() {
    if (_files.isEmpty) {
      return const Center(
        child: Text("No downloaded rides found.", style: TextStyle(color: Colors.grey)),
      );
    }

    return ListView.builder(
      itemCount: _files.length,
      itemBuilder: (context, index) {
        final file = _files[index];

        // 1. Pulizia nome file: togliamo l'estensione .csv e rendiamo tutto maiuscolo
        final fileNameRaw = file.path.split('/').last;
        final fileNameDisplay = fileNameRaw.replaceAll('.csv', '').toUpperCase();

        return FutureBuilder<Map<String, String>>(
          // Usiamo la funzione esistente per leggere i metadati
          future: _readMetadata(file),
          builder: (context, snapshot) {
            String date = "N/A";
            String duration = "N/A";
            String setupName = "DEFAULT";

            if (snapshot.hasData) {
              final meta = snapshot.data!;
              // Recuperiamo data e durata dai metadati
              date = meta['date'] ?? "N/A";
              duration = meta['duration'] ?? "N/A";

              // USIAMO LA TUA FUNZIONE ESISTENTE:
              // Questa funzione estrae l'oggetto BikeSetup completo
              final bikeSetup = _extractBikeSetupFromMetadata(meta);
              if (bikeSetup != null) {
                setupName = bikeSetup.setupName;
              } else {
                // Fallback se il JSON non è presente: proviamo a leggere la stringa semplice
                setupName = _getDisplaySetupName(meta['config'] ?? meta['setup']);
              }
            }

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Titolo: Nome File
                    Text(
                      fileNameDisplay,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87),
                    ),
                    const SizedBox(height: 4),
                    // Setup in Arancione
                    Text(
                      "SETUP: ${setupName.toUpperCase()}",
                      style: const TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    // Riga Metadati: Data e Durata
                    Row(
                      children: [
                        Text(
                          "DATE: $date",
                          style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                        ),
                        const SizedBox(width: 24),
                        Text(
                          "DUR: $duration",
                          style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                    const Divider(height: 16, thickness: 0.5),
                    // Riga Pulsanti Azione
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.share, color: Colors.blueAccent, size: 22),
                          tooltip: 'Share',
                          onPressed: () => _shareFile(file),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_note, color: Colors.indigo, size: 22),
                          tooltip: 'Rename',
                          onPressed: () => _showRenameDialog(file, fileNameRaw),
                        ),
                        IconButton(
                          icon: const Icon(Icons.content_cut, color: Colors.teal, size: 22),
                          tooltip: 'Trim',
                          onPressed: () => _showTrimDialog(file, fileNameDisplay, duration),
                        ),
                        IconButton(
                          icon: const Icon(Icons.analytics, color: Colors.orange, size: 22),
                        tooltip: 'Analyze',
                        onPressed: () => _runAnalysis(file),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 22),
                          tooltip: 'Delete',
                          onPressed: () => _deleteFile(file),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Barra dei Tab (Sottomenu)
  Widget _buildAnalysisDashboard() {
    // Determiniamo quali sezioni mostrare in base al canale
    final List<AnalysisSection> sections = _sectionsFor(_selectedChannel);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          color: Colors.white,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(2),
            child: Row(
              children: sections.map((s) {
                final isSelected = _activeSection == s;
                
                // Etichetta speciale per il tab combinato
                String label = s.name.toUpperCase();
                if (_selectedChannel == TelemetryChannel.combined) {
                  if (s == AnalysisSection.summary) label = "SUMMARY";
                  if (s == AnalysisSection.travel) label = "TRAVEL";
                  if (s == AnalysisSection.travelCloud) label = "TRAVEL CLOUD";
                  if (s == AnalysisSection.speed) label = "SPEED CLOUD";
                  if (s == AnalysisSection.dynamicBalance) label = "DYN BALANCE";
                }

                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _activeSection = s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.orange : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: isSelected ? [BoxShadow(color: Colors.orange.withValues(alpha: 0.3), blurRadius: 4, offset: const Offset(0, 2))] : null,
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : Colors.grey[600],
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _buildActiveSectionView()),
      ],
    );
  }

  Widget _buildActiveSectionView() {
    final res = _analysisResult!;
    
    // Gestione specifica per il canale combinato
    if (_selectedChannel == TelemetryChannel.combined) {
      switch (_activeSection) {
        case AnalysisSection.summary:
          return _buildCombinedSummaryView(res);
        case AnalysisSection.travel:
          return _buildCombinedTravelHistogramView(res);
        case AnalysisSection.travelCloud:
          return _buildCombinedCloudView(res);
        case AnalysisSection.speed:
          return _buildCombinedSpeedView(res);
        case AnalysisSection.dynamicBalance:
          return _buildCombinedDynamicBalanceView(res);
        default:
          return _buildCombinedSummaryView(res);
      }
    }

    // Viste standard per Fork/Shock
    switch (_activeSection) {
      case AnalysisSection.summary:
        return _buildSummaryView(res);
      case AnalysisSection.travel:
        return _buildTravelView(res);
      case AnalysisSection.speed:
        return _buildSpeedView(res);
      case AnalysisSection.damping:
        return _buildDampingView(res);
      case AnalysisSection.extra:
        return _buildExtraView(res);
      default:
        return _buildSummaryView(res);
    }
  }

  // --- VISTE COMBINED (FRONT vs REAR WHEEL) ---

  /// Vista riassuntiva per il canale combinato (BBIndex e grafico temporale)
  Widget _buildCombinedSummaryView(AnalysisResult res) {
    final records = res.allRecords;
    if (records.isEmpty) return const Center(child: Text("No data"));

    // 1. Recuperiamo i travel massimi (Forcella vs Ruota Posteriore)
    //final double forkMax = res.forkMaxTravel;
    //final double wheelMax = res.wheelMaxTravel;

    // 2. Metriche di bilanciamento (Già calcolate nell'isolato di analisi)
    final balanceMetrics = res.balanceTime;
    final bbiMetrics = res.bbi;

    // Calcolo colore ed etichetta BBI basato sul valore con segno
    final double bbi = bbiMetrics.bbi;
    final double absBbi = bbi.abs();
    Color bbiColor;
    String bbiLabel;

    if (absBbi < 20) {
      bbiLabel = "Balanced";
      bbiColor = Colors.green.shade600;
    } else if (absBbi < 50) {
      bbiLabel = "Moderate imbalance";
      bbiColor = bbi > 0 ? Colors.blue : Colors.orange;
    } else if (absBbi < 80) {
      bbiLabel = "Significant imbalance";
      bbiColor = bbi > 0 ? Colors.blue.shade700 : Colors.orange.shade800;
    } else {
      bbiLabel = "Severe imbalance";
      bbiColor = bbi > 0 ? Colors.indigo.shade900 : Colors.red.shade900;
    }

    final String bbiValue = "${bbi > 0 ? '+' : ''}${bbi.toStringAsFixed(1)}";

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          if (res.sessionWarnings.isNotEmpty || res.warnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  ...res.sessionWarnings.map((w) => _buildWarningContainer(w, isSession: true)),
                  ...res.warnings.map((w) => _buildWarningContainer(w, isSession: false, channel: res.analyzedChannel)),
                ],
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              MetricTile(
                label: "BBIndex",
                value: bbiValue,
                color: bbiColor,
                subLabel: bbiLabel,
              ),
              MetricTile(
                label: "BALANCED",
                value: "${balanceMetrics.balancedPct.toInt()}%",
                color: Colors.green,
              ),
              MetricTile(
                label: "UNB. FRONT",
                value: "${balanceMetrics.frontUnbalancedPct.toInt()}%",
                color: Colors.orange,
              ),
              MetricTile(
                label: "UNB. SHOCK",
                value: "${balanceMetrics.rearUnbalancedPct.toInt()}%",
                color: Colors.blue,
              ),
            ],
          ),
          if (res.hasPause) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                MetricTile(
                  label: "PAUSE TIME",
                  value: _formatTime(res.totalPauseSec),
                  color: Colors.grey,
                ),
                MetricTile(
                  label: "ACTIVE TIME",
                  value: _formatTime(res.activeDurationSec),
                  color: Colors.green.shade700,
                ),
                MetricTile(
                  label: "PAUSE COUNT",
                  value: res.pauses.length.toString(),
                  color: Colors.grey,
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            "TRAVEL COMPARISON (0-100%)",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const Text(
            "Orange: Fork | Blue: Shock",
            style: TextStyle(fontSize: 10, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          SizedBox(height: 300, child: _buildTimeChart(res)),
        ],
      ),
    );
  }

  Widget _buildCombinedTravelHistogramView(AnalysisResult res) {
    if (res.allRecords.isEmpty) return const Center(child: Text("No data"));

    final forkHist = res.forkTravelHistogram;
    final shockHist = res.shockTravelHistogram;

    final double rawMaxFork = forkHist.values.isEmpty ? 0 : forkHist.values.reduce(max) * 100.0;
    final double rawMaxShock = shockHist.values.isEmpty ? 0 : shockHist.values.reduce(max) * 100.0;
    final double rawMax = max(rawMaxFork, rawMaxShock);
    final double paddedMax = (rawMax * 1.1).ceilToDouble().clamp(5.0, 100.0);

    final labelBins = {
      kTravelZoneExtPct.toInt(),
      kTravelZoneSagPct.toInt(),
      kTravelZoneDeepPct.toInt(),
      100
    };
    
    final double bucketSize = AppConfig.instance.travelBucketPct;
    final List<int> fullRangeBins = [];
    for (double i = bucketSize; i <= 100.001; i += bucketSize) {
      fullRangeBins.add(i.round());
    }
    final allBins = {...fullRangeBins, ...labelBins}.toList()..sort();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // 1. TravelDeltaMetricsRow
          TravelDeltaMetricsRow(
            medianDelta: res.travelMedianPct - res.shockTravelMedianPct,
            peakDelta: res.travelPeakPct - res.shockTravelPeakPct,
            p95Delta: res.travelP95Pct - res.shockTravelP95Pct,
          ),
          const SizedBox(height: 12),

          // 2. Stacked Histogram
          SizedBox(
            height: 220,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final double chartWidth = constraints.maxWidth;
                final int numGroups = allBins.length;
                final double effectiveWidth = chartWidth - 40;
                
                final double responsiveRodWidth = (effectiveWidth / numGroups * 0.75).clamp(1.0, 16.0);
                final bool isNarrow = chartWidth < 340;

                Widget buildChart({required bool isFork, required bool showAxes}) {
                  final hist = isFork ? forkHist : shockHist;
                  final color = isFork 
                      ? Colors.orange.withValues(alpha: 0.5) 
                      : Colors.blue.withValues(alpha: 0.5);
                  
                  return BarChart(
                    BarChartData(
                      minY: 0,
                      maxY: paddedMax,
                      gridData: FlGridData(
                        show: showAxes, 
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: Colors.grey.withValues(alpha: 0.15),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(
                        show: showAxes,
                        border: Border(
                          left: BorderSide(color: Colors.grey.shade300, width: showAxes ? 1 : 0),
                          bottom: BorderSide(color: Colors.grey.shade400, width: showAxes ? 1 : 0),
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            getTitlesWidget: (v, meta) {
                              if (!showAxes) return const SizedBox.shrink();
                              return SideTitleWidget(
                                axisSide: meta.axisSide,
                                child: Text('${v.toInt()}%', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (v, meta) {
                              if (!showAxes) return const SizedBox.shrink();
                              final vi = v.toInt();
                              if (labelBins.contains(vi)) {
                                return SideTitleWidget(
                                  axisSide: meta.axisSide,
                                  child: Text(
                                    '$vi%', 
                                    style: TextStyle(
                                      fontSize: isNarrow ? 8 : 10, 
                                      fontWeight: FontWeight.bold
                                    )
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                        ),
                      ),
                      barGroups: allBins.map((bin) {
                        final val = (hist[bin] ?? 0) * 100.0;
                        return BarChartGroupData(
                          x: bin,
                          barRods: [
                            BarChartRodData(
                              toY: val,
                              color: color,
                              width: responsiveRodWidth,
                              borderRadius: BorderRadius.zero,
                            ),
                          ],
                        );
                      }).toList(),
                      barTouchData: BarTouchData(
                        enabled: showAxes,
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => Colors.blueGrey.withValues(alpha: 0.9),
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            final bin = group.x.toInt();
                            final fVal = (forkHist[bin] ?? 0) * 100.0;
                            final sVal = (shockHist[bin] ?? 0) * 100.0;
                            return BarTooltipItem(
                              'Bin: $bin%\nFork: ${fVal.toStringAsFixed(1)}%\nShock: ${sVal.toStringAsFixed(1)}%',
                              const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                }

                return Stack(
                  children: [
                    buildChart(isFork: false, showAxes: true),
                    IgnorePointer(
                      child: buildChart(isFork: true, showAxes: false),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // 3. Chart Title
          const Text(
            "COMBINED TRAVEL DISTRIBUTION",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 12),

          // 4. Legend
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildSimpleLegendItem(Colors.orange.withValues(alpha: 0.7), "Fork"),
              const SizedBox(width: 20),
              _buildSimpleLegendItem(Colors.blue.withValues(alpha: 0.7), "Shock"),
            ],
          ),
          const SizedBox(height: 12),

          // 7. Notes / Warnings
          if (res.travelMismatchWarning != null)
            _buildWarningContainer(res.travelMismatchWarning!, isSession: false, channel: res.analyzedChannel),
        ],
      ),
    );
  }



  Widget _buildSimpleLegendItem(Color color, String label) {
    return Row(
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildCombinedCloudView(AnalysisResult res) {
    final records = res.allRecords;
    if (records.isEmpty) return const Center(child: Text("No data"));
    final double forkMax = res.forkMaxTravel;
    final double wheelMax = res.wheelMaxTravel;

    final int cloudMax = AppConfig.instance.cloudMaxPoints;
    final int step = (records.length / cloudMax).ceil().clamp(1, 99999);
    final List<FlSpot> spots = [];
    final List<Color> dotColors = [];

    for (int i = 0; i < records.length; i += step) {
      final int fState = res.cloudForkState.length > i ? res.cloudForkState[i] : 0;
      final int rState = res.cloudRearState.length > i ? res.cloudRearState[i] : 0;
      if (fState == 0 || rState == 0) continue;

      spots.add(FlSpot(
        (records[i].forkMm / forkMax * 100).clamp(0, 100),
        (records[i].rearWheelMm / wheelMax * 100).clamp(0, 100),
      ));
      dotColors.add((fState == rState) ? Colors.green : Colors.orange);
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          const Text(
            "TRAVEL CLOUD",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
          const Text(
            "instantaneous view, not diagnostic",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: Colors.grey),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: LineChart(
              LineChartData(
                minX: 0, maxX: 100,
                minY: 0, maxY: 100,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  getDrawingHorizontalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                  getDrawingVerticalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: Colors.grey.shade300)),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    axisNameWidget: const Text("Shock %", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    sideTitles: SideTitles(showTitles: true, reservedSize: 35, interval: 20, getTitlesWidget: (v, m) => Text("${v.toInt()}%", style: const TextStyle(fontSize: 9))),
                  ),
                  bottomTitles: AxisTitles(
                    axisNameWidget: const Text("Fork Travel %", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    sideTitles: SideTitles(showTitles: true, reservedSize: 30, interval: 20, getTitlesWidget: (v, m) => Text("${v.toInt()}%", style: const TextStyle(fontSize: 9))),
                  ),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [const FlSpot(0, 0), const FlSpot(100, 100)],
                    color: Colors.black.withValues(alpha: 0.2),
                    barWidth: 1.5,
                    dashArray: [5, 5],
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: spots,
                    show: true,
                    color: Colors.transparent,
                    barWidth: 0,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        final Color c = dotColors[index];
                        return FlDotCirclePainter(radius: 1.8, color: c.withValues(alpha: 0.5), strokeWidth: 0);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _CloudLegend(),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildCombinedSpeedView(AnalysisResult res) {
    final records = res.allRecords;
    if (records.isEmpty) return const Center(child: Text("No data available"));

    final double forkMax = res.forkMaxTravel;
    final double wheelMax = res.wheelMaxTravel;

    // 1. Calcolo del limite massimo degli assi in %/s
    double currentMaxPct = 0;
    for (final r in records) {
      final double fV = (r.forkVelocity / forkMax * 100).abs();
      final double rV = (r.rearWheelVelocity / wheelMax * 100).abs();
      if (fV > currentMaxPct) currentMaxPct = fV;
      if (rV > currentMaxPct) currentMaxPct = rV;
    }
    
    double maxLimit = ((currentMaxPct * 1.05) / 50).ceil() * 50.0;
    if (maxLimit < 100) maxLimit = 100;
    final double minLimit = -maxLimit;
    final double labelInterval = (maxLimit / 4 / 50).round() * 50.0;

    // 2. Downsampling (max 5000 punti)
    final int cloudMax = AppConfig.instance.cloudMaxPoints;
    final int step = (records.length / cloudMax).ceil().clamp(1, 99999);
    final List<ScatterSpot> spots = [];

    for (int i = 0; i < records.length; i += step) {
      final int fState = res.cloudForkState.length > i ? res.cloudForkState[i] : 0;
      final int rState = res.cloudRearState.length > i ? res.cloudRearState[i] : 0;
      if (fState == 0 || rState == 0) continue;

      final double x = (records[i].forkVelocity / forkMax * 100);
      final double y = (records[i].rearWheelVelocity / wheelMax * 100);
      
      final Color pointColor = (fState == rState) ? Colors.green : Colors.orange;

      spots.add(ScatterSpot(
        x, y,
        dotPainter: FlDotCirclePainter(
          radius: 1.5,
          color: pointColor.withValues(alpha: 0.5),
          strokeWidth: 0,
        ),
      ));
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          const Text(
            "SPEED CLOUD",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
          const Text(
            "instantaneous view, not diagnostic",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: Colors.grey),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: ScatterChart(
              ScatterChartData(
                minX: minLimit, maxX: maxLimit,
                minY: minLimit, maxY: maxLimit,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  getDrawingHorizontalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                  getDrawingVerticalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    axisNameWidget: const Text("Shock speed (%/s)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      interval: labelInterval,
                      getTitlesWidget: (v, m) => Text(v.toInt().toString(), style: const TextStyle(fontSize: 8)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    axisNameWidget: const Text("Fork speed (%/s)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: labelInterval,
                      getTitlesWidget: (v, m) => Text(v.toInt().toString(), style: const TextStyle(fontSize: 8)),
                    ),
                  ),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: Colors.grey.shade300)),
                scatterSpots: spots,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _CloudLegend(),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Color _getBalanceScoreColor(double logDiff, bool isCompression) {
    final double threshold = AppConfig.instance.balanceTimeTolerancePct / 100.0;
    if (isCompression) {
      if (logDiff <= threshold) return Colors.green.shade700;
      if (logDiff <= threshold * 2.0) return Colors.orange.shade700;
      return Colors.red.shade700;
    } else {
      // Rebound often needs a bit more leeway, but we still scale with threshold
      final double rebThreshold = threshold * 2.0;
      if (logDiff <= rebThreshold) return Colors.green.shade700;
      if (logDiff <= rebThreshold * 1.75) return Colors.orange.shade700;
      return Colors.red.shade700;
    }
  }

  Widget _buildCombinedDynamicBalanceView(AnalysisResult res) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: "COMPRESSION BALANCE"),
              Tab(text: "REBOUND BALANCE"),
            ],
            labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildDynamicBalanceChart(
                  title: "COMPRESSION BALANCE (CSR)",
                  subtitle: res.dynamicBalance.isCompressionAvailable
                      ? "CSR: ${res.dynamicBalance.compressionRatio.toStringAsFixed(2)} (>1 Front Fast) | Score: ${res.dynamicBalance.compressionScore.toInt()}%"
                      : "Insufficient data",
                  forkPoints: res.forkCompCycles,
                  rearPoints: res.rearCompCycles,
                  colorFork: Colors.orange,
                  colorRear: Colors.blue,
                  balancedTime: res.dynamicBalance.compBalancedTime,
                  unbalancedTime: res.dynamicBalance.compUnbalancedTime,
                  forkSlope: res.dynamicBalance.forkCompSlope,
                  rearSlope: res.dynamicBalance.rearCompSlope,
                  forkIntercept: res.dynamicBalance.forkCompIntercept,
                  rearIntercept: res.dynamicBalance.rearCompIntercept,
                  logDiff: res.dynamicBalance.compLogDiff, // Passiamo la deviazione della compressione
                  isCompression: true,
                  isAvailable: res.dynamicBalance.isCompressionAvailable,
                  forkR2: res.dynamicBalance.forkCompR2,
                  rearR2: res.dynamicBalance.rearCompR2,
                ),
                _buildDynamicBalanceChart(
                  title: "REBOUND BALANCE (RSR)",
                  subtitle: res.dynamicBalance.isReboundAvailable
                      ? "RSR: ${res.dynamicBalance.reboundRatio.toStringAsFixed(2)} (>1 Front Fast) | Score: ${res.dynamicBalance.reboundScore.toInt()}%"
                      : "Insufficient data",
                  forkPoints: res.forkRebCycles,
                  rearPoints: res.rearRebCycles,
                  colorFork: Colors.orange,
                  colorRear: Colors.blue,
                  balancedTime: res.dynamicBalance.rebBalancedTime,
                  unbalancedTime: res.dynamicBalance.rebUnbalancedTime,
                  forkSlope: res.dynamicBalance.forkRebSlope,
                  rearSlope: res.dynamicBalance.rearRebSlope,
                  forkIntercept: res.dynamicBalance.forkRebIntercept,
                  rearIntercept: res.dynamicBalance.rearRebIntercept,
                  logDiff: res.dynamicBalance.rebLogDiff, // Passiamo la deviazione del ritorno
                  isCompression: false,
                  isAvailable: res.dynamicBalance.isReboundAvailable,
                  forkR2: res.dynamicBalance.forkRebR2,
                  rearR2: res.dynamicBalance.rearRebR2,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDynamicBalanceChart({
    required String title,
    required String subtitle,
    required List<DynamicCyclePoint> forkPoints,
    required List<DynamicCyclePoint> rearPoints,
    required Color colorFork,
    required Color colorRear,
    required double balancedTime,
    required double unbalancedTime,
    required double forkSlope,
    required double rearSlope,
    required double forkIntercept,
    required double rearIntercept,
    required double logDiff,
    required bool isCompression,
    required bool isAvailable,
    required double forkR2,
    required double rearR2,
  }) {
    double maxVel = 500.0;
    for (var p in [...forkPoints, ...rearPoints]) {
      if (p.velocityPctS > maxVel) maxVel = p.velocityPctS;
    }
    maxVel = ((maxVel * 1.1) / 100).ceil() * 100.0;

    double maxX = 40.0;
    for (var p in [...forkPoints, ...rearPoints]) {
      if (p.amplitudePct > maxX) maxX = p.amplitudePct;
    }
    maxX = (maxX / 10).ceil() * 10.0;

    final List<FlSpot> forkRegression = [
      FlSpot(0, forkIntercept),
      FlSpot(maxX, forkSlope * maxX + forkIntercept)
    ];
    final List<FlSpot> rearRegression = [
      FlSpot(0, rearIntercept),
      FlSpot(maxX, rearSlope * maxX + rearIntercept)
    ];

    final totalTime = balancedTime + unbalancedTime;
    final balancedPct = totalTime > 0 ? (balancedTime / totalTime * 100).toInt() : 0;

    final bool showWeakRelationWarning = isAvailable && (forkR2 < 0.3 || rearR2 < 0.3);

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          Expanded(
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: maxX,
                minY: 0,
                maxY: maxVel,
                gridData: FlGridData(
                  show: true,
                  horizontalInterval: 200,
                  verticalInterval: 10,
                  getDrawingHorizontalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                  getDrawingVerticalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    axisNameWidget: const Text("Peak Speed (%/s)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 35,
                        interval: 200,
                        getTitlesWidget: (v, m) => Text(v.toInt().toString(), style: const TextStyle(fontSize: 8))),
                  ),
                  bottomTitles: AxisTitles(
                    axisNameWidget: const Text("Cycle Amplitude %", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: 10,
                        getTitlesWidget: (v, m) => Text("${v.toInt()}%", style: const TextStyle(fontSize: 8))),
                  ),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: Colors.grey.shade300)),
                lineBarsData: [
                  if (isAvailable) ...[
                    LineChartBarData(
                        spots: forkRegression, color: colorFork.withValues(alpha: 0.6), barWidth: 2, dotData: const FlDotData(show: false)),
                    LineChartBarData(
                        spots: rearRegression, color: colorRear.withValues(alpha: 0.6), barWidth: 2, dotData: const FlDotData(show: false)),
                  ],
                  LineChartBarData(
                    spots: forkPoints.map((p) => FlSpot(p.amplitudePct, p.velocityPctS)).toList(),
                    show: true,
                    barWidth: 0,
                    dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, bar, index) =>
                            FlDotCirclePainter(radius: 3, color: colorFork.withValues(alpha: 0.7), strokeWidth: 0)),
                  ),
                  LineChartBarData(
                    spots: rearPoints.map((p) => FlSpot(p.amplitudePct, p.velocityPctS)).toList(),
                    show: true,
                    barWidth: 0,
                    dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, bar, index) =>
                            FlDotCirclePainter(radius: 3, color: colorRear.withValues(alpha: 0.7), strokeWidth: 0)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (showWeakRelationWarning) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Text(
                "Low accuracy: weak relationship",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9, color: Colors.orange.shade900, fontWeight: FontWeight.bold),
              ),
            ),
          ],
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildLegendItem("FORK", colorFork),
                const SizedBox(width: 4),
                _buildLegendItem("SHOCK", colorRear),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // --- VISTE DETTAGLIATE STANDARD ---
  Widget _buildSummaryView(AnalysisResult res) {
    final config = AppConfig.instance;
    final double maxT = res.channelMaxTravel;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (res.sessionWarnings.isNotEmpty || res.warnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  ...res.sessionWarnings.map((w) => _buildWarningContainer(w, isSession: true)),
                  ...res.warnings.map((w) => _buildWarningContainer(w, isSession: false, channel: res.analyzedChannel)),
                ],
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (res.analyzedChannel != TelemetryChannel.combined)
                MetricTile(
                  label: "Dynamic SAG",
                  value: "${res.dynamicSag.toInt()} mm\n${(res.dynamicSag / maxT * 100).toInt()}%",
                ),
              MetricTile(
                label: "Max Travel",
                value: "${res.maxDisplacement.toStringAsFixed(1)} mm\n${(res.maxDisplacement / maxT * 100).toStringAsFixed(1)}%",
              ),
              MetricTile(
                label: "Bottom out",
                value: "${res.bottomOutCount} / ${res.fullBottomOutCount}",
              ),
              MetricTile(
                label: "C/R Ratio",
                value: _calculateCRRatio(res),
              ),
            ],
          ),
          if (res.hasPause) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                MetricTile(
                  label: "Pause Time",
                  value: _formatTime(res.totalPauseSec),
                  color: Colors.grey,
                ),
                MetricTile(
                  label: "Active Time",
                  value: _formatTime(res.activeDurationSec),
                  color: Colors.green.shade700,
                ),
                MetricTile(
                  label: "Pauses",
                  value: res.pauses.length.toString(),
                  color: Colors.grey,
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(
            config.titleTimeChart.toUpperCase(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _selectedChannel == TelemetryChannel.fork
                ? "Orange: Fork travel | Blue: Fork velocity"
                : _selectedChannel == TelemetryChannel.shock
                    ? "Orange: Shock travel | Blue: Shock velocity"
                    : "Orange: Fork travel | Blue: Shock travel",
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 9.5, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 292,
            child: _buildTimeChart(res),
          ),
        ],
      ),
    );
  }

  String _calculateCRRatio(AnalysisResult res) {
    if (res.compressionPeakSpeeds.isEmpty || res.extensionPeakSpeeds.isEmpty) return "N/A";

    final stats = SpeedStats.compute(
      res.compressionPeakSpeeds,
      res.extensionPeakSpeeds,
      0, // threshold irrelevant for total C/R
    );

    return stats.crRatio?.toStringAsFixed(2) ?? "N/A";
  }

  String _speedSectionDescription() {
    if (_selectedChannel == TelemetryChannel.fork) {
      return "Fork compression and rebound velocities";
    }
    if (_selectedChannel == TelemetryChannel.shock) {
      return "Shock compression and rebound velocities";
    }
    return "Compression and rebound velocities";
  }

  String _dampingSectionDescription() {
    return "Peak speed by position in the stroke";
  }

  Widget _buildTimeChart(AnalysisResult res) {
    final List<TelemetryRecord> records = res.allRecords;
    if (records.isEmpty) {
      return const Center(child: Text("No data available"));
    }

    final settings = AppConfig.instance;
    final channel = res.analyzedChannel;
    final double maxTravel = res.channelMaxTravel;
    final int threshold = settings.maxChartPoints;
    final double pixelsPerSecond = settings.pixelsPerSecond;

    // Shock chart is for presentation only and stays in wheel domain.
    double posOf(TelemetryRecord r) => channel == TelemetryChannel.shock ? r.rearWheelMm : r.displacementFor(channel);
    double velOf(TelemetryRecord r) => channel == TelemetryChannel.shock ? r.rearWheelMmS : r.velocityFor(channel);

    final int firstTsUs = records.first.timestampUs;
    final int lastTsUs = records.last.timestampUs;
    final double duration = (lastTsUs - firstTsUs) / 1000000.0;

    final List<double> velocities;
    double maxVel = 0;
    double minVel = 0;

    if (channel != TelemetryChannel.combined) {
      velocities = records.map<double>((r) => velOf(r)).toList();
      maxVel = velocities.reduce((a, b) => a > b ? a : b);
      minVel = velocities.reduce((a, b) => a < b ? a : b);

      if (maxVel == minVel) {
        maxVel += 1;
        minVel -= 1;
      }
    } else {
      velocities = [];
    }

    final List<FlSpot> fullPos = [];
    final List<FlSpot> fullVel = [];
    final List<FlSpot> fullPosShock = [];

    final double forkMax = res.forkMaxTravel;
    final double wheelMax = res.wheelMaxTravel;

    for (final r in records) {
      final double t = (r.timestampUs - firstTsUs) / 1000000.0;

      if (channel == TelemetryChannel.combined) {
        // Normalize to percentage (0-100) for the Combined channel
        fullPos.add(FlSpot(t, (r.forkMm / forkMax * 100).clamp(0, 100)));
        fullPosShock.add(FlSpot(t, (r.rearWheelMm / wheelMax * 100).clamp(0, 100)));
      } else {
        fullPos.add(FlSpot(t, posOf(r)));
        fullVel.add(
          FlSpot(
            t,
            (velOf(r) - minVel) / (maxVel - minVel) * maxTravel,
          ),
        );
      }
    }

    final List<FlSpot> sPos = List<FlSpot>.from(LTTBDownsampler.sample(fullPos, threshold));
    final List<FlSpot> sVel = channel == TelemetryChannel.combined ? <FlSpot>[] : List<FlSpot>.from(LTTBDownsampler.sample(fullVel, threshold));
    final List<FlSpot> sPosShock = channel == TelemetryChannel.combined ? List<FlSpot>.from(LTTBDownsampler.sample(fullPosShock, threshold)) : <FlSpot>[];

    final double width = max(duration * pixelsPerSecond, 1);
    final double minWidth = MediaQuery.of(context).size.width - 100;

    double xInterval;
    if (duration <= 20) {
      xInterval = 2;
    } else if (duration <= 60) {
      xInterval = 5;
    } else if (duration <= 180) {
      xInterval = 10;
    } else if (duration <= 600) {
      xInterval = 30;
    } else {
      xInterval = 60;
    }

    final double chartMaxY = channel == TelemetryChannel.combined ? 100 : maxTravel;

    final double sagY = res.dynamicSag.clamp(0, maxTravel);
    final double boY = (maxTravel * settings.bottomOutThreshold / 100.0).clamp(0, maxTravel);

    // Prepare horizontal lines based on the channel
    List<HorizontalLine> horizontalLines = [];

    if (channel == TelemetryChannel.combined) {
      // For the Combined channel: Two SAG lines (Fork and Rear) in % and NO Bottom Out
      final double fSagPct = (ShockAnalyzer.calculateDynamicSag(records, TelemetryChannel.fork) / forkMax * 100).clamp(0, 100);
      final double rSagPct = (ShockAnalyzer.calculateDynamicSag(records, TelemetryChannel.shock) / wheelMax * 100).clamp(0, 100);

      horizontalLines = [
        HorizontalLine(
          y: fSagPct,
          color: Colors.orange,
          strokeWidth: 2,
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 6),
            labelResolver: (_) => 'FORK SAG ${fSagPct.toInt()}%',
            style: const TextStyle(fontSize: 9, color: Colors.orange, fontWeight: FontWeight.bold, backgroundColor: Colors.white70),
          ),
        ),
        HorizontalLine(
          y: rSagPct,
          color: Colors.blue,
          strokeWidth: 2,
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 30), // Offset to avoid label overlap
            labelResolver: (_) => 'SHOCK SAG ${rSagPct.toInt()}%',
            style: const TextStyle(fontSize: 9, color: Colors.blue, fontWeight: FontWeight.bold, backgroundColor: Colors.white70),
          ),
        ),
      ];
    } else {
      // For single channels: Standard SAG line and BOTTOM OUT line
      horizontalLines = [
        HorizontalLine(
          y: sagY,
          color: Colors.deepOrange,
          strokeWidth: 2,
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 6),
            labelResolver: (_) => 'DYNAMIC SAG',
            style: const TextStyle(fontSize: 10, color: Colors.deepOrange, fontWeight: FontWeight.bold, backgroundColor: Colors.white70),
          ),
        ),
        HorizontalLine(
          y: boY,
          color: Colors.red,
          strokeWidth: 2,
          dashArray: [5, 5],
          label: HorizontalLineLabel(
            show: true,
            alignment: Alignment.topLeft,
            padding: const EdgeInsets.only(left: 6, bottom: 2),
            labelResolver: (_) => 'BOTTOM OUT',
            style: const TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.bold, backgroundColor: Colors.white70),
          ),
        ),
      ];
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 42,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: chartMaxY,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    interval: channel == TelemetryChannel.combined ? 20 : (maxTravel <= 80 ? 10 : 20),
                    getTitlesWidget: (v, meta) => SideTitleWidget(
                      axisSide: meta.axisSide,
                      child: Text(
                        channel == TelemetryChannel.combined ? "${v.toInt()}%" : v.toInt().toString(),
                        style: TextStyle(
                          fontSize: 9,
                          color: channel == TelemetryChannel.combined ? Colors.grey : Colors.orange,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24, // Spazio per allineare lo zero con il grafico centrale
                    getTitlesWidget: (v, m) => const SizedBox.shrink(),
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(spots: [const FlSpot(0, 0)], show: false),
              ],
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: max(minWidth, width),
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: duration <= 0 ? 1 : duration,
                  minY: 0,
                  maxY: chartMaxY,
                  clipData: const FlClipData.none(),
                  lineTouchData: const LineTouchData(enabled: false),
                  gridData: FlGridData(
                    show: settings.showChartGrid,
                    drawVerticalLine: true,
                    getDrawingHorizontalLine: (_) => FlLine(color: Colors.grey.withValues(alpha: 0.12), strokeWidth: 1),
                    getDrawingVerticalLine: (_) => FlLine(color: Colors.grey.withValues(alpha: 0.12), strokeWidth: 1),
                  ),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: horizontalLines,
                    verticalLines: res.pauses.map((p) {
                      final x1 = (p.startTimeUs - firstTsUs) / 1000000.0;
                      final x2 = (p.endTimeUs - firstTsUs) / 1000000.0;
                      return VerticalLine(
                        x: (x1 + x2) / 2,
                        color: Colors.grey.withValues(alpha: 0.15),
                        strokeWidth: max((x2 - x1) * pixelsPerSecond, 1.0),
                      );
                    }).toList(),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        interval: xInterval,
                        getTitlesWidget: (v, meta) {
                          if (v < 0 || v > duration) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(
                              '${v.toInt()}s',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.25)),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: sPos,
                      isCurved: false,
                      color: Colors.orange,
                      barWidth: 1.5,
                      dotData: const FlDotData(show: false),
                    ),
                    if (channel == TelemetryChannel.combined)
                      LineChartBarData(
                        spots: sPosShock,
                        isCurved: false,
                        color: Colors.blue,
                        barWidth: 1.5,
                        dotData: const FlDotData(show: false),
                      )
                    else
                      LineChartBarData(
                        spots: sVel,
                        isCurved: false,
                        color: Colors.lightBlue.withValues(alpha: 0.35),
                        barWidth: 1.0,
                        dotData: const FlDotData(show: false),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (channel != TelemetryChannel.combined)
          SizedBox(
            width: 58,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: chartMaxY,
                clipData: const FlClipData.none(),
                lineTouchData: const LineTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 54,
                      interval: maxTravel <= 80 ? 10 : 20,
                      getTitlesWidget: (value, meta) {
                        final v = ((value / maxTravel) * (maxVel - minVel) + minVel).toInt();
                        return SideTitleWidget(
                          axisSide: meta.axisSide,
                          child: Text(
                            '$v',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.blue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24, // Spazio per allineare lo zero con il grafico centrale
                    getTitlesWidget: (v, m) => const SizedBox.shrink(),
                  ),
                ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: const [],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTravelView(AnalysisResult res) {
    final settings = AppConfig.instance;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // 1. Compact Metrics Rows (Position & Time)
          CompactTravelMetricsRow(
            median: res.travelMedianPct,
            peak: res.travelPeakPct,
            p95: res.travelP95Pct,
          ),
          const SizedBox(height: 8),
          CompactTravelZonesRow(
            ext: res.travelExtPct,
            sag: res.travelSagPct,
            act: res.travelActivePct,
            deep: res.travelDeepPct,
          ),
          const SizedBox(height: 16),

          // 2. Travel Distribution
          SizedBox(height: 220, child: _buildTravelHistogram(res)),
          const SizedBox(height: 12),
          Text(
            settings.titleTravelDist,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),

          // 4. Stroke Distribution
          SizedBox(height: 250, child: _buildLengthHistogram(res)),
          const SizedBox(height: 12),
          Text(
            settings.titleStrokeLength,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          // 5. Notes / Warnings
          if (res.travelMismatchWarning != null)
            _buildWarningContainer(res.travelMismatchWarning!, isSession: false, channel: res.analyzedChannel),
        ],
      ),
    );
  }

  Widget _buildSpeedHistogramBellCurve(
    AnalysisResult res,
    double maxC,
    double maxR,
  ) {
    final double globalMax = max(maxC, maxR);
    if (globalMax <= 0) return const SizedBox.shrink();

    final Map<int, int> buckets = {};
    const int numBuckets = 20;
    final double bucketWidth = globalMax / numBuckets;

    for (int i = 1; i <= numBuckets; i++) {
      buckets[i] = 0;
      buckets[-i] = 0;
    }

    for (final s in res.compressionPeakSpeeds) {
      int b = (s / bucketWidth).floor() + 1;
      b = b.clamp(1, numBuckets);
      buckets[b] = (buckets[b] ?? 0) + 1;
    }

    for (final s in res.extensionPeakSpeeds) {
      int b = (s / bucketWidth).floor() + 1;
      b = b.clamp(1, numBuckets);
      buckets[-b] = (buckets[-b] ?? 0) + 1;
    }

    final sorted = buckets.keys.toList()..sort();

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.center,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(
          show: true,
          border: const Border(
            bottom: BorderSide(color: Colors.black, width: 1),
          ),
        ),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (v, m) {
                final double speed = v.abs() * bucketWidth;
                if (v == 0) return const SizedBox.shrink();
                
                final int idx = v.abs().toInt();
                if (idx == 5 || idx == 10 || idx == 15 || idx == 20) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6.0),
                    child: Text(
                      '${speed.toInt()}',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        barGroups: sorted
            .map(
              (k) => BarChartGroupData(
                x: k,
                barRods: [
                  BarChartRodData(
                    toY: (buckets[k] ?? 0).toDouble(),
                    color: k > 0 ? Colors.red.withValues(alpha: 0.7) : Colors.blue.withValues(alpha: 0.7),
                    width: 5.5,
                    borderRadius: BorderRadius.zero,
                  ),
                ],
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildLengthHistogram(AnalysisResult res) {
    final compPct = res.compressionCyclePct;
    final extPct = res.extensionCyclePct;
    final double bucketSize = AppConfig.instance.travelBucketPct;

    if (compPct.isEmpty && extPct.isEmpty) {
      return const Center(child: Text("No events detected."));
    }

    final Map<int, int> buckets = {};
    for (double i = bucketSize; i <= 100.001; i += bucketSize) {
      buckets[i.round()] = 0;
      buckets[-i.round()] = 0;
    }

    for (final pct in compPct) {
      int b = ((pct / bucketSize).floor() * bucketSize).round();
      b = b.clamp(0, 100 - bucketSize.toInt());
      buckets[b + bucketSize.toInt()] = (buckets[b + bucketSize.toInt()] ?? 0) + 1;
    }

    for (final pct in extPct) {
      int b = ((pct / bucketSize).floor() * bucketSize).round();
      b = b.clamp(0, 100 - bucketSize.toInt());
      buckets[-(b + bucketSize.toInt())] = (buckets[-(b + bucketSize.toInt())] ?? 0) + 1;
    }

    final sorted = buckets.keys.toList()..sort();
    final double rodWidth = (bucketSize <= 1.0) ? 1.5 : (bucketSize <= 2.5 ? 3.5 : 4.0);

    return BarChart(
      BarChartData(
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, m) {
                final av = v.abs().toInt();
                if (av == kTravelZoneExtPct.toInt() || 
                    av == kTravelZoneSagPct.toInt() || 
                    av == kTravelZoneDeepPct.toInt() || 
                    av == 100) {
                  return Text(
                    '$av%',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        barGroups: sorted
            .map(
              (k) => BarChartGroupData(
                x: k,
                barRods: [
                  BarChartRodData(
                    toY: (buckets[k] ?? 0).toDouble(),
                    color: k >= 0 ? Colors.red.withValues(alpha: 0.6) : Colors.blue.withValues(alpha: 0.6),
                    width: rodWidth,
                    borderRadius: BorderRadius.zero,
                  ),
                ],
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildTravelHistogram(AnalysisResult res) {
    if (res.travelHistogram.isEmpty) {
      return const Center(child: Text('No travel data'));
    }

    final double rawMax = res.travelHistogram.values.map((e) => e.toDouble() * 100.0).reduce((a, b) => a > b ? a : b);
    final double paddedMax = (rawMax * 1.1).ceilToDouble().clamp(5.0, 100.0);

    /* double yInterval;
    if (paddedMax <= 10) {
      yInterval = 2;
    } else if (paddedMax <= 25) {
      yInterval = 5;
    } else {
      yInterval = 10;
    } */

    return BarChart(
      BarChartData(
        minY: 0,
        maxY: paddedMax,
        gridData: const FlGridData(
          show: true,
          drawVerticalLine: false,
        ),
        borderData: FlBorderData(
          show: true,
          border: Border(
            left: BorderSide(color: Colors.grey.shade300, width: 1),
            bottom: BorderSide(color: Colors.grey.shade400, width: 1),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: 1,
              getTitlesWidget: (v, meta) {
                final vi = v.toInt();
                if (vi == kTravelZoneExtPct.toInt() || 
                    vi == kTravelZoneSagPct.toInt() || 
                    vi == kTravelZoneDeepPct.toInt() || 
                    vi == 100) {
                  return SideTitleWidget(
                    axisSide: meta.axisSide,
                    child: Text(
                      '$vi%',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
        barGroups: res.travelHistogram.entries.map((e) {
          final double bucketSize = AppConfig.instance.travelBucketPct;
          final double rodWidth = (bucketSize <= 1.0) ? 2.0 : (bucketSize <= 2.5 ? 5.0 : 12.0);
          return BarChartGroupData(
            x: e.key,
            barRods: [
              BarChartRodData(
                toY: e.value * 100.0,
                color: _getTravelColor(e.key),
                width: rodWidth,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(1)),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Color _getTravelColor(int p) {
    if (p <= kTravelZoneExtPct) return Colors.yellow.shade700;
    if (p <= kTravelZoneSagPct) return Colors.orange;
    if (p <= kTravelZoneDeepPct) return Colors.green;
    return Colors.red;
  }

  Widget _buildSpeedView(AnalysisResult res) {
    final settings = AppConfig.instance;

    final double threshold = settings.speedThreshold;

    final stats = SpeedStats.compute(
      res.compressionPeakSpeeds,
      res.extensionPeakSpeeds,
      threshold,
    );

    // Recuperiamo i warning SZ3 per questa zona
    final sz3Warnings = res.warnings.where((w) => w.startsWith("SZ3|")).toList();

    // Controllo campioni (almeno 50 per affidabilità)
    List<String> lowSampleWarnings = [];
    if (stats.comp.count < 50) lowSampleWarnings.add("Total Compression (${stats.comp.count} samples)");
    if (stats.ext.count < 50) lowSampleWarnings.add("Total Rebound (${stats.ext.count} samples)");
    if (stats.compLS.count < 50) lowSampleWarnings.add("Low Speed Comp (${stats.compLS.count} samples)");
    if (stats.compHS.count < 50) lowSampleWarnings.add("High Speed Comp (${stats.compHS.count} samples)");
    if (stats.extLS.count < 50) lowSampleWarnings.add("Low Speed Reb (${stats.extLS.count} samples)");
    if (stats.extHS.count < 50) lowSampleWarnings.add("High Speed Reb (${stats.extHS.count} samples)");

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      child: Column(
        children: [
          if (sz3Warnings.isNotEmpty)
            ...sz3Warnings.map((w) => _buildWarningContainer(w, isSession: false, channel: res.analyzedChannel)),

          if (lowSampleWarnings.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.yellow.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Low data consistency! Fewer than 50 samples in: ${lowSampleWarnings.join(', ')}",
                      style: const TextStyle(fontSize: 10, color: Colors.black87, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),

          // RIGA 1: MAX, MED e RATIO TOTALE
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MetricTile(label: "MAX Comp/Reb", value: "${stats.comp.max.toInt()} / ${stats.ext.max.toInt()}"),
              MetricTile(label: "MED Comp/Reb", value: "${stats.comp.medianVal.toInt()} / ${stats.ext.medianVal.toInt()}"),
              MetricTile(label: "C/R Ratio", value: stats.crRatio?.toStringAsFixed(2) ?? "N/A"),
            ],
          ),
          const SizedBox(height: 16),

          // RIGA 2: P95
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MetricTile(label: "P95 Comp/Reb", value: "${stats.comp.p95.toInt()} / ${stats.ext.p95.toInt()}"),
              const Spacer(),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 16),

          // RIGA 3: LS, HS e RATIO LS/HS
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MetricTile(label: "LS Comp/Reb", value: "${stats.compLS.medianVal.toInt()} / ${stats.extLS.medianVal.toInt()}"),
              MetricTile(label: "HS Comp/Reb", value: "${stats.compHS.medianVal.toInt()} / ${stats.extHS.medianVal.toInt()}"),
              MetricTile(label: "C/R LS / HS", value: "${stats.crRatioLS?.toStringAsFixed(2) ?? "N/A"} / ${stats.crRatioHS?.toStringAsFixed(2) ?? "N/A"}"),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(height: 220, child: _buildSpeedHistogramBellCurve(res, stats.comp.max, stats.ext.max)),
          const SizedBox(height: 8),
          Text(
            settings.titleSpeedDist,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            _speedSectionDescription(),
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildBalanceScore(res),
              _buildBiasIndicator(res),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(height: 320, child: _buildSpeedBalanceScatter(res)),
          const SizedBox(height: 8),
          Text(
            settings.titleDampingBalance,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            _selectedChannel == TelemetryChannel.shock ? "Shock speed balance" : "Compression vs rebound speed balance",
            style: const TextStyle(fontSize: 10, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceScore(AnalysisResult res) {
    final bool insufficient = !res.speedBalanceAvailable;
    final double score = res.speedBalanceScore;
    return Expanded(
      child: Column(
        children: [
          const Text(
            "BALANCE SCORE",
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 11,
              color: Colors.blueGrey,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            insufficient ? "N/A" : "${score.toStringAsFixed(1)}%",
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: insufficient ? Colors.grey : Colors.orange,
            ),
          ),
          if (insufficient)
            const Text(
              "Insufficient data",
              style: TextStyle(fontSize: 9, color: Colors.grey),
            ),
        ],
      ),
    );
  }

  Widget _buildBiasIndicator(AnalysisResult res) {
    final bool insufficient = !res.speedBalanceAvailable;
    final double bias = res.speedBiasPct;
    if (insufficient) {
      return const Expanded(child: SizedBox());
    }

    final levels = AppConfig.instance.speedBiasLevelsPct;
    final absBias = bias.abs();
    
    String text = "Balanced Rebound";
    Color color = Colors.green;
    
    if (absBias > levels[2]) {
      color = Colors.red;
      text = bias > 0 ? "Severe Fast Rebound" : "Severe Slow Rebound";
    } else if (absBias > levels[1]) {
      color = Colors.orange;
      text = bias > 0 ? "Moderate Fast Rebound" : "Moderate Slow Rebound";
    } else if (absBias > levels[0]) {
      color = Colors.yellow.shade700;
      text = bias > 0 ? "Slight Fast Rebound" : "Slight Slow Rebound";
    }

    return Expanded(
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              disabledThumbColor: color,
              disabledActiveTrackColor: color.withValues(alpha: 0.3),
              disabledInactiveTrackColor: Colors.grey.shade300,
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            ),
            child: Slider(
              value: bias.clamp(-50, 50).toDouble(),
              min: -50,
              max: 50,
              onChanged: null,
            ),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Slow", style: TextStyle(fontSize: 9, color: Colors.grey)),
              Text("0", style: TextStyle(fontSize: 9, color: Colors.grey)),
              Text("Fast", style: TextStyle(fontSize: 9, color: Colors.grey)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDampingView(AnalysisResult res) {
    final config = AppConfig.instance;
    final double maxTravel = res.channelMaxTravel;

    // Usiamo dampingPlotPoints per performance e fedeltà (peak-preserving)
    final points = res.dampingPlotPoints;
    if (points.isEmpty) {
      return const Center(child: Text("No damping data available."));
    }

    // SZ3: Forziamo l'asse X in percentuale (0-100%)
    double toDisplayX(double mm) => (mm / maxTravel * 100).clamp(0, 100);

    // Calcolo limiti asse X
    const double maxX = 100.0;
    const double minX = 0;

    // Calcolo limiti asse Y (Velocità)
    double absMaxY = 0;
    for (final p in points) {
      absMaxY = max(absMaxY, p.velocity.abs());
    }
    absMaxY = (absMaxY / 500).ceil() * 500.0;
    absMaxY = max(absMaxY, 1000);
    final double minY = -absMaxY;
    final double maxY = absMaxY;

    // Trend line di compressione (Theil-Sen: y = mx + q)
    double mComp = res.dampingCompSlope;
    double qComp = res.dampingCompIntercept;

    // Se x' = x / maxTravel * 100, allora x = x' * maxTravel / 100
    // y = m * (x' * maxTravel / 100) + q => y = (m * maxTravel / 100) * x' + q
    mComp = mComp * maxTravel / 100.0;

    final List<FlSpot> trendComp = _buildClippedLineSpots(
      m: mComp,
      q: qComp,
      minX: minX,
      maxX: maxX,
      minY: 0,
      maxY: maxY,
    );

    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "SPEED VS TRAVEL",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _dampingSectionDescription(),
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Stack(
              children: [
                LineChart(
                  LineChartData(
                    minX: minX, maxX: maxX,
                    minY: minY, maxY: maxY,
                    clipData: const FlClipData.all(),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: true,
                      getDrawingHorizontalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                      getDrawingVerticalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
                    ),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(
                        axisNameWidget: const Text("Velocity (mm/s)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                        sideTitles: SideTitles(showTitles: true, reservedSize: 35, interval: 500, getTitlesWidget: (v, m) => Text(v.toInt().toString(), style: const TextStyle(fontSize: 8))),
                      ),
                      bottomTitles: AxisTitles(
                        axisNameWidget: const Text("Position (%)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                        sideTitles: SideTitles(showTitles: true, reservedSize: 25, interval: 25, getTitlesWidget: (v, m) => Text(v.toInt().toString(), style: const TextStyle(fontSize: 8))),
                      ),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    borderData: FlBorderData(show: true, border: Border.all(color: Colors.grey.shade300)),
                    extraLinesData: ExtraLinesData(
                      horizontalLines: [HorizontalLine(y: 0, color: Colors.black, strokeWidth: 1.2)],
                      verticalLines: [
                        if (res.analyzedChannel != TelemetryChannel.combined)
                          VerticalLine(
                            x: toDisplayX(res.dynamicSag),
                            color: Colors.orange.withValues(alpha: 0.5),
                            strokeWidth: 2,
                            dashArray: [5, 5],
                            label: VerticalLineLabel(show: true, alignment: Alignment.topRight, labelResolver: (_) => "SAG", style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.orange)),
                          ),
                      ],
                    ),
                    lineBarsData: [
                      if (trendComp.length >= 2)
                        LineChartBarData(
                          spots: trendComp,
                          color: Colors.red.withValues(alpha: 0.8),
                          barWidth: 2,
                          dotData: const FlDotData(show: false),
                        ),
                      // Punti scatter (decimati)
                      LineChartBarData(
                        spots: points.map((p) => FlSpot(toDisplayX(p.position), p.velocity)).toList(),
                        show: true,
                        barWidth: 0,
                        dotData: FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                            radius: 1.5,
                            color: spot.y >= 0 ? Colors.orange.withValues(alpha: 0.4) : Colors.blue.withValues(alpha: 0.4),
                            strokeWidth: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const _DampingLegend(),
        ],
      ),
    );
  }


  List<FlSpot> _buildClippedLineSpots({
    required double m,
    required double q,
    required double minX,
    required double maxX,
    required double minY,
    required double maxY,
  }) {
    const double epsilon = 1e-9;
    final List<FlSpot> points = [];

    bool inside(double x, double y) {
      return x >= minX - epsilon && x <= maxX + epsilon && y >= minY - epsilon && y <= maxY + epsilon;
    }

    void addPoint(double x, double y) {
      if (!inside(x, y)) return;

      final exists = points.any(
        (p) => (p.x - x).abs() < epsilon && (p.y - y).abs() < epsilon,
      );

      if (!exists) {
        points.add(FlSpot(x, y));
      }
    }

    addPoint(minX, m * minX + q);
    addPoint(maxX, m * maxX + q);

    if (m.abs() > epsilon) {
      addPoint((minY - q) / m, minY);
      addPoint((maxY - q) / m, maxY);
    } else {
      if (q >= minY - epsilon && q <= maxY + epsilon) {
        addPoint(minX, q);
        addPoint(maxX, q);
      }
    }

    if (points.length < 2) return [];

    points.sort((a, b) {
      final cmpX = a.x.compareTo(b.x);
      if (cmpX != 0) return cmpX;
      return a.y.compareTo(b.y);
    });

    return [points.first, points.last];
  }

  Widget _buildSpeedBalanceScatter(AnalysisResult res) {
    final points = res.speedBalancePlotPoints;
    if (points.isEmpty) {
      return const Center(child: Text("Insufficient data", style: TextStyle(fontSize: 12, color: Colors.grey)));
    }
    final config = AppConfig.instance;
    final threshold = config.speedThreshold;
    
    // Calcolo p95 per gli assi (95% delle velocità compressione e rebound)
    final vCompList = res.speedBalancePoints.map((p) => p.vComp).toList();
    final vRebList = res.speedBalancePoints.map((p) => p.vReb).toList();
    
    final p95Comp = percentile(vCompList, config.speedAxisPercentile);
    final p95Reb = percentile(vRebList, config.speedAxisPercentile);
    
    double maxV = max(p95Comp, p95Reb);
    if (maxV <= 0) maxV = 100;
    maxV = maxV * 1.05;
    
    // Calcolo intervallo pulito per ~5 etichette
    double interval = (maxV / 5.0);
    if (interval > 100) {
      interval = (interval / 100.0).round() * 100.0;
    } else if (interval > 10) {
      interval = (interval / 10.0).round() * 10.0;
    } else {
      interval = interval.roundToDouble();
    }
    if (interval < 1) interval = 1;
    
    maxV = (maxV / interval).ceil() * interval;
    if (maxV <= 0) maxV = 100;

    const double minX = 0;
    final double maxX = maxV;
    const double minY = 0;
    final double maxY = maxV;

    // Regressione Theil-Sen: y = mx
    final List<FlSpot> regressionSpots = [
      const FlSpot(0, 0),
      FlSpot(maxX, res.balanceSpeedRatio * maxX),
    ];

    // Bisettrice: y = x
    final List<FlSpot> bisectorSpots = [
      const FlSpot(0, 0),
      FlSpot(maxX, maxX),
    ];

    // Fascia di tolleranza parallela alla bisettrice: y = x +/- 10% di maxV
    final double toleranceD = maxV * 0.10;
    final List<FlSpot> toleranceUpperSpots = [
      FlSpot(0, toleranceD),
      FlSpot(maxX - toleranceD, maxX),
    ];
    final List<FlSpot> toleranceLowerSpots = [
      FlSpot(toleranceD, 0),
      FlSpot(maxX, maxX - toleranceD),
    ];

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: const FlGridData(show: true),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            axisNameWidget: const Text("Compression Speed (mm/s)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
            sideTitles: SideTitles(
              showTitles: true,
              interval: interval,
              getTitlesWidget: (v, m) => SideTitleWidget(
                axisSide: m.axisSide,
                child: Text('${v.toInt()}', style: const TextStyle(fontSize: 9)),
              ),
            ),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: const Text("Rebound Speed (mm/s)", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: interval,
              getTitlesWidget: (v, m) => SideTitleWidget(
                axisSide: m.axisSide,
                child: Text('${v.toInt()}', style: const TextStyle(fontSize: 9)),
              ),
            ),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.black.withValues(alpha: 0.1)),
        ),
        lineBarsData: [
          // Fascia di tolleranza (verde chiaro tra le due linee di limite)
          LineChartBarData(
            spots: toleranceUpperSpots,
            color: Colors.transparent,
            barWidth: 0,
            dotData: const FlDotData(show: false),
          ),
          LineChartBarData(
            spots: toleranceLowerSpots,
            color: Colors.transparent,
            barWidth: 0,
            dotData: const FlDotData(show: false),
          ),
          // Bisettrice (y=x tratteggiata)
          LineChartBarData(
            spots: bisectorSpots,
            color: Colors.black.withValues(alpha: 0.3),
            barWidth: 1.5,
            dashArray: [5, 5],
            dotData: const FlDotData(show: false),
          ),
          // Regressione (y=mx)
          if (regressionSpots.length >= 2)
            LineChartBarData(
              spots: regressionSpots,
              color: Colors.red.withValues(alpha: 0.8),
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
            ),
          // Scatter
          LineChartBarData(
            spots: points.map((p) => FlSpot(p.vComp, p.vReb)).toList(),
            barWidth: 0,
            color: Colors.transparent,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) {
                final p = points[index];
                Color c = Colors.yellow;
                if (p.vComp < threshold && p.vReb < threshold) {
                  c = Colors.green;
                } else if (p.vComp >= threshold && p.vReb >= threshold) {
                  c = Colors.red;
                }
                return FlDotCirclePainter(radius: 2, color: c.withValues(alpha: 0.6), strokeWidth: 0);
              },
            ),
          ),
        ],
        betweenBarsData: [
          BetweenBarsData(
            fromIndex: 0,
            toIndex: 1,
            color: Colors.green.withValues(alpha: 0.1),
          ),
        ],
        lineTouchData: const LineTouchData(enabled: false),
      ),
    );
  }


  /// Apre la finestra di condivisione di sistema per il file selezionato
  Future<void> _shareFile(File file) async {
    try {
      // Verifichiamo che il file esista prima di condividerlo
      if (await file.exists()) {
        final String fileName = file.path.split('/').last;

        // Prepariamo il file per il sistema (formato XFile)
        final xFile = XFile(file.path);

        // Apre il menu di sistema (Email, WhatsApp, Drive, ecc.)
        await Share.shareXFiles(
          [xFile],
          text: 'Check out my MTB telemetry data from ShockRecord!',
          subject: 'ShockRecord Data: $fileName',
        );
      }
    } catch (e) {
      debugPrint('Error sharing file: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Error sharing file"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildExtraView(AnalysisResult res) {
    final pd = res.packDown;
    final hs = res.harshness;
    final es = res.endStroke;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      child: Column(
        children: [
          ExtraMetricCard(
            title: 'PACK-DOWN INDEX',
            subtitle: 'Recovery between repeated impacts relative to terrain: compare only the same track',
            value: (pd != null && pd.isAvailable) ? pd.packDownPct : 0.0,
            min: 0,
            max: 100,
            valueLabel: (pd != null && pd.isAvailable) ? pd.packDownPct.toStringAsFixed(0) : "N/A",
            statusText: (pd != null && pd.isAvailable) ? _getPackDownStatus(pd.packDownPct) : "Insufficient data",
            color: (pd != null && pd.isAvailable) ? _getPackDownColor(pd.packDownPct) : Colors.grey.shade400,
            secondary: [
              'Considered: ${pd?.consideredCount ?? 0}',
              'Low recovery: ${pd?.lowRecoveryCount ?? 0}',
              'Avg recovery: ${((pd?.avgRecovery ?? 0.0) * 100).toStringAsFixed(0)}%',
            ],
          ),
          const SizedBox(height: 18),
          ExtraMetricCard(
            title: 'IMPACT HARSHNESS',
            subtitle: 'High-speed compression severity relative to this session',
            value: (hs != null && hs.isAvailable) ? hs.index : 0.0,
            min: 0,
            max: 100,
            valueLabel: (hs != null && hs.isAvailable) ? hs.index.toStringAsFixed(0) : "N/A",
            statusText: (hs != null && hs.isAvailable) ? _getHarshnessStatus(hs.index) : "Insufficient data",
            color: (hs != null && hs.isAvailable) ? _getHarshnessColor(hs.index) : Colors.grey.shade400,
            secondary: [
              'Events: ${hs?.eventCount ?? 0}',
              'p95: ${(hs?.p95 ?? 0.0).toStringAsFixed(0)} mm/s',
              'p99: ${(hs?.p99 ?? 0.0).toStringAsFixed(0)} mm/s',
            ],
          ),
          const SizedBox(height: 18),
          ExtraMetricCard(
            title: 'END-STROKE EXPOSURE',
            subtitle: 'Time spent in critical end-stroke zone',
            value: es?.exposurePercent ?? 0.0,
            min: 0,
            max: 3,
            valueLabel: '${(es?.exposurePercent ?? 0.0).toStringAsFixed(2)}%',
            statusText: _getEndStrokeStatus(es?.exposurePercent ?? 0.0),
            color: _getEndStrokeColor(es?.exposurePercent ?? 0.0),
            secondary: [
              'Events: ${es?.eventCount ?? 0}',
              'Avg dur: ${(es?.avgDurationMs ?? 0.0).toStringAsFixed(0)} ms',
              'Max dur: ${(es?.maxDurationMs ?? 0.0).toStringAsFixed(0)} ms',
              'Total: ${(es?.totalDurationMs ?? 0.0).toStringAsFixed(0)} ms',
            ],
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'STROKE COUNT',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total compression and extension cycles detected',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    MetricTile(label: "FORK COMP", value: res.forkCompCount.toString(), color: Colors.orange),
                    MetricTile(label: "FORK EXT", value: res.forkExtCount.toString(), color: Colors.orange),
                    MetricTile(label: "SHOCK COMP", value: res.shockCompCount.toString(), color: Colors.blue),
                    MetricTile(label: "SHOCK EXT", value: res.shockExtCount.toString(), color: Colors.blue),
                  ],
                ),

              ],
            ),
          ),
        ],
      ),
    );
  }


  /* Widget _buildMetricSlider({
    required double value,
    required double min,
    required double max,
    required Color color,
  }) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        disabledThumbColor: color,
        disabledActiveTrackColor: color.withValues(alpha: 0.35),
        disabledInactiveTrackColor: Colors.grey.shade300,
        trackHeight: 8,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: SliderComponentShape.noOverlay,
      ),
      child: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        onChanged: null,
      ),
    );
  } */

  Color _zoneColor4(double value, List<double> limits) {
    if (value <= limits[0]) return Colors.green;
    if (value <= limits[1]) return Colors.yellow.shade700;
    if (value <= limits[2]) return Colors.orange;
    return Colors.red;
  }

  Color _getPackDownColor(double v) => _zoneColor4(v, [15, 30, 50]);

  String _formatTime(double seconds) {
    if (seconds < 0) seconds = 0;
    final int totalSeconds = seconds.round();
    final int minutes = totalSeconds ~/ 60;
    final int remainingSeconds = totalSeconds % 60;
    if (minutes > 0) {
      return "${minutes}m ${remainingSeconds}s";
    } else {
      return "${remainingSeconds}s";
    }
  }

  Widget _buildWarningContainer(String warning, {bool isSession = false, TelemetryChannel? channel}) {
    // Gestione codici interni: se il warning inizia con SZ3|, lo puliamo per l'utente
    String displayMsg = warning;
    bool isSZ3 = warning.startsWith("SZ3|");
    if (isSZ3) {
      displayMsg = warning.substring(4); // Rimuoviamo "SZ3|"
    }

    final Color color = isSession ? Colors.redAccent : Colors.orange;
    final IconData icon = isSession ? Icons.warning_amber_rounded : Icons.info_outline;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              displayMsg,
              style: TextStyle(
                fontSize: 11,
                color: color.withValues(alpha: 0.9),
                fontWeight: (isSession || isSZ3) ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getPackDownStatus(double v) {
    if (v <= 15) return 'Low — suspension recovers well between repeated hits';
    if (v <= 30) return 'Moderate — some reduction in recovery on repeated hits';
    if (v <= 50) return 'High — rebound may be too slow for repeated impacts';
    return 'Severe — strong pack-down tendency';
  }

  Color _getHarshnessColor(double v) => _zoneColor4(v, [20, 40, 60]);

  String _getHarshnessStatus(double v) {
    if (v <= 20) return 'Low — few severe high-speed compression events';
    if (v <= 40) return 'Moderate — some sharp impacts detected';
    if (v <= 60) return 'High — repeated strong compression impacts';
    return 'Severe — many or very strong harsh impacts';
  }

  Color _getEndStrokeColor(double v) {
    if (v <= 0.5) return Colors.green;
    if (v <= 1.0) return Colors.yellow.shade700;
    if (v <= 2.0) return Colors.orange;
    return Colors.red;
  }

  String _getEndStrokeStatus(double v) {
    if (v <= 0.5) return 'Short end-stroke usage, mostly impact-driven';
    if (v <= 1.0) {
      return 'Noticeable time spent in the critical end-stroke zone';
    }
    if (v <= 2.0) return 'High end-stroke dwell during the run';
    return 'Very high end-stroke dwell, likely low support';
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}

class _FileMetadataCache {
  final DateTime lastModified;
  final Map<String, String> metadata;
  _FileMetadataCache({required this.lastModified, required this.metadata});
}

/// Widget per la legenda dei grafici Combined (Travel e Speed Cloud)
class _CloudLegend extends StatelessWidget {
  const _CloudLegend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      children: [
        _legendItem(Colors.green, "In-Phase (Both Comp or Both Reb)"),
        _legendItem(Colors.orange, "Out-of-Phase (Different directions)"),
      ],
    );
  }

  Widget _legendItem(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 9)),
      ],
    );
  }
}

/// Widget per la legenda del grafico Damping
class _DampingLegend extends StatelessWidget {
  const _DampingLegend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      children: [
        _legendItem(Colors.red.withValues(alpha: 0.8), "Red: Compression trend"),
        _legendItem(Colors.orange.withValues(alpha: 0.6), "Orange dots: Compression"),
        _legendItem(Colors.blue.withValues(alpha: 0.6), "Blue dots: Rebound"),
      ],
    );
  }

  Widget _legendItem(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 9)),
      ],
    );
  }
}

// --- WIDGET DI SUPPORTO INSIGHT ---

class _InsightHeader extends StatelessWidget {
  final String title;
  final Color color;

  const _InsightHeader({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 8),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color, letterSpacing: 1),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: color.withOpacity(0.2))),
        ],
      ),
    );
  }
}
