/**
 * SCOPO: Motore di inferenza per l'analisi dei dati telemetrici.
 * COSA FA: Coordina i vari moduli di regole (Spring, Rebound, Compression, Balance) per generare 
 *          suggerimenti tecnici e note informative basati sui dati processati.
 * COLLEGATO A: AnalysisScreen per mostrare i risultati, RuleInput per i dati di input, e i vari moduli .dart in lib/rules/.
 */
import 'package:flutter/foundation.dart';
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_gates.dart';
import 'rule_input.dart';
import 'spring_rules.dart';
import 'rebound_rules.dart';
import 'compression_rules.dart';
import 'balance_rules.dart';
import 'info_notes.dart';

enum RuleCategory {
  travel,
  balance,
  damping,
  general,
}

enum RuleSeverity {
  info,
  warning,
  critical,
}

enum RuleAction {
  springUp,
  springDown,
  spacerMore,
  spacerLess,
  reboundFaster,
  reboundSlower,
  compMore,
  compLess,
  rebalance,
  none,
}

/// Rappresenta il livello fisico di intervento per la priorità.
/// 1: Spring, 2: Spacer, 3: Rebound, 4: Compression.
enum RuleLevel {
  spring(1),      // Priorità 1
  spacer(2),      // Priorità 2
  rebound(3),     // Priorità 3
  compression(4), // Priorità 4
  none(100);

  final int priority;
  const RuleLevel(this.priority);
}

class RuleResponse {
  final String ruleId;
  final String title;
  final String message;
  final RuleSeverity severity;
  final RuleCategory category;
  final RuleAction action;
  final RuleLevel level;
  final Map<String, dynamic> metrics;
  final bool isNote;
  final bool smallSample;
  final bool experimental; // AGGIUNTO
  final String? feelKey;   // AGGIUNTO
  final int priority;

  RuleResponse({
    required this.ruleId,
    required this.title,
    required this.message,
    required this.severity,
    required this.category,
    this.action = RuleAction.none,
    this.level = RuleLevel.none,
    this.metrics = const {},
    this.isNote = false,
    this.smallSample = false,
    this.experimental = false, // AGGIUNTO
    this.feelKey,              // AGGIUNTO
    this.priority = 100,
  });

  RuleResponse copyWith({
    String? title, 
    String? message, 
    Map<String, dynamic>? metrics, 
    bool? isNote,
    bool? experimental,
    String? feelKey,
  }) {
    return RuleResponse(
      ruleId: ruleId,
      title: title ?? this.title,
      message: message ?? this.message,
      severity: severity,
      category: category,
      action: action,
      level: level,
      metrics: metrics ?? this.metrics,
      isNote: isNote ?? this.isNote,
      smallSample: smallSample,
      experimental: experimental ?? this.experimental,
      feelKey: feelKey ?? this.feelKey,
      priority: priority,
    );
  }
}

class RuleEngineResult {
  final List<RuleResponse> warnings;
  final List<RuleResponse> actions;
  final List<RuleResponse> notes;

  RuleEngineResult({
    required this.warnings,
    required this.actions,
    required this.notes,
  });
}

class RuleEngine {
  static const String adviceFooter = "Change one thing at a time. Re-test after each adjustment.";
  static const String prudenceWarning = "Suspension tuning affects bike handling. Proceed with caution.";

  static RuleEngineResult run(RuleInput input) {
    final config = AppConfig.instance;
    
    // 1. Valutazione Gate
    final gateResult = RuleGates.evaluate(input, config);
    if (gateResult.rulesDisabled) {
      return RuleEngineResult(
        warnings: gateResult.warnings,
        actions: [],
        notes: [],
      );
    }

    // 2. Raccolta risposte da tutti i moduli
    final allResponses = <RuleResponse>[];
    allResponses.addAll(SpringRules.evaluate(input, gateResult));
    allResponses.addAll(ReboundRules.evaluate(input, gateResult));
    allResponses.addAll(CompressionRules.evaluate(input, gateResult));
    allResponses.addAll(BalanceRules.evaluate(input, gateResult));
    allResponses.addAll(InfoNotes.evaluate(input, gateResult));

    // 3. Filtraggio e Merge
    var processed = filterSuppressed(allResponses);
    processed = resolveConflicts(processed);
    processed = mergeSameDirection(processed);

    // 4. Separazione e Priorità
    final warnings = gateResult.warnings;
    final actions = processed.where((r) => !r.isNote && r.action != RuleAction.none).toList();
    final notes = processed.where((r) => r.isNote || r.action == RuleAction.none).toList();

    // Ordina le azioni in modo STABILE (per level.priority e poi per posizione originale)
    final indexedIndices = List.generate(actions.length, (i) => i);
    indexedIndices.sort((i, j) {
      final cmp = actions[i].level.priority.compareTo(actions[j].level.priority);
      if (cmp != 0) return cmp;
      return i.compareTo(j);
    });
    final sortedActions = indexedIndices.map((i) => actions[i]).toList();

    // 5. Limite azioni e formattazione
    final List<RuleResponse> prioritizedActions = [];
    final List<RuleResponse> convertedNotes = [];

    for (int i = 0; i < sortedActions.length; i++) {
      final action = sortedActions[i];

      if (AppConfig.ruleLimitActions && i >= AppConfig.ruleMaxActions) {
        convertedNotes.add(action.copyWith(
          title: "Other finding: ${action.title}",
          isNote: true,
        ));
      } else {
        prioritizedActions.add(action);
      }
    }

    // 6. Ordinamento finale output
    return RuleEngineResult(
      warnings: warnings,
      actions: prioritizedActions,
      notes: [...notes, ...convertedNotes],
    );
  }

  /// Gestisce soppressioni specifiche (es. R14 soppressa da R2).
  @visibleForTesting
  static List<RuleResponse> filterSuppressed(List<RuleResponse> list) {
    final ids = list.map((r) => r.ruleId).toSet();
    return list.where((r) {
      if (r.ruleId == 'R14_FORK' && ids.contains('R2_FORK')) return false;
      if (r.ruleId == 'R14_SHOCK' && ids.contains('R2_SHOCK')) return false;
      return true;
    }).toList();
  }

  /// Gestisce conflitti di direzione (es. springUp vs springDown sullo stesso canale).
  @visibleForTesting
  static List<RuleResponse> resolveConflicts(List<RuleResponse> list) {
    final toRemove = <RuleResponse>{};
    final toAdd = <RuleResponse>[];
    final channels = [TelemetryChannel.fork, TelemetryChannel.shock];

    for (final ch in channels) {
      final chLabel = ch == TelemetryChannel.fork ? "FORK" : "SHOCK";
      final springRules = list.where((r) => r.ruleId.contains(chLabel) && r.level == RuleLevel.spring).toList();
      
      bool hasUp = springRules.any((r) => r.action == RuleAction.springUp);
      bool hasDown = springRules.any((r) => r.action == RuleAction.springDown);

      if (hasUp && hasDown) {
        toRemove.addAll(springRules);
        toAdd.add(RuleResponse(
          ruleId: "IND_$chLabel",
          title: "$chLabel: Inconsistent spring data",
          message: "Conflicting indicators for spring rate. Check sag and travel usage manually.",
          severity: RuleSeverity.warning,
          category: RuleCategory.travel,
          level: RuleLevel.spring,
        ));
      }
    }

    final filtered = list.where((r) => !toRemove.contains(r)).toList();
    return [...filtered, ...toAdd];
  }

  /// Fonde regole della stessa direzione sullo stesso livello, tranne R3 e TP2.
  @visibleForTesting
  static List<RuleResponse> mergeSameDirection(List<RuleResponse> list) {
    final result = <RuleResponse>[];
    final processedIds = <String>{};

    for (int i = 0; i < list.length; i++) {
      final r1 = list[i];
      if (processedIds.contains(r1.ruleId)) continue;
      
      if (r1.isNote || r1.action == RuleAction.none) {
        result.add(r1);
        processedIds.add(r1.ruleId);
        continue;
      }

      // Eccezioni: R3 e TP2 non si fondono mai
      if (r1.ruleId.startsWith('R3') || r1.ruleId.startsWith('TP2')) {
        result.add(r1);
        processedIds.add(r1.ruleId);
        continue;
      }

      final chLabel = r1.ruleId.contains("FORK") ? "FORK" : (r1.ruleId.contains("SHOCK") ? "SHOCK" : "COMBINED");
      final sameDir = list.skip(i + 1).where((r2) =>
          !processedIds.contains(r2.ruleId) &&
          r2.action == r1.action &&
          r2.level == r1.level &&
          r2.ruleId.contains(chLabel) &&
          !r2.ruleId.startsWith('R3') &&
          !r2.ruleId.startsWith('TP2')).toList();

      if (sameDir.isEmpty) {
        result.add(r1);
      } else {
        // Merge
        final mergedMetrics = Map<String, dynamic>.from(r1.metrics);
        String mergedMsg = r1.message;
        for (final r2 in sameDir) {
          mergedMetrics.addAll(r2.metrics);
          mergedMsg += " Also: ${r2.message}";
          processedIds.add(r2.ruleId);
        }
        result.add(r1.copyWith(message: mergedMsg, metrics: mergedMetrics));
      }
      processedIds.add(r1.ruleId);
    }

    return result;
  }
}
