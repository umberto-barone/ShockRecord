/// SCOPO: Definire le regole diagnostiche relative alla molla e all'utilizzo della corsa.
/// COSA FA: Valuta se il setup è troppo duro o morbido, analizza il sag dinamico e suggerisce variazioni di pressione o volume (spacer).
/// COLLEGATO A: RuleEngine, RuleInput, AppConfig, AnalysisResult.
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_engine.dart';
import 'rule_gates.dart';
import 'rule_input.dart';

/// Regole relative alla molla (Spring) e alla distribuzione del travel.
class SpringRules {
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

    // Regola di bilanciamento (R5)
    if (!gates.channelDisabled[TelemetryChannel.fork]! && !gates.channelDisabled[TelemetryChannel.shock]!) {
      responses.addAll(_evaluateBalance(input, gates));
    }

    return responses;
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

    // Soglie specifiche per canale
    final maxTravelLow = isFork ? AppConfig.maxTravelLowPctFork : AppConfig.maxTravelLowPctShock;
    final sagHigh = isFork ? AppConfig.sagHighPctFork : AppConfig.sagHighPctShock;
    final sagLow = isFork ? AppConfig.sagLowPctFork : AppConfig.sagLowPctShock;

    // TODO(verifica futura): maxTravelPct dello shock in dominio ruota, vedi nota in rule_input.dart
    // --- R2: Setup too soft ---
    bool r2Triggered = false;
    if ((ch.maxTravelPct ?? 0) > AppConfig.maxTravelHighPct) {
      final repeatedBottomOut = (ch.bottomOutCount ?? 0) > 1 && (ch.maxTravelPct ?? 0) > AppConfig.bottomOutThresholdMaxPct;
      
      // Valutazione Metrica 2: esposizione finecorsa o bottom-out ripetuti
      if ((ch.endStrokeExposurePct ?? 0) > AppConfig.bottomOutExposureWarnPct || repeatedBottomOut) {
        
        // Verifica Metrica 3: utilizzo profondo (Deep Time o quota cicli profondi)
        final bool hasHighDeepUsage = (ch.zoneDeepPct ?? 0) > AppConfig.minDeepTimePct || 
                                     (ch.lengths?.deepSharePct ?? 0) > AppConfig.lengthDeepWarnPct;

        if (hasHighDeepUsage) {
          // Caso 1: Tutto vero -> Suggerimento di intervento sul setup
          r2Triggered = true;
          res.add(RuleResponse(
            ruleId: isFork ? 'R2_FORK' : 'R2_SHOCK',
            title: '$label: Setup too soft',
            message: 'The $label is using too much travel and staying too long in the deep zone. Consider increasing spring pressure or rate.',
            severity: RuleSeverity.warning,
            category: RuleCategory.travel,
            action: RuleAction.springUp,
            level: RuleLevel.spring,
            metrics: {
              'Max Travel': '${ch.maxTravelPct?.toStringAsFixed(1)}%',
              'Deep Time': '${ch.zoneDeepPct?.toStringAsFixed(1)}%',
              'Bottom-outs': ch.bottomOutCount ?? 0,
            },
          ));
        } else {
          // Caso 2: Metrica 1 e 2 vere, ma 3 falsa -> Solo Avviso informativo
          res.add(RuleResponse(
            ruleId: isFork ? 'R2_NOTICE_FORK' : 'R2_NOTICE_SHOCK',
            title: '$label: Occasional bottom-outs',
            message: 'Bottom-outs or end-stroke usage detected but deep travel time is low. Evaluate based on trail and style; normal for isolated hits, otherwise check spring pressure or rate.',
            severity: RuleSeverity.info,
            category: RuleCategory.travel,
            action: RuleAction.none,
            level: RuleLevel.none,
            metrics: {
              'Max Travel': '${ch.maxTravelPct?.toStringAsFixed(1)}%',
              'Exposure': '${ch.endStrokeExposurePct?.toStringAsFixed(1)}%',
              'Bottom-outs': ch.bottomOutCount ?? 0,
              'Deep Time': '${ch.zoneDeepPct?.toStringAsFixed(1)}%',
              'Deep Cycles': '${ch.lengths?.deepSharePct?.toStringAsFixed(1)}%',
            },
          ));
        }
      }
    }

    // TODO(verifica futura): maxTravelPct dello shock in dominio ruota, vedi nota in rule_input.dart
    // --- R1: Setup too stiff (Sospesa se G5) ---
    if (!gates.easySession && !r2Triggered) {
      if ((ch.maxTravelPct ?? 0) < maxTravelLow) {
        final activePct = ch.zoneActivePct ?? 0;
        final sagPct = ch.zoneSagPct ?? 0;
        // isWeak se Active > Sag: travel scarso ma almeno lavora più fuori dal sag che dentro.
        // Se Active <= Sag, allora è "Low Active" vero e proprio.
        final isWeak = activePct > sagPct;

        res.add(RuleResponse(
          ruleId: isFork ? 'R1_FORK' : 'R1_SHOCK',
          title: '$label: Setup too stiff',
          message: isWeak
              ? 'The $label does not reach its full travel although active time is decent. This can be fine on smoother trails or with a lighter riding style; otherwise check spring pressure/rate or preload.'
              : 'The $label is too stiff and not working effectively in its active range. Consider decreasing spring pressure.',
          severity: isWeak ? RuleSeverity.info : RuleSeverity.warning,
          category: RuleCategory.travel,
          action: isWeak ? RuleAction.none : RuleAction.springDown,
          level: isWeak ? RuleLevel.none : RuleLevel.spring,
          metrics: {
            'Max Travel': '${ch.maxTravelPct?.toStringAsFixed(1)}%',
            'Active Time': '${activePct.toStringAsFixed(1)}%',
            'Sag Time': '${sagPct.toStringAsFixed(1)}%',
          },
        ));
      }
    }

    // --- R3: Sag too deep ---
    if ((ch.sagActivePct ?? 0) > sagHigh) {
      res.add(RuleResponse(
        ruleId: isFork ? 'R3_FORK' : 'R3_SHOCK',
        title: '$label: Sag too deep',
        message: 'The dynamic sag is higher than recommended. This usually leads to a wallowy feel and poor geometry.',
        severity: RuleSeverity.warning,
        category: RuleCategory.travel,
        action: RuleAction.springUp,
        level: RuleLevel.spring,
        metrics: {'Active Sag': '${ch.sagActivePct?.toStringAsFixed(1)}%'},
      ));
    }

    // --- R4: Sag too shallow ---
    if ((ch.sagActivePct ?? 0) < sagLow) {
      res.add(RuleResponse(
        ruleId: isFork ? 'R4_FORK' : 'R4_SHOCK',
        title: '$label: Sag too shallow',
        message: 'The dynamic sag is lower than recommended, which might reduce traction and comfort.',
        severity: RuleSeverity.warning,
        category: RuleCategory.travel,
        action: RuleAction.springDown,
        level: RuleLevel.spring,
        metrics: {'Active Sag': '${ch.sagActivePct?.toStringAsFixed(1)}%'},
      ));
    }

    // --- TP1: Peak too low (Shape) ---
    if (ch.position != null && ch.position!.peakPct < AppConfig.peakLowPct) {
      res.add(RuleResponse(
        ruleId: isFork ? 'TP1_FORK' : 'TP1_SHOCK',
        title: '$label: Distribution peak too low',
        message: 'The suspension spends too much time in the very beginning of the travel. It might be too stiff.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        action: gates.shapeRulesAsNotes ? RuleAction.none : RuleAction.springDown,
        level: gates.shapeRulesAsNotes ? RuleLevel.none : RuleLevel.spring,
        isNote: gates.shapeRulesAsNotes,
        smallSample: gates.shapeRulesAsNotes,
        metrics: {'Peak Position': '${ch.position!.peakPct.toStringAsFixed(1)}%'},
      ));
    }

    // --- TP2: Peak too high (Shape) ---
    if (ch.position != null && ch.position!.peakPct > AppConfig.peakHighPct) {
      res.add(RuleResponse(
        ruleId: isFork ? 'TP2_FORK' : 'TP2_SHOCK',
        title: '$label: Distribution peak too high',
        message: 'The suspension spends too much time deep in the travel. It might be too soft.',
        severity: RuleSeverity.info,
        category: RuleCategory.travel,
        action: gates.shapeRulesAsNotes ? RuleAction.none : RuleAction.springUp,
        level: gates.shapeRulesAsNotes ? RuleLevel.none : RuleLevel.spring,
        isNote: gates.shapeRulesAsNotes,
        smallSample: gates.shapeRulesAsNotes,
        metrics: {'Peak Position': '${ch.position!.peakPct.toStringAsFixed(1)}%'},
      ));
    }

    // --- R14: Spacer More ---
    // TODO: Decidere se R2_NOTICE (che lascia r2Triggered = false) debba sopprimere R14 o meno.
    if (!r2Triggered && (ch.bottomOutCount ?? 0) >= 1) {
      final activePct = ch.zoneActivePct ?? 0;
      final sagPct = ch.zoneSagPct ?? 0;
      final bool isActiveLow = activePct <= sagPct;

      if ((ch.zoneDeepPct ?? 0) < AppConfig.r14DeepTimeMaxPct && isActiveLow) {
        res.add(RuleResponse(
          ruleId: isFork ? 'R14_FORK' : 'R14_SHOCK',
          title: '$label: Add volume spacers',
          message: 'The suspension bottoms out but stays too high in its active range. Adding volume spacers will provide more end-stroke support without making the start too stiff.',
          severity: RuleSeverity.warning,
          category: RuleCategory.travel,
          action: RuleAction.spacerMore,
          level: RuleLevel.spacer,
          metrics: {
            'Bottom-outs': ch.bottomOutCount ?? 0,
            'Deep Time': '${ch.zoneDeepPct?.toStringAsFixed(1)}%',
            'Active Time': '${activePct.toStringAsFixed(1)}%',
            'Sag Time': '${sagPct.toStringAsFixed(1)}%',
          },
        ));
      }
    }

    return res;
  }

  static List<RuleResponse> _evaluateBalance(RuleInput input, RuleGateResult gates) {
    final res = <RuleResponse>[];
    final fPos = input.fork.position;
    final sPos = input.shock.position;

    if (fPos != null && sPos != null) {
      // Ripiego su mediane se il picco è instabile (secondo picco TP5) o sessione corta (G6)
      final bool useFallback = gates.shapeRulesAsNotes || fPos.hasSecondPeak || sPos.hasSecondPeak;
      
      final double forkVal = useFallback ? fPos.medianPct : fPos.peakPct;
      final double shockVal = useFallback ? sPos.medianPct : sPos.peakPct;
      final double gap = (forkVal - shockVal).abs();
      final double threshold = useFallback ? AppConfig.medianGapPct : AppConfig.peakGapPct;
      final String metricName = useFallback ? 'medians' : 'peaks';
      final String metricLabel = useFallback ? 'Median' : 'Peak';

      if (gap > threshold) {
        // Verifica se uno dei sag è fuori range per determinare l'azione
        final isForkSagOut = (input.fork.sagActivePct ?? 0) > AppConfig.sagHighPctFork ||
                             (input.fork.sagActivePct ?? 0) < AppConfig.sagLowPctFork;
        final isShockSagOut = (input.shock.sagActivePct ?? 0) > AppConfig.sagHighPctShock ||
                              (input.shock.sagActivePct ?? 0) < AppConfig.sagLowPctShock;

        String msg = 'There is a significant difference in how the fork and shock are using their travel (based on $metricName).';
        RuleAction action = RuleAction.none;
        
        if (isForkSagOut && !isShockSagOut) {
          msg += ' Adjust the fork spring to rebalance the bike.';
          action = RuleAction.rebalance;
        } else if (isShockSagOut && !isForkSagOut) {
          msg += ' Adjust the shock spring to rebalance the bike.';
          action = RuleAction.rebalance;
        }

        res.add(RuleResponse(
          ruleId: 'R5',
          title: 'Travel Balance Issue',
          message: msg,
          severity: action == RuleAction.none ? RuleSeverity.info : RuleSeverity.warning,
          category: RuleCategory.balance,
          action: action,
          level: action == RuleAction.none ? RuleLevel.none : RuleLevel.spring,
          metrics: {
            'Fork $metricLabel': '${forkVal.toStringAsFixed(1)}%',
            'Shock $metricLabel': '${shockVal.toStringAsFixed(1)}%',
            'Gap': '${gap.toStringAsFixed(1)}%',
          },
        ));
      }
    }

    return res;
  }
}
