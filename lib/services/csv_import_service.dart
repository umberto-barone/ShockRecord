/*
  * SCOPO: Importazione di file CSV di telemetria esterni nella memoria dell'applicazione.
  * COSA FA: Gestisce la selezione dei file dal file system, valida il formato ShockRecord
  *         e copia il file nella cartella documenti locale per l'analisi.
  * COLLEGATO A: Utilizzato dalla schermata ManagerScreen per permettere l'analisi di file ottenuti esternamente.
  */

import 'dart:io';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

/// Servizio per importare file CSV di telemetria nella memoria interna dell'app.
class CsvImportService {
  static Future<ImportResult> importCsv() async {
    try {
      // Usiamo il selettore di file di sistema.
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      // Se l'utente annulla la selezione, usciamo.
      if (result == null || result.files.single.path == null) {
        return ImportResult(success: false, message: "No file selected");
      }

      File file = File(result.files.single.path!);
      String rawContent = await file.readAsString();

      // PULIZIA: Sanitizzazione del file per rimuovere sporcizia da Excel/Sheets
      String content = sanitize(rawContent);
      
      // VALIDAZIONE: Verifichiamo il marcatore tipico dei file Shockrecord sul contenuto pulito.
      if (!content.contains('ENDMETADATA')) {
         return ImportResult(success: false, message: "Invalid format: Missing ENDMETADATA marker");
      }

      // VALIDAZIONE COLONNE: Cerchiamo 'us' (tempo), 'fork' (forcella) 
      // e verifichiamo la presenza di 'shock' o 'mono' (ammortizzatore).
      bool hasTime = content.contains('us,');
      bool hasFork = content.contains('fork');
      bool hasShock = content.contains('shock') || content.contains('mono');

      if (!hasTime || !hasFork || !hasShock) {
        return ImportResult(success: false, message: "Invalid format: Missing required telemetry columns (us, fork, shock/mono)");
      }

      // Definiamo il percorso nella cartella documenti dell'app.
      final directory = await getApplicationDocumentsDirectory();
      String originalName = p.basename(file.path);
      String newPath = p.join(directory.path, originalName);

      // GESTIONE COLLISIONI: Se il file esiste già, aggiungiamo un suffisso numerico.
      int counter = 1;
      while (await File(newPath).exists()) {
        String nameWithoutExt = p.basenameWithoutExtension(originalName);
        String ext = p.extension(originalName);
        newPath = p.join(directory.path, "${nameWithoutExt}_$counter$ext");
        counter++;
      }

      // Salviamo il contenuto pulito nella memoria protetta dell'applicazione.
      await File(newPath).writeAsString(content);
      return ImportResult(success: true, message: "Import successful", fileName: p.basename(newPath));

    } catch (e) {
      // Catturiamo eventuali eccezioni (es. permessi negati).
      return ImportResult(success: false, message: "Error importing file: $e");
    }
  }

  /// Pulisce un CSV passato da un foglio di calcolo (Excel/Sheets/Numbers):
  /// virgole in coda, righe vuote, BOM, riga Config rovinata.
  static String sanitize(String text) {
    final out = <String>[];
    // Rimuove il BOM (\uFEFF) se presente e divide in righe
    final lines = const LineSplitter().convert(text.replaceFirst('\uFEFF', ''));
    for (final raw in lines) {
      // Rimuove virgole e spazi in coda aggiunti dai programmi di fogli di calcolo
      var line = raw.trim().replaceAll(RegExp(r'[,\s]+$'), '');
      if (line.isEmpty) continue;

      // Ripara la riga Config se è stata sporcata da doppie virgolette o escape
      if (line.startsWith('Config:') || line.startsWith('"Config:')) {
        int configIdx = line.indexOf('Config:');
        line = 'Config:${repairConfigLine(line.substring(configIdx + 7).trim())}';
      }
      out.add(line);
    }
    return '${out.join('\n')}\n';
  }

  /// Espone la logica di riparazione del JSON per l'uso in AnalysisScreen
  static String repairConfigLine(String c) {
    return _repairConfig(c);
  }

  static String _repairConfig(String c) {
    // 1) Se è già JSON valido, non toccare
    try {
      jsonDecode(c);
      return c;
    } catch (_) {}

    // 2) Riparazione: "" -> ", poi estrazione chiave:valore tollerante
    final flat = c.replaceAll(RegExp(r'"{2,}'), '"');
    final re = RegExp(r'"?([A-Za-z_]\w*)"?\s*:\s*(?:"([^"]*)"|([^,}"\s]+))');
    final map = <String, dynamic>{};
    for (final m in re.allMatches(flat)) {
      final key = m.group(1)!;
      final str = m.group(2);
      final rawVal = m.group(3);
      if (str != null) {
        map[key] = str;
      } else if (rawVal == 'null') {
        map[key] = null;
      } else {
        map[key] = num.tryParse(rawVal!) ?? rawVal;
      }
    }
    // Se troviamo almeno il nome del setup, rigeneriamo un JSON pulito
    return map.containsKey('bikeSetupName') ? jsonEncode(map) : c;
  }
}

/// Classe di supporto per l'esito dell'importazione.
class ImportResult {
  final bool success;
  final String message;
  final String? fileName;

  ImportResult({required this.success, required this.message, this.fileName});
}
