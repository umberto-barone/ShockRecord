/// SCOPO: Analizzare il bilanciamento tra forcella e ammortizzatore.
/// COSA FA: Confronta l'utilizzo del travel e le velocità tra i due assi per rilevare sbilanciamenti di assetto o di smorzamento.
/// COLLEGATO A: RuleEngine, RuleInput.
import '../models/telemetry_record.dart';
import '../services/app_config.dart';
import 'rule_engine.dart';
import 'rule_gates.dart';
import 'rule_input.dart';

/// Gestisce le regole di bilanciamento tra Fork e Shock.
class BalanceRules {
  
  static List<RuleResponse> evaluate(RuleInput input, RuleGateResult gates) {
    final responses = <RuleResponse>[];

    // Se uno dei due canali è disabilitato, non possiamo valutare il bilanciamento
    if (gates.channelDisabled[TelemetryChannel.fork]! || 
        gates.channelDisabled[TelemetryChannel.shock]!) {
      return responses;
    }

    responses.addAll(_evaluateCompressionLead(input));

    return responses;
  }

  static List<RuleResponse> _evaluateCompressionLead(RuleInput input) {
    final res = <RuleResponse>[];
    final combined = input.combined;

    // Utilizziamo le metriche combinate per valutare chi "guida" la compressione
    // Se il bilanciamento è scarso, suggeriamo correzioni
    if (combined.compBalancedPct != null && 
        combined.compBalancedPct! < AppConfig.balanceScoreWarn && 
        combined.compBalancedPct! > 0) {
      
      // Nota: Qui servirebbero frontUnbalancedPct e rearUnbalancedPct nel RuleCombinedInput
      // Per ora usiamo una logica basata sui dati disponibili o placeholder se non ancora mappati perfettamente
      // In un'implementazione reale, questi dati verrebbero dal DynamicBalance dell'AnalysisResult.
      
      // Esempio di logica se avessimo i dati:
      /*
      if (combined.frontUnbalancedPct > combined.rearUnbalancedPct) {
        res.add(RuleResponse(
          ruleId: 'R12_FRONT_LEAD',
          title: 'Compression Lead: Front',
          message: 'Fork leads in compression. The front is moving faster than the rear. Consider closing Fork LSC or opening Shock LSC.',
          severity: RuleSeverity.info,
          category: RuleCategory.balance,
          priority: 50,
        ));
      } else {
        res.add(RuleResponse(
          ruleId: 'R12_REAR_LEAD',
          title: 'Compression Lead: Rear',
          message: 'Shock leads in compression. The rear is moving faster than the front. Consider closing Shock LSC or opening Fork LSC.',
          severity: RuleSeverity.info,
          category: RuleCategory.balance,
          priority: 51,
        ));
      }
      */
    }
    return res;
  }
}
