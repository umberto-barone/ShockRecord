/**
 * SCOPO: Modello dati per lo stato del dispositivo hardware (ESP32).
 * COSA FA: Raggruppa le informazioni sulla memoria SD, batteria, stato del sistema e l'elenco 
 *          dei file presenti sul dispositivo per la visualizzazione nel Manager.
 * COLLEGATO A: ManagerScreen (UI), BleService (ricezione dati).
 */
class RideFileInfo {
  final String name;
  final String date;
  final String setting;
  final String duration;
  final String rawMetadata;

  RideFileInfo({
    required this.name,
    required this.date,
    required this.setting,
    required this.duration,
    this.rawMetadata = "",
  });
}

class ManagerPageData {
  final String sdFree;
  final String battery;
  final List<RideFileInfo> files;
  final String systemStatus;
  // Extended system info fields
  final String? firmware;
  final String? macAddress;
  final String? uptime;
  final String? totalFiles;

  ManagerPageData({
    required this.sdFree,
    required this.battery,
    required this.systemStatus,
    required this.files,
    this.firmware,
    this.macAddress,
    this.uptime,
    this.totalFiles,
  });

  ManagerPageData copyWith({
    String? sdFree,
    String? battery,
    List<RideFileInfo>? files,
    String? systemStatus,
    String? firmware,
    String? macAddress,
    String? uptime,
    String? totalFiles,
  }) {
    return ManagerPageData(
      sdFree: sdFree ?? this.sdFree,
      battery: battery ?? this.battery,
      systemStatus: systemStatus ?? this.systemStatus,
      files: files ?? this.files,
      firmware: firmware ?? this.firmware,
      macAddress: macAddress ?? this.macAddress,
      uptime: uptime ?? this.uptime,
      totalFiles: totalFiles ?? this.totalFiles,
    );
  }
}
