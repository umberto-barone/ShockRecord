/*
  * SCOPO: Funzioni di validazione per i campi di input della UI.
  * COSA FA: Verifica che le stringhe non siano vuote e che i numeri siano validi e positivi.
  * COLLEGATO A: Utilizzato principalmente nei form di SettingScreen e BikeSetup per validare i dati inseriti dall'utente.
  */

class Validators {
  static String? requiredString(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    return null;
  }

  static String? requiredPositiveNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Required';
    }
    final normalized = value.replaceAll(',', '.');
    final n = double.tryParse(normalized);
    if (n == null) {
      return 'Invalid number';
    }
    if (n <= 0) {
      return 'Must be > 0';
    }
    return null;
  }

  static String? optionalNonNegativeNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final normalized = value.replaceAll(',', '.');
    final n = double.tryParse(normalized);
    if (n == null) {
      return 'Invalid number';
    }
    if (n < 0) {
      return 'Must be >= 0';
    }
    return null;
  }

  static String? optionalPositiveNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final normalized = value.replaceAll(',', '.');
    final n = double.tryParse(normalized);
    if (n == null) {
      return 'Invalid number';
    }
    if (n <= 0) {
      return 'Must be > 0';
    }
    return null;
  }
}
