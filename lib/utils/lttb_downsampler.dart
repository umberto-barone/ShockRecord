/// SCOPO: Ridurre il numero di punti nei grafici preservando le caratteristiche visive salienti.
/// COSA FA: Implementa l'algoritmo Largest Triangle Three Buckets (LTTB) per il downsampling di liste di FlSpot.
/// COLLEGATO A: fl_chart package, varie schermate con grafici (AnalysisResultView).
import 'package:fl_chart/fl_chart.dart';

/// Helper per implementare l'algoritmo Largest Triangle Three Buckets (LTTB).
/// Utile per ridurre il numero di punti in un grafico preservandone la forma visiva.
class LTTBDownsampler {
  
  /// Esegue il downsampling di una lista di FlSpot.
  /// [data]: La lista originale di punti.
  /// [threshold]: Il numero massimo di punti desiderati in uscita.
  static List<FlSpot> sample(List<FlSpot> data, int threshold) {
    int dataLength = data.length;
    if (threshold >= dataLength || threshold <= 2) {
      return data; // Non serve campionare
    }

    List<FlSpot> sampled = [];
    //int sampledIndex = 0;

    // Bucket size. Lasciamo fuori il primo e l'ultimo punto.
    double every = (dataLength - 2) / (threshold - 2);

    int a = 0; // Punto precedentemente selezionato
    int nextA = 0;

    sampled.add(data[a]); // Aggiungiamo sempre il primo punto

    for (int i = 0; i < threshold - 2; i++) {
      // Calcoliamo la media del bucket successivo
      double avgX = 0;
      double avgY = 0;
      int avgRangeStart = ((i + 1) * every).floor() + 1;
      int avgRangeEnd = ((i + 2) * every).floor() + 1;
      avgRangeEnd = avgRangeEnd < dataLength ? avgRangeEnd : dataLength;

      int avgRangeLength = avgRangeEnd - avgRangeStart;

      for (int j = avgRangeStart; j < avgRangeEnd; j++) {
        avgX += data[j].x;
        avgY += data[j].y;
      }
      avgX /= avgRangeLength;
      avgY /= avgRangeLength;

      // Cerchiamo il punto nel bucket corrente che massimizza l'area del triangolo
      int rangeOffset = (i * every).floor() + 1;
      int rangeTo = ((i + 1) * every).floor() + 1;

      double pointAX = data[a].x;
      double pointAY = data[a].y;

      double maxArea = -1;
      for (int j = rangeOffset; j < rangeTo; j++) {
        // Area del triangolo: 0.5 * |x1(y2 - y3) + x2(y3 - y1) + x3(y1 - y2)|
        double area = (pointAX * (data[j].y - avgY) +
                data[j].x * (avgY - pointAY) +
                avgX * (pointAY - data[j].y))
            .abs() * 0.5;
        
        if (area > maxArea) {
          maxArea = area;
          nextA = j;
        }
      }

      sampled.add(data[nextA]);
      a = nextA; // Questo punto diventa il riferimento per il prossimo bucket
    }

    sampled.add(data[dataLength - 1]); // Aggiungiamo sempre l'ultimo punto

    return sampled;
  }
}
