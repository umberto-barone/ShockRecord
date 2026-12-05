/// SCOPO: Definire le regole diagnostiche per il ritorno (rebound).
/// COSA FA: Valuta se il ritorno è troppo veloce o lento, analizza il pack-down e suggerisce variazioni ai click del rebound.
/// COLLEGATO A: RuleEngine, RuleInput.
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_engine.dart';
import 'rule_gates.dart';
import 'rule_input.dart';

/// Regole relative al Ritorno (Rebound) e al bilanciamento dinamico della velocità.
class ReboundRules {
  static List<RuleResponse> evaluate(RuleInput input, RuleGateResult gates) {
    final responses = <RuleResponse>[];

    // Valutazione per Forcella
    if (!gates.channelDisabled[TelemetryChannel.fork]!) {
      responses.addAll(_evaluateChannel(input.fork, TelemetryChannel.fork, input, gates));
    }

    // Valutazione per Ammortizzatore
    if (!gates.channelDisabled[TelemetryChannel.shock]!) {
      responses.addAll(_evaluateChannel(input.shock, TelemetryChannel.shock, input, gates));
    }

    // Valutazione combinata (Balance RSR)
    if (!gates.channelDisabled[TelemetryChannel.fork]! && !gates.channelDisabled[TelemetryChannel.shock]!) {
      responses.addAll(_evaluateCombined(input));
    }

    return responses;
  }

  static List<RuleResponse> _evaluateCombined(RuleInput input) {
    final combined = input.combined;
    if (!combined.isReboundAvailable || (combined.reboundScore ?? 100.0) >= AppConfig.balanceScoreWarn) {
      return [];
    }

    final rsr = combined.reboundRatio ?? 1.0;
    
    if (rsr > AppConfig.balanceRsrHigh) {
      // Front (Forcella) torna più velocemente dell'Ammortizzatore
      return [
        RuleResponse(
          ruleId: 'R12_REB_FRONT_FAST',
          title: 'Rebound Imbalance: Front Fast',
          message:
              'The fork rebounds faster than the shock. This can lead to a nervous front end and loss of traction. Consider closing Fork rebound or opening Shock rebound.',
          severity: RuleSeverity.warning,
          category: RuleCategory.balance,
          action: RuleAction.rebalance,
          level: RuleLevel.rebound,
          metrics: {'RSR': rsr.toStringAsFixed(2)},
        )
      ];
    } else if (rsr < AppConfig.balanceRsrLow) {
      // Rear (Ammortizzatore) torna più velocemente della Forcella
      return [
        RuleResponse(
          ruleId: 'R12_REB_REAR_FAST',
          title: 'Rebound Imbalance: Rear Fast',
          message:
              'The shock rebounds faster than the fork. This can make the rear feel "bucking" or unsettled after hits. Consider closing Shock rebound or opening Fork rebound.',
          severity: RuleSeverity.warning,
          category: RuleCategory.balance,
          action: RuleAction.rebalance,
          level: RuleLevel.rebound,
          metrics: {'RSR': rsr.toStringAsFixed(2)},
        )
      ];
    }

    return [];
  }

  static List<RuleResponse> _evaluateChannel(
    RuleChannelInput ch,
    TelemetryChannel channel,
    RuleInput input,
    RuleGateResult gates,
  ) {
    final res = <RuleResponse>[];
    final isFork = channel == TelemetryChannel.fork;
    final label = isFork ? 'Fork' : 'Shock';
    final target = AppConfig.instance.speedBalanceTargetRatio;
    final tol = AppConfig.slopeTolPct;

    // --- R6: Rebound too slow (Skewness/Width/Pack-down) ---
    if ((ch.position?.skewS ?? 0) > AppConfig.skewDeepPct &&
        (ch.position?.widthW ?? 0) > AppConfig.widthHighPct &&
        (ch.packDownPct ?? 0) > AppConfig.packDownWarnPct) {
      res.add(RuleResponse(
        ruleId: isFork ? 'R6_FORK' : 'R6_SHOCK',
        title: '$label: Slow recovery',
        message: 'The $label stays deep in the travel and recovers slowly. Consider opening the rebound.',
        severity: RuleSeverity.warning,
        category: RuleCategory.damping,
        action: RuleAction.reboundFaster,
        level: RuleLevel.rebound,
        metrics: {
          'Skewness': ch.position?.skewS.toStringAsFixed(1),
          'Width': ch.position?.widthW.toStringAsFixed(1),
          'Pack-down': '${ch.packDownPct?.toStringAsFixed(1)}%',
        },
      ));
    }

    // --- Regole che confluiscono in una sola card (R8, R9, L2, RB) ---
    final List<String> triggeredIds = [];
    final Map<String, dynamic> combinedMetrics = {};
    RuleAction action = RuleAction.none;
    RuleSeverity severity = RuleSeverity.info;
    String? register;
    String? feelKey;

    // L2: Simmetria lunghezze (Helper per R8/R11)
    bool l2Triggered = false;
    if ((ch.lengths?.symmetry ?? 1.0) < AppConfig.lengthSymmetryLow &&
        (ch.lengths?.overlap ?? 1.0) < AppConfig.lengthOverlapMin) {
      l2Triggered = true;
    }

    // R8: Rebound too slow (Slope m < target)
    if (ch.speedBalanceRatio != null && ch.speedBalanceRatio! < target * (1 - tol)) {
      final crRatio = ch.speed?.globalCr ?? 0;
      final expectedCr = 1.0 / target;

      if (crRatio > expectedCr) {
        triggeredIds.add('R8');
        action = RuleAction.reboundFaster;
        severity = RuleSeverity.warning;
        feelKey = 'The suspension feels dead, packs down, or sits lower than expected.';
        register = _getRegisterChoice(ch, target);
        if (l2Triggered) triggeredIds.add('L2');
      } else {
        // Avviso WEAK/IND: Pendenza e rapporto C/R discordano
        res.add(RuleResponse(
          ruleId: isFork ? 'R8_WEAK_FORK' : 'R8_WEAK_SHOCK',
          title: '$label: Inconsistent Rebound Speed',
          message: 'The balance slope suggests a slow rebound, but the C/R ratio is within range. Re-check the setup.',
          severity: RuleSeverity.info,
          category: RuleCategory.damping,
        ));
      }
    }

    // R9: Rebound too fast (Slope m > target)
    if (ch.speedBalanceRatio != null && ch.speedBalanceRatio! > target * (1 + tol)) {
      final crRatio = ch.speed?.globalCr ?? 0;
      final expectedCr = 1.0 / target;

      if (crRatio < expectedCr) {
        triggeredIds.add('R9');
        action = RuleAction.reboundSlower;
        severity = RuleSeverity.warning;
        feelKey = 'The suspension feels harsh, bounces back too quickly, or loses traction.';
        register = _getRegisterChoice(ch, target);
      }
    }

    // RB (Solo Shock): Rear Rebound Balance
    if (!isFork && (input.combined.rebMedianRatioShockOverFork ?? 1.0) < AppConfig.crossRebMedianRatioMin) {
      if ((input.combined.reboundScore ?? 100) < AppConfig.balanceScoreWarn && 
          (ch.packDownPct ?? 0) > AppConfig.packDownWarnPct) {
        triggeredIds.add('RB');
        if (action == RuleAction.none) {
          action = RuleAction.reboundFaster;
          severity = RuleSeverity.warning;
        }
      }
    }

    // Unione dei risultati per la card principale Rebound
    if (triggeredIds.isNotEmpty) {
      String title = '$label: Rebound adjustment';
      String message = '';

      if (action == RuleAction.reboundFaster) {
        title = '$label: Rebound too slow';
        message = 'The rebound on the $label seems too slow. ';
        if (register != null) {
          message += 'Adjust the $register (open/faster). ';
        } else if (triggeredIds.contains('R8') || triggeredIds.contains('R9')) {
          message = 'The $label shows inconsistent rebound behavior between high and low speeds. Manual check recommended.';
          action = RuleAction.none;
          severity = RuleSeverity.info;
        } else if (triggeredIds.contains('RB')) {
          message += 'It is slower than the fork. Consider opening the rebound to match the front.';
        }
      } else if (action == RuleAction.reboundSlower) {
        title = '$label: Rebound too fast';
        message = 'The rebound on the $label seems too fast. ';
        if (register != null) {
          message += 'Adjust the $register (close/slower). ';
        } else if (triggeredIds.contains('R8') || triggeredIds.contains('R9')) {
          message = 'The $label shows inconsistent rebound behavior between high and low speeds. Manual check recommended.';
          action = RuleAction.none;
          severity = RuleSeverity.info;
        }
      }

      if (feelKey != null && action != RuleAction.none) {
        message += feelKey;
      }

      // Metriche combinate
      if (ch.speedBalanceRatio != null) combinedMetrics['Slope m'] = ch.speedBalanceRatio!.toStringAsFixed(2);
      if (ch.packDownPct != null) combinedMetrics['Pack-down'] = '${ch.packDownPct!.toStringAsFixed(1)}%';
      if (ch.lengths?.symmetry != null) combinedMetrics['Symmetry'] = ch.lengths!.symmetry!.toStringAsFixed(2);

      res.add(RuleResponse(
        ruleId: triggeredIds.map((id) => isFork ? '${id}_FORK' : '${id}_SHOCK').join('+'),
        title: title,
        message: message,
        severity: severity,
        category: RuleCategory.damping,
        action: action,
        level: action == RuleAction.none ? RuleLevel.none : RuleLevel.rebound,
        metrics: combinedMetrics,
      ));
    }

    return res;
  }

  /// Determina quale registro regolare (LSR vs HSR).
  static String? _getRegisterChoice(RuleChannelInput ch, double target) {
    final ext = ch.speedBalanceExtras;
    if (ext == null) return 'LSR';
    
    final hsShare = ext.redOffDiagSharePct ?? 0;
    final mLS = ext.mLS ?? target;
    final mHS = ext.mHS ?? target;
    const offDiagTol = AppConfig.speedOffDiagTol;

    final bool lsOut = (mLS < target * (1 - offDiagTol)) || (mLS > target * (1 + offDiagTol));
    final bool hsOut = (mHS < target * (1 - offDiagTol)) || (mHS > target * (1 + offDiagTol));

    // Se mHS e mLS sono fuori in direzioni opposte, nessun consiglio univoco
    if (lsOut && hsOut) {
      final bool lsSlow = mLS < target;
      final bool hsSlow = mHS < target;
      if (lsSlow != hsSlow) return null;
    }

    // Regola R8/R9 aggiornata: se almeno il 75% dei punti HS è fuori diagonale
    // e mHS è fuori mentre mLS è dentro -> HSR
    if (hsShare >= AppConfig.speedHsShareWarnPct && hsOut && !lsOut) {
      return 'HSR';
    }
    
    return 'LSR';
  }
}
