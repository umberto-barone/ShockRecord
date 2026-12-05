/// SCOPO: Definire le regole diagnostiche per la compressione (LSC/HSC).
/// COSA FA: Analizza la velocità di affondamento, la ruvidità (harshness) e suggerisce variazioni ai click della compressione.
/// COLLEGATO A: RuleEngine, RuleInput.
import 'dart:math' as math;
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_engine.dart';
import 'rule_gates.dart';
import 'rule_input.dart';

/// Regole relative alla Compressione e al bilanciamento tra i canali.
class CompressionRules {
  static List<RuleResponse> evaluate(RuleInput input, RuleGateResult gates) {
    final responses = <RuleResponse>[];

    // Valutazione per Forcella
    if (!gates.channelDisabled[TelemetryChannel.fork]!) {
      responses.addAll(_evaluateChannel(input.fork, TelemetryChannel.fork, input.setup, gates));
    }

    // Valutazione per Ammortizzatore
    if (!gates.channelDisabled[TelemetryChannel.shock]!) {
      responses.addAll(_evaluateChannel(input.shock, TelemetryChannel.shock, input.setup, gates));
    }

    // Valutazione combinata (R12, F-FR)
    if (!gates.channelDisabled[TelemetryChannel.fork]! && !gates.channelDisabled[TelemetryChannel.shock]!) {
      responses.addAll(_evaluateCombined(input, gates));
    }

    return responses;
  }

  static List<RuleResponse> _evaluateChannel(
    RuleChannelInput ch,
    TelemetryChannel channel,
    RuleSetupInput setup,
    RuleGateResult gates,
  ) {
    final res = <RuleResponse>[];
    final isFork = channel == TelemetryChannel.fork;
    final label = isFork ? 'Fork' : 'Shock';
    final maxTravelLow = isFork ? AppConfig.maxTravelLowPctFork : AppConfig.maxTravelLowPctShock;

    // TODO(verifica futura): maxTravelPct dello shock in dominio ruota, vedi nota in rule_input.dart
    // --- R7: Compression too firm ---
    if ((ch.position?.skewS ?? 0) < -AppConfig.skewShallowPct &&
        (ch.maxTravelPct ?? 0) < maxTravelLow &&
        (ch.position?.widthW ?? 0) < AppConfig.widthLowPct) {
      res.add(RuleResponse(
        ruleId: isFork ? 'R7_FORK' : 'R7_SHOCK',
        title: '$label: Compression too firm',
        message: 'The $label feels harsh and is not using enough travel. Consider opening the compression damping.',
        severity: RuleSeverity.warning,
        category: RuleCategory.damping,
        action: RuleAction.compLess,
        level: RuleLevel.compression,
        metrics: {
          'Skewness': ch.position?.skewS.toStringAsFixed(1),
          'Max Travel': '${ch.maxTravelPct?.toStringAsFixed(1)}%',
          'Width': ch.position?.widthW.toStringAsFixed(1),
        },
      ));
    }

    // --- SD3: Separate LS/HS Damping ---
    final lsCr = ch.speed?.ls?.cr;
    final hsCr = ch.speed?.hs?.cr;
    final lsCount = ch.speed?.ls?.countComp ?? 0;
    final hsCount = ch.speed?.hs?.countComp ?? 0;

    if (lsCr != null && hsCr != null && lsCount >= AppConfig.minCyclesPerSpeedBand && hsCount >= AppConfig.minCyclesPerSpeedBand) {
      final logDiff = (math.log(lsCr) - math.log(hsCr)).abs();
      if (logDiff > AppConfig.crLsHsDiffWarn) {
        final hasSeparate = isFork ? (setup.hasForkLsc && setup.hasForkHsc) : (setup.hasShockLsc && setup.hasShockHsc);
        res.add(RuleResponse(
          ruleId: isFork ? 'SD3_FORK' : 'SD3_SHOCK',
          title: '$label: LS/HS Damping Mismatch',
          message: hasSeparate
              ? 'There is a significant difference between low-speed and high-speed damping ratios. Adjust LSC and HSC independently to balance the feel.'
              : 'The compression behavior differs between speeds. Since your $label lacks separate external adjusters, this might be due to the internal shim stack or oil flow.',
          severity: RuleSeverity.info,
          category: RuleCategory.damping,
          action: hasSeparate ? RuleAction.none : RuleAction.none,
          metrics: {'LS C/R': lsCr.toStringAsFixed(2), 'HS C/R': hsCr.toStringAsFixed(2)},
        ));
      }
    }

    return res;
  }

  static List<RuleResponse> _evaluateCombined(RuleInput input, RuleGateResult gates) {
    final res = <RuleResponse>[];

    // --- R12: Balance Score ---
    final cScore = input.combined.compressionScore ?? 100.0;
    final minR2 = input.combined.compMinR2 ?? 0.0;

    if (input.combined.isCompressionAvailable && cScore < AppConfig.balanceScoreWarn) {
      if (minR2 < AppConfig.balanceWeakR2Ratio) {
        res.add(RuleResponse(
          ruleId: 'R12_WEAK',
          title: 'Balance accuracy low',
          message: 'The data suggests a possible imbalance, but the measurement confidence is low due to inconsistent signal.',
          severity: RuleSeverity.info,
          category: RuleCategory.balance,
        ));
      } else {
        // R12: Compression Balance
        final csr = input.combined.compressionRatio ?? 1.0;
        
        // Utilizziamo le soglie centralizzate da AppConfig
        if (csr > AppConfig.balanceCsrHigh) {
          // Front (Forcella) più veloce dell'Ammortizzatore
          res.add(RuleResponse(
            ruleId: 'R12_FRONT_FAST',
            title: 'Compression Imbalance: Front Fast',
            message: 'The fork compresses significantly faster than the shock. This can cause excessive diving and a nervous front end. Consider closing Fork compression or opening Shock compression.',
            severity: RuleSeverity.warning,
            category: RuleCategory.balance,
            action: RuleAction.rebalance,
            level: RuleLevel.compression,
            metrics: {'CSR': csr.toStringAsFixed(2), 'Score': cScore.toInt()},
          ));
        } else if (csr < AppConfig.balanceCsrLow) {
          // Rear (Ammortizzatore) più veloce della Forcella
          res.add(RuleResponse(
            ruleId: 'R12_REAR_FAST',
            title: 'Compression Imbalance: Rear Fast',
            message: 'The shock compresses significantly faster than the fork. This can make the bike feel unstable and "low" in the rear during impacts. Consider closing Shock compression or opening Fork compression.',
            severity: RuleSeverity.warning,
            category: RuleCategory.balance,
            action: RuleAction.rebalance,
            level: RuleLevel.compression,
            metrics: {'CSR': csr.toStringAsFixed(2), 'Score': cScore.toInt()},
          ));
        }
else {
          // Imbalance ma score basso (forse per RSR o altro) o CSR vicino a 1.0
          res.add(RuleResponse(
            ruleId: 'R12',
            title: 'Compression Balance',
            message: 'The fork and shock compression speeds are slightly mismatched. Aim for a balanced feel by bringing CSR closer to 1.0.',
            severity: RuleSeverity.info,
            category: RuleCategory.balance,
            action: RuleAction.rebalance,
            level: RuleLevel.compression,
            metrics: {'CSR': csr.toStringAsFixed(2), 'Score': cScore.toInt()},
          ));
        }
      }
    }

    // --- F-FR: Front-to-Rear Activity Balance ---
    final fP95 = input.fork.position?.p95Pct ?? 0;
    final sP95 = input.shock.position?.p95Pct ?? 0;
    final fActive = input.fork.zoneActivePct ?? 0;
    final sActive = input.shock.zoneActivePct ?? 0;

    final p95Diff = (fP95 - sP95).abs();
    final activeDiff = (fActive - sActive).abs();

    if (p95Diff > AppConfig.travelDeltaP95Pct) {
      final forkIsLessActive = fP95 < sP95;
      final sameDirection = (forkIsLessActive && fActive < sActive) || (!forkIsLessActive && sActive < fActive);

      if (sameDirection && activeDiff > AppConfig.travelDeltaActivePct) {
        final lessActiveLabel = forkIsLessActive ? 'Fork' : 'Shock';
        final combined = input.combined;
        
        bool ruleFound = false;

        // 1. Ramo Compressione
        if (combined.isCompressionAvailable &&
            (combined.compMinR2 ?? 0) >= AppConfig.balanceWeakR2Ratio &&
            (combined.compressionScore ?? 100) < AppConfig.balanceScoreWarn) {
          final csr = combined.compressionRatio ?? 1.0;
          final isForkSlow = forkIsLessActive && csr < 1.0;
          final isShockSlow = !forkIsLessActive && csr > 1.0;

          if (isForkSlow || isShockSlow) {
            res.add(RuleResponse(
              ruleId: 'F-FR_COMP',
              title: 'Unbalanced Activity',
              message: gates.shapeRulesAsNotes
                  ? 'The $lessActiveLabel shows significantly less activity. Check if this matches your riding style.'
                  : 'The $lessActiveLabel is significantly less active than the other end and its compression is slower. Open the compression of the $lessActiveLabel to balance the bike.',
              severity: gates.shapeRulesAsNotes ? RuleSeverity.info : RuleSeverity.warning,
              category: RuleCategory.balance,
              action: gates.shapeRulesAsNotes ? RuleAction.none : RuleAction.compLess,
              level: gates.shapeRulesAsNotes ? RuleLevel.none : RuleLevel.compression,
              isNote: gates.shapeRulesAsNotes,
              smallSample: gates.shapeRulesAsNotes,
              metrics: {
                'P95 Diff': '${p95Diff.toStringAsFixed(1)}%',
                'Active Diff': '${activeDiff.toStringAsFixed(1)}%',
                'CSR': csr.toStringAsFixed(2),
                'Score': combined.compressionScore?.toInt() ?? 0,
              },
            ));
            ruleFound = true;
          }
        }

        // 2. Ramo Rebound (solo se compressione non scattata)
        if (!ruleFound && combined.isReboundAvailable &&
            (combined.rebMinR2 ?? 0) >= AppConfig.balanceWeakR2Ratio &&
            (combined.reboundScore ?? 100) < AppConfig.balanceScoreWarn) {
          final rsr = combined.reboundRatio ?? 1.0;
          final isForkFast = forkIsLessActive && rsr > 1.0;
          final isShockFast = !forkIsLessActive && rsr < 1.0;

          if (isForkFast || isShockFast) {
            res.add(RuleResponse(
              ruleId: 'F-FR_REB',
              title: 'Unbalanced Activity',
              message: gates.shapeRulesAsNotes
                  ? 'The $lessActiveLabel shows significantly less activity. Check if this matches your riding style.'
                  : 'The $lessActiveLabel is significantly less active than the other end and its rebound is faster. A faster rebound keeps the suspension higher: consider closing the rebound of the $lessActiveLabel.',
              severity: gates.shapeRulesAsNotes ? RuleSeverity.info : RuleSeverity.warning,
              category: RuleCategory.balance,
              action: gates.shapeRulesAsNotes ? RuleAction.none : RuleAction.reboundSlower,
              level: gates.shapeRulesAsNotes ? RuleLevel.none : RuleLevel.rebound,
              isNote: gates.shapeRulesAsNotes,
              smallSample: gates.shapeRulesAsNotes,
              metrics: {
                'P95 Diff': '${p95Diff.toStringAsFixed(1)}%',
                'Active Diff': '${activeDiff.toStringAsFixed(1)}%',
                'RSR': rsr.toStringAsFixed(2),
                'Score': combined.reboundScore?.toInt() ?? 0,
              },
            ));
            ruleFound = true;
          }
        }

        // 3. Nota di default
        if (!ruleFound) {
          res.add(RuleResponse(
            ruleId: 'F-FR_NOTE',
            title: 'Check System Settings',
            message: 'Both ends show activity differences. Check shock stroke, leverage settings and how the bike feels.',
            severity: RuleSeverity.info,
            category: RuleCategory.balance,
            isNote: true,
          ));
        }
      }
    }

    return res;
  }
}
