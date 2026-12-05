/*
  * SCOPO: Utilità per la creazione e la gestione dei grafici nell'applicazione.
  * COSA FA: Implementa il downsampling dei dati tramite algoritmo LTTB in Isolate separati
  *         e fornisce il widget RideChart per visualizzare l'andamento della corsa nel tempo.
  * COLLEGATO A: Utilizzato in AnalysisScreen e HomeScreen per visualizzare graficamente la telemetria.
  */

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shockrecord/models/telemetry_record.dart';
import 'package:flutter/foundation.dart';
import 'package:shockrecord/services/app_config.dart';
import 'package:shockrecord/utils/lttb_downsampler.dart';

// --- FUNZIONE PER IL CALCOLO ASINCRONO ---
// Per evitare l'errore "Invalid arguments", definiamo una classe per i parametri
class _DownsampleParams {
  final List<TelemetryRecord> records;
  final int targetPoints;
  _DownsampleParams(this.records, this.targetPoints);
}

// Questa è la funzione che gira nell'Isolate separato
List<FlSpot> _processLTTB(_DownsampleParams params) {
  // Convertiamo i TelemetryRecord in FlSpot (X = tempo, Y = spostamento)
  // Nota: Normalizziamo il tempo partendo da 0
  if (params.records.isEmpty) return [];
  
  final startTime = params.records.first.timestampUs;
  List<FlSpot> fullSpots = params.records.map((r) {
    return FlSpot((r.timestampUs - startTime) / 1000000.0, r.forkMm);
  }).toList();

  // Chiamiamo il tuo algoritmo LTTB esistente
  return LTTBDownsampler.sample(fullSpots, params.targetPoints);
}

/// Avvia il downsampling LTTB in modo asincrono
Future<List<FlSpot>> downsampleData(List<TelemetryRecord> records, int targetPointCount) {
  // Usiamo compute per non bloccare la UI
  return compute(_processLTTB, _DownsampleParams(records, targetPointCount));
}

/// Widget per il grafico della sessione (usato nel Summary)
class RideChart extends StatelessWidget {
  final List<FlSpot> spots;
  final double maxForkTravel;
  final double dynamicSag;
  final double bottomOutLimit;

  const RideChart({
    super.key,
    required this.spots,
    required this.maxForkTravel,
    required this.dynamicSag,
    required this.bottomOutLimit,
  });

  @override
  Widget build(BuildContext context) {
    final settings = AppConfig.instance;
    final bool showGrid = settings.showChartGrid;

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxForkTravel + 10,
        lineTouchData: const LineTouchData(enabled: false), // Migliora lo scroll
        gridData: FlGridData(
          show: showGrid,
          drawVerticalLine: true,
          getDrawingHorizontalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
          getDrawingVerticalLine: (v) => FlLine(color: Colors.grey.withValues(alpha: 0.1), strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: 10, // Etichetta ogni 10 secondi
              getTitlesWidget: (value, meta) => Text('${value.toInt()}s', style: const TextStyle(fontSize: 9)),
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (value, meta) => Text('${value.toInt()}', style: const TextStyle(fontSize: 9)),
            ),
          ),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: dynamicSag,
              color: Colors.blueAccent.withValues(alpha: 0.6),
              strokeWidth: 2,
              dashArray: [5, 5],
              label: HorizontalLineLabel(show: true, labelResolver: (_) => 'SAG', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
            ),
            HorizontalLine(
              y: bottomOutLimit,
              color: Colors.redAccent.withValues(alpha: 0.6),
              strokeWidth: 2,
              dashArray: [10, 2],
              label: HorizontalLineLabel(show: true, labelResolver: (_) => 'B.O.', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: Colors.orange,
            barWidth: 1.5,
            dotData: const FlDotData(show: false),
          ),
        ],
        borderData: FlBorderData(show: true, border: Border(bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.5)), left: BorderSide(color: Colors.grey.withValues(alpha: 0.5)))),
      ),
    );
  }
}
