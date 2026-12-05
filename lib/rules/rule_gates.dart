/// SCOPO: Implementare i "cancelli" logici per l'attivazione delle regole.
/// COSA FA: Filtra le regole in base alla qualità dei dati, alla durata della sessione o all'intensità dell'attività rilevata (es. Easy Session).
/// COLLEGATO A: RuleEngine, RuleInput.
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_input.dart';
import 'rule_engine.dart';

/// Risultato della valutazione dei Gate.
class RuleGateResult {
  /// Se vero, il motore di regole è completamente disattivato (es. sessione troppo breve).
  final bool rulesDisabled;

  /// Mappa per disattivare canali specifici (es. segnale fuori scala).
  final Map<TelemetryChannel, bool> channelDisabled;

  /// Se vero, le regole sulla forma della distribuzione diventano semplici note.
  final bool shapeRulesAsNotes;

  /// Se vero, la sessione è considerata poco impegnativa (G5).
  final bool easySession;

  /// Elenco di avvisi generati dai gate.
  final List<RuleResponse> warnings;

  RuleGateResult({
    required this.rulesDisabled,
    required this.channelDisabled,
    required this.shapeRulesAsNotes,
    required this.easySession,
    required this.warnings,
  });
}

/// Implementazione dei Gate del Motore di Regole.
class RuleGates {
  /// Valuta lo stato dei gate in base all'input.
  static RuleGateResult evaluate(RuleInput input, AppConfig config) {
    final warnings = <RuleResponse>[];
    final channelDisabled = {
      TelemetryChannel.fork: false,
      TelemetryChannel.shock: false,
    };

    // --- GATE SHORT (R6) ---
    // Sessione troppo breve o troppo pochi cicli per il bilanciamento.
    bool rulesDisabled = false;
    final minCycles = config.minCyclesForBalance;
    final hasEnoughCycles = (input.fork.isAvailable && (input.fork.qualityValidCompCount ?? 0) >= minCycles) ||
                            (input.shock.isAvailable && (input.shock.qualityValidCompCount ?? 0) >= minCycles);

    if (input.quality.activeDurationSec < config.minActiveSeconds || !hasEnoughCycles) {
      rulesDisabled = true;
      warnings.add(RuleResponse(
        ruleId: 'SHORT',
        title: 'Session too short',
        message: 'The recorded session is too short or lacks enough suspension cycles for a reliable analysis.',
        severity: RuleSeverity.info,
        category: RuleCategory.general,
        priority: 0,
      ));
    }

    // --- GATE G2 (Qualità Segnale) ---
    // Campioni fuori scala > 1% su un canale disattiva quel canale.
    if (input.fork.isAvailable && (input.fork.qualityOutOfRangePct ?? 0) > 1.0) {
      channelDisabled[TelemetryChannel.fork] = true;
      warnings.add(RuleResponse(
        ruleId: 'G2_FORK',
        title: 'Fork Signal Issue',
        message: 'Fork data contains too many out-of-range samples, so analysis for this channel is disabled. Check, in this order:\n1. zero calibration\n2. battery charged\n3. two-point calibration',
        severity: RuleSeverity.critical,
        category: RuleCategory.general,
      ));
      // Rimuove l'avviso generico dell'analizzatore per evitare duplicati
      input.quality.analyzerWarnings.removeWhere((w) => w.contains("Check calibration (fork)"));
    }
    if (input.shock.isAvailable && (input.shock.qualityOutOfRangePct ?? 0) > 1.0) {
      channelDisabled[TelemetryChannel.shock] = true;
      warnings.add(RuleResponse(
        ruleId: 'G2_SHOCK',
        title: 'Shock Signal Issue',
        message: 'Shock data contains too many out-of-range samples, so analysis for this channel is disabled. Check, in this order:\n1. zero calibration\n2. battery charged\n3. two-point calibration',
        severity: RuleSeverity.critical,
        category: RuleCategory.general,
      ));
      // Rimuove l'avviso generico dell'analizzatore per evitare duplicati
      input.quality.analyzerWarnings.removeWhere((w) => w.contains("Check calibration (shock)"));
    }

    if (!input.fork.isAvailable) channelDisabled[TelemetryChannel.fork] = true;
    if (!input.shock.isAvailable) channelDisabled[TelemetryChannel.shock] = true;

    // --- GATE SETUP ---
    // Verifica se mancano dati di setup (PSI, ecc.) richiesti dalle regole.
    // Per ora non disattiva regole intere ma predisponiamo la logica.
    bool setupWarningAdded = false;
    if (!setupWarningAdded && (input.setup.forkPsi == null || input.setup.shockPsi == null)) {
      // Nota: Non aggiungiamo un avviso bloccante se non strettamente necessario.
      // Le singole regole gestiranno la mancanza di dati specifici.
    }

    // --- GATE G5 (Sessione poco impegnativa) ---
    // Sospende R1, R10, R13 se il terreno non ha stressato le sospensioni.
    bool easySession = false;
    if (input.fork.isAvailable && input.shock.isAvailable) {
      final avgP95Comp = ((input.fork.speed?.p95CompPctS ?? 0) + (input.shock.speed?.p95CompPctS ?? 0)) / 2.0;
      final noBottomOut = (input.fork.bottomOutCount ?? 0) == 0 && (input.shock.bottomOutCount ?? 0) == 0;
      final lowDeep = (input.fork.zoneDeepPct ?? 0) < 1.0 && (input.shock.zoneDeepPct ?? 0) < 1.0;
      final lowMaxTravel = (input.fork.maxTravelPct ?? 0) < AppConfig.maxTravelHighPct && 
                           (input.shock.maxTravelPct ?? 0) < AppConfig.maxTravelHighPct;

      if (avgP95Comp < AppConfig.terrainEasyP95CompPctPerS && noBottomOut && lowDeep && lowMaxTravel) {
        easySession = true;
        warnings.add(RuleResponse(
          ruleId: 'G5',
          title: 'Easy Terrain',
          message: 'The session seems low-intensity. Some tuning suggestions regarding bottom-out and high-speed damping are suspended.',
          severity: RuleSeverity.info,
          category: RuleCategory.general,
        ));
      }
    }

    // --- GATE G6 (Forma Distribuzione) ---
    // Se la sessione è troppo breve per la forma, declassa le regole a note.
    bool shapeRulesAsNotes = false;
    if (input.quality.activeDurationSec < AppConfig.shapeMinActiveSeconds) {
      shapeRulesAsNotes = true;
      warnings.add(RuleResponse(
        ruleId: 'G6',
        title: 'Limited Data for Shape',
        message: 'Active time is insufficient for a robust distribution shape analysis. Shape-related insights are shown as notes.',
        severity: RuleSeverity.info,
        category: RuleCategory.general,
      ));
    }

    // --- GATE PAUSE ---
    if (input.quality.pauseCount > 0) {
      final pausePct = (input.quality.totalPauseSec / input.quality.totalDurationSec) * 100.0;
      final longestPct = (input.quality.longestPauseSec / input.quality.totalDurationSec) * 100.0;
      
      final metricInclusion = config.excludePausesFromMetrics ? 'Metrics exclude these periods.' : 'Metrics include these periods.';
      String pauseMsg = 'Session included ${input.quality.pauseCount} pauses (${input.quality.totalPauseSec.toStringAsFixed(1)}s). $metricInclusion';
      
      bool lowAccuracy = false;
      if (pausePct > config.pauseTotalWarnPct || 
          longestPct > config.pauseLongestWarnPct || 
          input.quality.pauseCount > config.pauseCountWarn) {
        lowAccuracy = true;
        pauseMsg += ' High pause time might reduce overall analysis accuracy.';
      }

      warnings.add(RuleResponse(
        ruleId: 'PAUSE',
        title: lowAccuracy ? 'Low Accuracy (Pauses)' : 'Session Pauses',
        message: pauseMsg,
        severity: lowAccuracy ? RuleSeverity.warning : RuleSeverity.info,
        category: RuleCategory.general,
      ));
    }

    // TODO: Implementare filtro dropout se necessario in futuro.

    return RuleGateResult(
      rulesDisabled: rulesDisabled,
      channelDisabled: channelDisabled,
      shapeRulesAsNotes: shapeRulesAsNotes,
      easySession: easySession,
      warnings: warnings,
    );
  }

  /// Verifica se una regola è permessa dal setup corrente.
  static bool isRuleAllowedBySetup(String ruleId, RuleSetupInput setup) {
    // Al momento tutte le regole sono permesse.
    // SD3 cambierà il testo se mancano registri separati, ma non viene disattivata qui.
    return true;
  }
}
