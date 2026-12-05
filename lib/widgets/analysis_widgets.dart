/// SCOPO: Fornire componenti UI riutilizzabili per la visualizzazione dei risultati dell'analisi.
/// COSA FA: Definisce widget come MetricTile, DampingZoneTile e altri elementi grafici standardizzati per le schermate di analisi.
/// COLLEGATO A: AnalysisResultView, TelemetryAnalysisScreen.
import 'package:flutter/material.dart';

/// Tile per le metriche rapide (es. SAG, Max Travel).
/// Tornato allo stile originale: leggero, senza sfondo bianco fisso.
class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final String? subLabel;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.subLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.grey[600],
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color ?? Colors.black87,
                height: 1.1,
              ),
              textAlign: TextAlign.center,
            ),
            if (subLabel != null) ...[
              const SizedBox(height: 2),
              Text(
                subLabel!,
                style: TextStyle(
                  fontSize: 7.5,
                  color: color ?? Colors.grey[500],
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Scheda per le metriche avanzate (Extra View).
/// Ripristinato lo slider e il menu a scomparsa (ExpansionTile).
class ExtraMetricCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final double value;
  final double min;
  final double max;
  final String valueLabel;
  final String statusText;
  final Color color;
  final List<String> secondary;

  const ExtraMetricCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.valueLabel,
    required this.statusText,
    required this.color,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 14),
          // Ripristino dello Slider visivo
          _buildInternalSlider(value, min, max, color),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                valueLabel,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          // Ripristino dei dettagli espandibili
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              title: const Text(
                'DETAILS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.orange,
                  letterSpacing: 0.5,
                ),
              ),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 16),
              dense: true,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: secondary
                        .map(
                          (s) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              s,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInternalSlider(double val, double min, double max, Color color) {
    return Stack(
      children: [
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        FractionallySizedBox(
          widthFactor: ((val - min) / (max - min)).clamp(0.0, 1.0),
          child: Container(
            height: 6,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ],
    );
  }
}

class CompactMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const CompactMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "$label: ",
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[700],
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color ?? Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TravelMetricsRow extends StatelessWidget {

  final double median;
  final double peak;
  final double p95;

  const TravelMetricsRow({
    super.key,
    required this.median,
    required this.peak,
    required this.p95,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MetricTile(
          label: 'Median',
          value: '${median.toStringAsFixed(1)}%',
          color: Colors.blueAccent,
        ),
        MetricTile(
          label: 'Peak',
          value: '${peak.toStringAsFixed(1)}%',
          color: Colors.orange,
        ),
        MetricTile(
          label: 'P95',
          value: '${p95.toStringAsFixed(1)}%',
          color: Colors.redAccent,
        ),
      ],
    );
  }
}

class CompactTravelMetricsRow extends StatelessWidget {
  final double median;
  final double peak;
  final double p95;

  const CompactTravelMetricsRow({
    super.key,
    required this.median,
    required this.peak,
    required this.p95,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "Pos.",
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey[800],
            ),
          ),
          const SizedBox(width: 8),
          CompactMetricTile(
            label: 'Med',
            value: '${median.toStringAsFixed(1)}%',
            color: Colors.blueAccent,
          ),
          CompactMetricTile(
            label: 'Peak',
            value: '${peak.toStringAsFixed(1)}%',
            color: Colors.orange,
          ),
          CompactMetricTile(
            label: 'P95',
            value: '${p95.toStringAsFixed(1)}%',
            color: Colors.redAccent,
          ),
        ],
      ),
    );
  }
}

class CompactTravelZonesRow extends StatelessWidget {
  final double ext;
  final double sag;
  final double act;
  final double deep;

  const CompactTravelZonesRow({
    super.key,
    required this.ext,
    required this.sag,
    required this.act,
    required this.deep,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "Time",
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey[800],
            ),
          ),
          const SizedBox(width: 8),
          CompactMetricTile(label: "Ext", value: "${ext.toInt()}%", color: Colors.yellow.shade800),
          CompactMetricTile(label: "Sag", value: "${sag.toInt()}%", color: Colors.orange),
          CompactMetricTile(label: "Act", value: "${act.toInt()}%", color: Colors.green),
          CompactMetricTile(label: "Deep", value: "${deep.toInt()}%", color: Colors.red),
        ],
      ),
    );
  }
}

class TravelDeltaMetricsRow extends StatelessWidget {

  final double medianDelta;
  final double peakDelta;
  final double p95Delta;

  const TravelDeltaMetricsRow({
    super.key,
    required this.medianDelta,
    required this.peakDelta,
    required this.p95Delta,
  });

  String _formatDelta(double val) {
    final String formatted = val.toStringAsFixed(1);
    if (formatted == "0.0" || formatted == "-0.0") return "0.0%";
    final String sign = val > 0 ? '+' : '';
    return '$sign$formatted%';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MetricTile(
          label: 'Median Delta',
          value: _formatDelta(medianDelta),
          color: Colors.blueAccent,
        ),
        MetricTile(
          label: 'Peak Delta',
          value: _formatDelta(peakDelta),
          color: Colors.orange,
        ),
        MetricTile(
          label: 'P95 Delta',
          value: _formatDelta(p95Delta),
          color: Colors.redAccent,
        ),
      ],
    );
  }
}
