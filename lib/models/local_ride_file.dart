/**
 * SCOPO: Rappresentazione di un file di sessione (ride) memorizzato localmente.
 * COSA FA: Incapsula il file fisico e fornisce metodi per estrarre i metadati (data, setup, durata) 
 *          leggendo le prime righe del file CSV.
 * COLLEGATO A: AnalysisScreen e ManagerScreen per la visualizzazione dell'elenco dei file.
 */
import 'dart:convert';
import 'dart:io';

class LocalRideFile {
  final File file;
  String date = 'N/D';
  String bikeSetup = 'N/D';
  String duration = 'N/D';

  LocalRideFile(this.file);

  String get name => file.path.split('/').last;

  Future<void> readMetadata() async {
    try {
      // Legge solo le prime righe del file per efficienza
      final lines = await file.openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .take(10) // Prende al massimo le prime 10 righe per cercare i metadati
          .toList();

      final startIndex = lines.indexWhere((line) => line.trim() == 'METADATA');
      final endIndex = lines.indexWhere((line) => line.trim() == 'ENDMETADATA');

      // Se i delimitatori non sono trovati o sono nell'ordine sbagliato, esce
      if (startIndex == -1 || endIndex == -1 || startIndex >= endIndex) {
        return;
      }

      // Prende solo le righe effettive dei metadati
      final metadataLines = lines.sublist(startIndex + 1, endIndex);

      for (var line in metadataLines) {
        final parts = line.split(':');
        if (parts.length > 1) {
          final key = parts[0].trim();
          // Unisce il resto delle parti, nel caso in cui il valore contenga dei ':'
          final value = parts.sublist(1).join(':').trim();
          
          if (key == 'Date') date = value;
          if (key == 'BikeSetup' || key == 'ForkSetting') bikeSetup = value;
          if (key == 'Duration') duration = value;
        }
      }
    } catch (e) {
      // In caso di errore, i valori di default verranno mantenuti
      print("Could not parse metadata for ${file.path}: $e");
    }
  }
}
