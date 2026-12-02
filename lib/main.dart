import 'dart:convert';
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
  List<DateTime> timestamps = [];

  String fileName = 'No file selected';

  // Import and process the CSV file.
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

      final readings =
          <({DateTime time, double temp, double hum})>[];

      for (final row in rows) {
        final columns = row.split(',');

        if (columns.length != 3) continue;

        final time = DateTime.tryParse(columns[0].trim());
        final temp = double.tryParse(columns[1].trim());
        final hum = double.tryParse(columns[2].trim());

        // Skip invalid measurements and the CSV header.
        if (time == null || temp == null || hum == null) {
          continue;
        }

        if (!temp.isFinite ||
            !hum.isFinite ||
            hum < 0 ||
            hum > 100) {
          continue;
        }

        readings.add((
          time: time,
          temp: temp,
          hum: hum,
        ));
      }

      if (readings.isEmpty) {
        throw const FormatException(
          'No valid measurements found',
        );
      }

      // Sort measurements chronologically.
      readings.sort((a, b) => a.time.compareTo(b.time));

      final start = readings.first.time;

      if (!mounted) return;

      setState(() {
        fileName = file.name;

        timestamps = readings.map((r) => r.time).toList();

        temperature = readings.map((r) {
          final x = r.time.difference(start).inSeconds / 60;
          return FlSpot(x, r.temp);
        }).toList();

        humidity = readings.map((r) {
          final x = r.time.difference(start).inSeconds / 60;
          return FlSpot(x, r.hum);
        }).toList();
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }

  // Generate a line graph.
  Widget buildChart(
    String title,
    List<FlSpot> data,
    Color color,
  ) {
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

            const SizedBox(height: 20),

            SizedBox(
              height: 230,
              child: LineChart(
                LineChartData(
                  lineBarsData: [
                    LineChartBarData(
                      spots: data,
                      isCurved: false,
                      color: color,
                      barWidth: 2,
                      dotData: const FlDotData(
                        show: true,
                      ),
                    ),
                  ],

                  titlesData: const FlTitlesData(
                    topTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: false,
                      ),
                    ),

                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: false,
                      ),
                    ),

                    bottomTitles: AxisTitles(
                      axisNameWidget: Text(
                        'Elapsed time (min)',
                      ),
                      sideTitles: SideTitles(
                        showTitles: true,
                      ),
                    ),

                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 42,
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
            buildChart(
              'Temperature (°C)',
              temperature,
              Colors.orange,
            ),

            const SizedBox(height: 16),

            buildChart(
              'Air humidity (%)',
              humidity,
              Colors.blue,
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
