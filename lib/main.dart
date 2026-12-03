import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: ClimateMonitor(),
  ));
}

class ClimateMonitor extends StatefulWidget {
  const ClimateMonitor({super.key});

  @override
  State<ClimateMonitor> createState() =>
      _ClimateMonitorState();
}

class _ClimateMonitorState extends State<ClimateMonitor> {
  // Default language: Russian.
  bool isRussian = true;

  // Measurement data.
  List<FlSpot> temperature = [];
  List<FlSpot> humidity = [];
  List<FlSpot> frescoTemperature = [];
  List<FlSpot> dewPoint = [];
  List<FlSpot> temperatureDifference = [];

  List<DateTime> timestamps = [];

  String? fileName;
  int skippedRows = 0;

  // Condensation thresholds.
  static const double criticalThreshold = 3.0;
  static const double condensationThreshold = 0.0;

  // Language translation.
  String tr(String russian, String english) {
    return isRussian ? russian : english;
  }

  // Dew point calculation using the Magnus formula.
  double calculateDewPoint(
    double temperature,
    double humidity,
  ) {
    const double a = 17.27;
    const double b = 237.7;

    final double phi = humidity / 100;

    final double gamma =
        (a * temperature) / (b + temperature) +
            log(phi);

    return (b * gamma) / (a - gamma);
  }

  // Import and process CSV file.
  Future<void> importCSV() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );

      if (result == null) return;

      final file = result.files.single;

      if (file.bytes == null) {
        throw FormatException(
          tr(
            'Не удалось прочитать файл.',
            'Unable to read the file.',
          ),
        );
      }

      final content = utf8.decode(file.bytes!);
      final rows = const LineSplitter().convert(content);

      final readings = <({
        DateTime time,
        double temp,
        double hum,
        double fresco,
        double dew,
      })>[];

      int invalidRows = 0;

      for (final row in rows) {
        if (row.trim().isEmpty) continue;

        final columns = row.split(',');

        // Skip CSV header.
        if (columns.first
            .replaceAll('\uFEFF', '')
            .trim()
            .toLowerCase() == 'timestamp') {
          continue;
        }

        if (columns.length != 4) {
          invalidRows++;
          continue;
        }

        final time =
            DateTime.tryParse(columns[0].trim());

        final temp =
            double.tryParse(columns[1].trim());

        final hum =
            double.tryParse(columns[2].trim());

        final fresco =
            double.tryParse(columns[3].trim());

        // Validate CSV measurements.
        if (time == null ||
            temp == null ||
            hum == null ||
            fresco == null) {
          invalidRows++;
          continue;
        }

        if (!temp.isFinite ||
            !hum.isFinite ||
            !fresco.isFinite ||
            hum <= 0 ||
            hum > 100) {
          invalidRows++;
          continue;
        }

        final dew = calculateDewPoint(temp, hum);

        if (!dew.isFinite ||
            !(fresco - dew).isFinite) {
          invalidRows++;
          continue;
        }

        readings.add((
          time: time,
          temp: temp,
          hum: hum,
          fresco: fresco,
          dew: dew,
        ));
      }

      if (readings.isEmpty) {
        throw FormatException(
          tr(
            'Нет корректных измерений. '
            'CSV должен содержать четыре столбца.',
            'No valid measurements found. '
            'CSV must contain four columns.',
          ),
        );
      }

      // Sort measurements chronologically.
      readings.sort(
        (a, b) => a.time.compareTo(b.time),
      );

      final start = readings.first.time;

      if (!mounted) return;

      setState(() {
        fileName = file.name;
        skippedRows = invalidRows;

        timestamps =
            readings.map((r) => r.time).toList();

        temperature = [];
        humidity = [];
        frescoTemperature = [];
        dewPoint = [];
        temperatureDifference = [];

        for (final r in readings) {
          // Elapsed time in minutes.
          final x =
              r.time.difference(start).inMilliseconds /
                  60000;

          temperature.add(
            FlSpot(x, r.temp),
          );

          humidity.add(
            FlSpot(x, r.hum),
          );

          frescoTemperature.add(
            FlSpot(x, r.fresco),
          );

          dewPoint.add(
            FlSpot(x, r.dew),
          );

          // Fresco surface temperature - dew point.
          temperatureDifference.add(
            FlSpot(x, r.fresco - r.dew),
          );
        }
      });
    } catch (e) {
      if (!mounted) return;

      final message = e is FormatException
          ? e.message
          : tr(
              'Не удалось прочитать CSV-файл.',
              'Unable to read the CSV file.',
            );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${tr('Ошибка импорта', 'Import failed')}: '
            '$message',
          ),
        ),
      );
    }
  }

  // Create a measurement line.
  LineChartBarData chartLine(
    List<FlSpot> data,
    Color color,
  ) {
    return LineChartBarData(
      spots: data,
      color: color,
      isCurved: false,
      barWidth: 2,
      dotData: const FlDotData(
        show: true,
      ),
    );
  }

  // Create graph legend.
  Widget legend(
    String name,
    Color color, {
    bool dashed = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(
              3,
              (index) => Container(
                width: 5,
                height: 3,
                margin: const EdgeInsets.only(right: 2),
                color: color,
              ),
            ),
          )
        else
          Container(
            width: 21,
            height: 3,
            color: color,
          ),

        const SizedBox(width: 8),

        Flexible(
          child: Text(name),
        ),
      ],
    );
  }

  // Reusable graph widget.
  Widget buildChart(
    String title,
    List<LineChartBarData> lines, {
    List<Widget> legends = const [],
    bool showThresholds = false,
  }) {
    final values = lines
        .expand((line) => line.spots)
        .map((spot) => spot.y)
        .toList();

    double minY = values.reduce(min);
    double maxY = values.reduce(max);

    // Keep both thresholds visible in Graph 4.
    if (showThresholds) {
      minY = min(minY, condensationThreshold);
      maxY = max(maxY, criticalThreshold);
    }

    final padding =
        max((maxY - minY) * 0.1, 0.2);

    final maxX = temperature.last.x;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            // Graph legends.
            if (legends.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 20,
                runSpacing: 8,
                children: legends,
              ),
            ],

            const SizedBox(height: 20),

            SizedBox(
              height: 250,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: maxX > 0 ? maxX : 1,
                  minY: minY - padding,
                  maxY: maxY + padding,

                  lineBarsData: lines,

                  gridData: const FlGridData(
                    show: true,
                  ),

                  borderData: FlBorderData(
                    show: true,
                  ),

                  // Critical and condensation thresholds.
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      // Black critical threshold: 3°C.
                      if (showThresholds)
                        HorizontalLine(
                          y: criticalThreshold,
                          color: Colors.black,
                          strokeWidth: 2,
                          dashArray: [6, 4],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            labelResolver: (line) => '3°C',
                          ),
                        ),

                      // Red condensation threshold: 0°C.
                      if (showThresholds)
                        HorizontalLine(
                          y: condensationThreshold,
                          color: Colors.red,
                          strokeWidth: 2,
                          dashArray: [6, 4],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            labelResolver: (line) => '0°C',
                          ),
                        ),
                    ],
                  ),

                  // Graph axis labels.
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: false,
                      ),
                    ),

                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: false,
                      ),
                    ),

                    bottomTitles: AxisTitles(
                      axisNameSize: 24,
                      axisNameWidget: Text(
                        tr(
                          'Время (мин)',
                          'Elapsed time (min)',
                        ),
                      ),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval:
                            maxX > 0 ? maxX / 5 : 1,
                        minIncluded: true,
                        maxIncluded: true,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toStringAsFixed(
                              value ==
                                      value.roundToDouble()
                                  ? 0
                                  : 1,
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                            ),
                          );
                        },
                      ),
                    ),

                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 45,
                        minIncluded: false,
                        maxIncluded: false,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 11,
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  // Interactive measurement tooltips.
                  lineTouchData: const LineTouchData(
                    enabled: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Condensation risk explanation.
  Widget buildRiskExplanation() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Оценка риска конденсации',
                'Condensation risk assessment',
              ),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            Text(
              tr(
                'ΔT = Tфрески − Tточки росы',
                'ΔT = Tfresco − Tdew point',
              ),
            ),

            const SizedBox(height: 16),

            // Above critical threshold.
            Text(
              tr(
                'ΔT > 3°C: Выше критического порога.',
                'ΔT > 3°C: Above the critical threshold.',
              ),
              style: const TextStyle(
                color: Colors.green,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            // Critical zone.
            Text(
              tr(
                '0°C < ΔT ≤ 3°C: Критическая зона. '
                'Повышенный риск конденсации.',
                '0°C < ΔT ≤ 3°C: Critical zone. '
                'Increased condensation risk.',
              ),
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            // Possible condensation.
            Text(
              tr(
                'ΔT ≤ 0°C: Возможна конденсация.',
                'ΔT ≤ 0°C: Condensation is possible.',
              ),
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Main application interface.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr(
            'Мониторинг микроклимата',
            'Climate Monitor',
          ),
          style: const TextStyle(
            fontSize: 18,
          ),
        ),

        // Russian / English language switch.
        actions: [
          const Icon(Icons.language),

          const SizedBox(width: 8),

          DropdownButton<String>(
            value: isRussian ? 'RU' : 'EN',
            underline: const SizedBox(),

            items: const [
              DropdownMenuItem(
                value: 'RU',
                child: Text('RU'),
              ),
              DropdownMenuItem(
                value: 'EN',
                child: Text('EN'),
              ),
            ],

            onChanged: (value) {
              if (value == null) return;

              setState(() {
                isRussian = value == 'RU';
              });
            },
          ),

          const SizedBox(width: 16),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // CSV import button.
          ElevatedButton.icon(
            onPressed: importCSV,
            icon: const Icon(Icons.upload_file),
            label: Text(
              tr(
                'Импорт CSV',
                'Import CSV',
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Selected file name.
          Text(
            fileName ??
                tr(
                  'Файл не выбран',
                  'No file selected',
                ),
          ),

          // Number of measurements.
          Text(
            tr(
              'Количество измерений: '
              '${timestamps.length}',
              'Measurements: ${timestamps.length}',
            ),
          ),

          // Invalid CSV rows.
          if (skippedRows > 0)
            Text(
              tr(
                'Пропущено некорректных строк: '
                '$skippedRows',
                'Invalid rows skipped: $skippedRows',
              ),
              style: const TextStyle(
                color: Colors.red,
              ),
            ),

          const SizedBox(height: 20),

          if (temperature.isNotEmpty) ...[
            // GRAPH 1: Air temperature.
            buildChart(
              tr(
                'Температура воздуха (°C)',
                'Air temperature (°C)',
              ),
              [
                chartLine(
                  temperature,
                  Colors.orange,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // GRAPH 2: Relative air humidity.
            buildChart(
              tr(
                'Относительная влажность воздуха (%)',
                'Relative air humidity (%)',
              ),
              [
                chartLine(
                  humidity,
                  Colors.blue,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // GRAPH 3: Fresco temperature and dew point.
            buildChart(
              tr(
                'Температура поверхности фрески '
                'и точка росы (°C)',
                'Fresco surface temperature '
                'and dew point (°C)',
              ),
              [
                chartLine(
                  frescoTemperature,
                  Colors.purple,
                ),
                chartLine(
                  dewPoint,
                  Colors.teal,
                ),
              ],
              legends: [
                legend(
                  tr(
                    'Температура фрески',
                    'Fresco temperature',
                  ),
                  Colors.purple,
                ),
                legend(
                  tr(
                    'Точка росы',
                    'Dew point',
                  ),
                  Colors.teal,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // GRAPH 4: Temperature difference.
            buildChart(
              tr(
                'Разность температур: '
                'фреска − точка росы (°C)',
                'Temperature difference: '
                'fresco − dew point (°C)',
              ),
              [
                chartLine(
                  temperatureDifference,
                  Colors.green,
                ),
              ],

              // Display both 3°C and 0°C thresholds.
              showThresholds: true,

              legends: [
                legend(
                  tr(
                    'Разность температур',
                    'Temperature difference',
                  ),
                  Colors.green,
                ),

                legend(
                  tr(
                    'Критический порог (3°C)',
                    'Critical threshold (3°C)',
                  ),
                  Colors.black,
                  dashed: true,
                ),

                legend(
                  tr(
                    'Порог конденсации (0°C)',
                    'Condensation threshold (0°C)',
                  ),
                  Colors.red,
                  dashed: true,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Condensation risk explanation.
            buildRiskExplanation(),

          ] else
            Center(
              child: Text(
                tr(
                  'Импортируйте CSV-файл '
                  'для начала работы.',
                  'Import a CSV file to begin.',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
