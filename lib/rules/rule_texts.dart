/// SCOPO: Centralizzare le stringhe e le descrizioni testuali delle regole.
/// COSA FA: Fornisce traduzioni e formattazione per i titoli, i messaggi e le azioni correttive suggerite dal motore di regole.
/// COLLEGATO A: RuleEngine, RuleResponse.
/// Testi in inglese per il motore di regole.
class RuleTexts {
  static String displayId(String ruleId) {
    if (ruleId.isEmpty) return "";

    // Gestione ID composti da più regole (es. R8_FORK+L2_FORK)
    return ruleId.split('+').map((part) {
      String clean = part
          .replaceAll('_FORK', '')
          .replaceAll('_SHOCK', '')
          .replaceAll('_NOTICE', '')
          .replaceAll('_WEAK', '')
          .replaceAll('_NOTE', '');

      // Damping Zones mapping
      if (clean.contains('N_SAG')) return 'N1';
      if (clean.contains('N_MID')) return 'N2';
      if (clean.contains('N_DEEP')) return 'N3';

      // Balance R12 mapping
      if (clean.startsWith('R12')) return 'R12';

      // F-FR mapping
      if (clean.startsWith('F-FR')) return 'F-FR';

      // IND mapping
      if (clean.startsWith('IND')) return 'IND';

      return clean;
    }).join('+');
  }

  static String getAction(dynamic action) {
    // Converte l'enum RuleAction in testo leggibile
    final s = action.toString().split('.').last;
    return s.replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match.group(1)}').trim().toUpperCase();
  }

  static String getFeeling(String? key) {
    if (key == null) return "";
    final feelings = {
      'harsh_mid': "The suspension feels harsh or 'chattery' in the middle of the stroke.",
      'diving': "The front end dives excessively during braking or steep sections.",
      'bouncy': "The bike feels unstable and bouncy after fast impacts.",
      'dead': "The suspension feels sluggish and lacks 'pop' or energy.",
      'bottoming': "You feel frequent hard thuds on large compressions.",
    };
    return feelings[key] ?? "Characteristic feel: $key";
  }

  static const String prudence = "Suspension tuning affects bike handling. Proceed with caution.";
  static const String whyHeader = "Why:";
  static const String whatToDoHeader = "What to do:";
  static const String howItFeelsHeader = "How it feels:";
  static const String experimentalBadge = "EXPERIMENTAL";
  static const String smallSampleBadge = "SMALL SAMPLE";
}
