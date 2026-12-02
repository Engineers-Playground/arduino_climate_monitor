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
  List<FlSpot> temperature = [];
  List<FlSpot> humidity = [];
  List<FlSpot> frescoTemperature = [];
  List<FlSpot> dewPoint = [];
  List<FlSpot> temperatureDifference = [];

  List<DateTime> timestamps = [];

  String fileName = 'No file selected';

  // Calculate dew point using the Magnus formula.
  double calculateDewPoint(
    double temperature,
    double humidity,
  ) {
    const double a = 17.27;
    const double b = 237.7;

    final double phi = humidity / 100;

    final double gamma =
        (a * temperature) / (b + temperature) + log(phi);

    return (b * gamma) / (a - gamma);
  }

  // Import and process CSV data.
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
        throw const FormatException('Unable to read file');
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

      for (final row in rows) {
        final columns = row.split(',');

        if (columns.length != 4) continue;

        final time =
            DateTime.tryParse(columns[0].trim());

        final temp =
            double.tryParse(columns[1].trim());

        final hum =
            double.tryParse(columns[2].trim());

        final fresco =
            double.tryParse(columns[3].trim());

        // Skip invalid rows and the CSV header.
        if (time == null ||
            temp == null ||
            hum == null ||
            fresco == null) {
          continue;
        }

        if (!temp.isFinite ||
            !hum.isFinite ||
            !fresco.isFinite ||
            hum <= 0 ||
            hum > 100) {
          continue;
        }

        final dew = calculateDewPoint(temp, hum);

        if (!dew.isFinite) continue;

        readings.add((
          time: time,
          temp: temp,
          hum: hum,
          fresco: fresco,
          dew: dew,
        ));
      }

      if (readings.isEmpty) {
        throw const FormatException(
          'No valid measurements found. '
          'CSV must contain four columns.',
        );
      }

      // Sort measurements chronologically.
      readings.sort((a, b) => a.time.compareTo(b.time));

      final start = readings.first.time;

      if (!mounted) return;

      setState(() {
        fileName = file.name;

        timestamps =
            readings.map((r) => r.time).toList();

        temperature = [];
        humidity = [];
        frescoTemperature = [];
        dewPoint = [];
        temperatureDifference = [];

        for (final r in readings) {
          final x =
              r.time.difference(start).inMilliseconds /
                  60000;

          temperature.add(FlSpot(x, r.temp));

          humidity.add(FlSpot(x, r.hum));

          frescoTemperature.add(FlSpot(x, r.fresco));

          dewPoint.add(FlSpot(x, r.dew));

          temperatureDifference.add(
            FlSpot(x, r.fresco - r.dew),
          );
        }
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Import failed: $e'),
        ),
      );
    }
  }

  // Create a graph line.
  LineChartBarData chartLine(
    List<FlSpot> data,
    Color color,
  ) {
    return LineChartBarData(
      spots: data,
      color: color,
      isCurved: false,
      barWidth: 2,
      dotData: const FlDotData(show: true),
    );
  }

  // Create a graph legend.
  Widget legend(String name, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 4,
          color: color,
        ),
        const SizedBox(width: 8),
        Text(name),
      ],
    );
  }

  // Generate a graph with one or more lines.
  Widget buildChart(
    String title,
    List<LineChartBarData> lines, {
    List<Widget> legends = const [],
    bool showZeroLine = false,
  }) {
    final values = lines
        .expand((line) => line.spots)
        .map((spot) => spot.y)
        .toList();

    double minY = values.reduce(min);
    double maxY = values.reduce(max);

    // Include the condensation threshold in graph 4.
    if (showZeroLine) {
      minY = min(minY, 0.0);
      maxY = max(maxY, 0.0);
    }

    final padding = max((maxY - minY) * 0.1, 0.2);

    final maxX = temperature.last.x;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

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

                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      if (showZeroLine)
                        HorizontalLine(
                          y: 0,
                          color: Colors.red,
                          strokeWidth: 2,
                          dashArray: [6, 4],
                        ),
                    ],
                  ),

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
                      axisNameWidget: const Text(
                        'Elapsed time (min)',
                      ),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: maxX > 0 ? maxX / 5 : 1,
                        minIncluded: false,
                        maxIncluded: false,
                      ),
                    ),

                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 45,
                        minIncluded: false,
                        maxIncluded: false,
                      ),
                    ),
                  ),
                ),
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
        title: const Text('Climate Monitor'),
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ElevatedButton.icon(
            onPressed: importCSV,
            icon: const Icon(Icons.upload_file),
            label: const Text('Import CSV'),
          ),

          const SizedBox(height: 12),

          Text(fileName),

          Text('${timestamps.length} measurements'),

          const SizedBox(height: 20),

          if (temperature.isNotEmpty) ...[

            // Graph 1: Air temperature.
            buildChart(
              'Air temperature (°C)',
              [
                chartLine(temperature, Colors.orange),
              ],
            ),

            const SizedBox(height: 16),

            // Graph 2: Relative air humidity.
            buildChart(
              'Air humidity (%)',
              [
                chartLine(humidity, Colors.blue),
              ],
            ),

            const SizedBox(height: 16),

            // Graph 3: Fresco temperature and dew point.
            buildChart(
              'Fresco temperature and dew point (°C)',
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
                  'Fresco temperature',
                  Colors.purple,
                ),
                legend(
                  'Dew point',
                  Colors.teal,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Graph 4: Temperature difference.
            buildChart(
              'Fresco temperature − Dew point (°C)',
              [
                chartLine(
                  temperatureDifference,
                  Colors.green,
                ),
              ],
              showZeroLine: true,
              legends: [
                legend(
                  'Temperature difference',
                  Colors.green,
                ),
                legend(
                  'Condensation threshold',
                  Colors.red,
                ),
              ],
            ),

            const SizedBox(height: 12),

            const Text(
              'ΔT > 0°C: Surface above dew point.\n'
              'ΔT = 0°C: Condensation threshold.\n'
              'ΔT < 0°C: Condensation is possible.',
            ),

          ] else
            const Center(
              child: Text(
                'Import a CSV file to begin.',
              ),
            ),
        ],
      ),
    );
  }
}
