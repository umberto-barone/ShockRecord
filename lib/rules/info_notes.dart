/// SCOPO: Definire note informative e avvisi secondari per l'utente.
/// COSA FA: Genera messaggi relativi a potenziali errori di calibrazione, rumore nei dati o suggerimenti generali non legati a modifiche fisiche del setup.
/// COLLEGATO A: RuleEngine, RuleInput.
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_engine.dart';
import 'rule_gates.dart';
import 'rule_input.dart';

/// Regole per note e avvisi informativi (senza azioni correttive).
class InfoNotes {
  static List<RuleResponse> evaluate(RuleInput input, RuleGateResult gates) {
    final responses = <RuleResponse>[];

    // Valutazione per Forcella
    if (!gates.channelDisabled[TelemetryChannel.fork]!) {
      responses.addAll(_evaluateChannel(input.fork, TelemetryChannel.fork, gates));
    }

    // Valutazione per Ammortizzatore
    if (!gates.channelDisabled[TelemetryChannel.shock]!) {
      responses.addAll(_evaluateChannel(input.shock, TelemetryChannel.shock, gates));
    }

    // Nota combinata CO1
    if (!gates.channelDisabled[TelemetryChannel.fork]! && !gates.channelDisabled[TelemetryChannel.shock]!) {
      final co1 = _evaluateCO1(input);
      if (co1 != null) responses.add(co1);
    }

    return responses;
  }

  static List<RuleResponse> _evaluateChannel(
    RuleChannelInput ch,
    TelemetryChannel channel,
    RuleGateResult gates,
  ) {
    final res = <RuleResponse>[];
    final isFork = channel == TelemetryChannel.fork;
    final label = isFork ? 'Fork' : 'Shock';
    final sagLow = isFork ? AppConfig.sagLowPctFork : AppConfig.sagLowPctShock;
    final sagHigh = isFork ? AppConfig.sagHighPctFork : AppConfig.sagHighPctShock;
    final maxTravelLow = isFork ? AppConfig.maxTravelLowPctFork : AppConfig.maxTravelLowPctShock;

    // --- F1: Sag + Active < f1SagActiveMinPct ---
    final sagPct = ch.zoneSagPct ?? 0;
    final activePct = ch.zoneActivePct ?? 0;
    if (ch.zoneSagPct != null && ch.zoneActivePct != null && sagPct + activePct < AppConfig.f1SagActiveMinPct) {
      String dominance = sagPct > activePct ? 'Sag zone' : 'Active zone';
      String detail = (ch.zoneExtPct ?? 0) > (ch.zoneDeepPct ?? 0)
          ? 'This often indicates many pauses or a very firm initial trim.'
          : 'Check if this correlates with high travel usage (see Soft Setup warnings).';
      
      res.add(RuleResponse(
        ruleId: isFork ? 'F1_FORK' : 'F1_SHOCK',
        title: '$label: Narrow working range',
        message: 'The $label spends most of its time in a limited portion of travel. Dominant: $dominance. $detail',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
      ));
    }

    // --- TA: Travel Exploitation ---
    if (ch.zoneSagPct != null && ch.zoneActivePct != null && activePct <= sagPct) {
      final maxT = ch.maxTravelPct ?? 0;
      String? taMsg;
      final prefix = 'The suspension makes little use of the active zone.';
      if (maxT < maxTravelLow) {
        taMsg = '$prefix Travel is under-exploited. See Stiff Setup for suggestions.';
      } else if (maxT <= AppConfig.maxTravelHighPct) {
        taMsg = '$prefix Travel is used correctly but only on major impacts. The $label feels "dead" in smaller bumps.';
      } else if (maxT > AppConfig.maxTravelHighPct && (ch.zoneDeepPct ?? 0) > 5.0) {
        taMsg = '$prefix The suspension uses all travel but lacks a stable platform. See Soft Setup.';
      }

      if (taMsg != null) {
        res.add(RuleResponse(
          ruleId: isFork ? 'TA_FORK' : 'TA_SHOCK',
          title: '$label: Travel exploitation',
          message: taMsg,
          severity: RuleSeverity.info,
          category: RuleCategory.travel,
          isNote: true,
        ));
      }
    }

    // --- PK: Peak outside Sag window ---
    final peak = ch.position?.peakPct ?? 0;
    if (peak > 0 && (peak < sagLow || peak > sagHigh)) {
      res.add(RuleResponse(
        ruleId: isFork ? 'PK_FORK' : 'PK_SHOCK',
        title: '$label: Offset distribution peak',
        message: 'The main travel peak is outside the recommended sag range ($sagLow-$sagHigh%). Check your spring pressure or riding position.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
        smallSample: gates.shapeRulesAsNotes,
        metrics: {'Peak': '${peak.toStringAsFixed(1)}%'},
      ));
    }

    // --- F2: Shape Shoulder/Peak ---
    final sRatio = ch.position?.shoulderRatio ?? 0.5;
    if (sRatio < AppConfig.activeShapeGradualRatio) {
      String trend;
      if (sRatio < AppConfig.activeShapeSharpRatio) {
        trend = 'drops sharply';
      } else {
        trend = 'shape: please check';
        trend += sRatio < (AppConfig.activeShapeSharpRatio + AppConfig.activeShapeGradualRatio) / 2 ? ' (tends to sharp)' : ' (tends to gradual)';
      }
      res.add(RuleResponse(
        ruleId: isFork ? 'F2_FORK' : 'F2_SHOCK',
        title: '$label: Distribution shape',
        message: 'The $label activity $trend. This can indicate a very progressive setup or high friction.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
        smallSample: gates.shapeRulesAsNotes,
        metrics: {'Shoulder Ratio': sRatio.toStringAsFixed(2)},
      ));
    }

    // --- TL: Tail Length ---
    if ((ch.position?.tailLenPct ?? 100) < AppConfig.tailMinLenPct && sRatio < AppConfig.activeShapeGradualRatio) {
      res.add(RuleResponse(
        ruleId: isFork ? 'TL_FORK' : 'TL_SHOCK',
        title: '$label: Short distribution tail',
        message: 'The suspension rarely enters the deepest travel zone. This might be due to excessive high-speed compression or too many spacers.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
        smallSample: gates.shapeRulesAsNotes,
      ));
    }

    // --- TP5: Second Peak ---
    if (ch.position?.hasSecondPeak ?? false) {
      res.add(RuleResponse(
        ruleId: isFork ? 'TP5_FORK' : 'TP5_SHOCK',
        title: '$label: Dual peak detected',
        message: 'The distribution shows two distinct working zones. This often happens on trails with mixed terrain (e.g., jumps vs roots) or inconsistent riding position. Analyze only the descent.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
        smallSample: gates.shapeRulesAsNotes,
        metrics: {
          'Main peak': '${ch.position?.peakPct.toStringAsFixed(1)}%',
          'Second peak': '${ch.position?.secondPeakPct?.toStringAsFixed(1)}%',
        },
      ));
    }

    // --- L1: Deep Strokes ---
    if ((ch.lengths?.deepSharePct ?? 0) > AppConfig.lengthDeepWarnPct) {
      res.add(RuleResponse(
        ruleId: isFork ? 'L1_FORK' : 'L1_SHOCK',
        title: '$label: Frequent deep strokes',
        message: 'A significant portion of hits uses the end of travel. This is normal if the trail has jumps, otherwise consider a firmer setup.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
      ));
    }

    // --- L3: Dominant Small Strokes ---
    if ((ch.lengths?.smallSharePct ?? 0) > AppConfig.lengthSmallShareWarnPct &&
        (ch.lengths?.smallShoulderRatio ?? 1.0) < AppConfig.lengthSmallShoulderRatioMax &&
        sRatio < AppConfig.activeShapeSharpRatio) {
      res.add(RuleResponse(
        ruleId: isFork ? 'L3_FORK' : 'L3_SHOCK',
        title: '$label: Dominant small hits',
        message: 'Small displacements dominate the session with a sharp drop thereafter. The suspension might feel harsh on medium hits.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        isNote: true,
        smallSample: gates.shapeRulesAsNotes,
      ));
    }

    // --- R10/R13: Speed P95 ---
    if (!gates.easySession) {
      if ((ch.speed?.p95ExtMmS ?? 9999) < AppConfig.rebP95RefMmS) {
        res.add(RuleResponse(
          ruleId: isFork ? 'R10_FORK' : 'R10_SHOCK',
          title: '$label: Slow absolute rebound',
          message: 'The maximum rebound speed is low. Check if the rebound feels sluggish.',
          severity: RuleSeverity.info,
          category: RuleCategory.damping,
          isNote: true,
          metrics: {'P95 Ext': '${ch.speed?.p95ExtMmS.toInt()} mm/s'},
        ));
      }
      if ((ch.speed?.p95CompMmS ?? 9999) < AppConfig.compP95RefMmS) {
        res.add(RuleResponse(
          ruleId: isFork ? 'R13_FORK' : 'R13_SHOCK',
          title: '$label: Compression speed limited',
          message: 'The maximum compression speed is low. Check whether the compression feels overly damped.',
          severity: RuleSeverity.info,
          category: RuleCategory.damping,
          isNote: true,
          metrics: {'P95 Comp': '${ch.speed?.p95CompMmS.toInt()} mm/s'},
        ));
      }
    }

    // --- N1-N3: Damping Zones ---
    final dominant = ch.dampingZoneShares?.dominantZone;
    if (dominant != null) {
      bool show = true;
      if (dominant == 'DEEP' && (ch.zoneDeepPct ?? 0) <= 5.0) show = false; // N3 condition

      if (show) {
        res.add(RuleResponse(
          ruleId: isFork ? 'N_${dominant}_FORK' : 'N_${dominant}_SHOCK',
          title: '$label: Dominant damping zone',
          message: 'The damping analysis is mostly based on the $dominant travel zone.',
          severity: RuleSeverity.info,
          category: RuleCategory.damping,
          isNote: true,
        ));
      }
    }

    // --- DM: Damping Slope ---
    if (ch.dampingSlope != null) {
      final r2 = ch.dampingR2 ?? 0;
      res.add(RuleResponse(
        ruleId: isFork ? 'DM_FORK' : 'DM_SHOCK',
        title: '$label: Damping profile',
        message: r2 < AppConfig.balanceWeakR2Ratio
            ? 'The damping profile shows low consistency (Weak R²). Insights might be less accurate.'
            : 'Informational: The $label damping slope is ${ch.dampingSlope?.toStringAsFixed(2)}.',
        severity: RuleSeverity.info,
        category: RuleCategory.damping,
        isNote: true,
        metrics: {'Slope': ch.dampingSlope?.toStringAsFixed(2), 'R²': r2.toStringAsFixed(2)},
      ));
    }

    return res;
  }

  static RuleResponse? _evaluateCO1(RuleInput input) {
    final comp = input.combined.travelCompare;
    if (comp == null) return null;
    return RuleResponse(
      ruleId: 'CO1',
      title: 'Travel comparison',
      message: 'Difference in distribution peaks: ${comp.peakDiff.toStringAsFixed(1)}%. '
          'Medians differ by ${comp.medianDiff.toStringAsFixed(1)}%.',
      severity: RuleSeverity.info,
      category: RuleCategory.balance,
      isNote: true,
      metrics: {
        'Peak Diff': '${comp.peakDiff.toStringAsFixed(1)}%',
        'P95 Diff': '${comp.p95Diff.toStringAsFixed(1)}%',
        'Active Diff': '${comp.activeDiff.toStringAsFixed(1)}%',
      },
    );
  }
}
