import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(
    home: SESApp(),
    debugShowCheckedModeBanner: false,
  ));
}

class SESApp extends StatefulWidget {
  const SESApp({super.key});

  @override
  State<SESApp> createState() => _SESAppState();
}

class _SESAppState extends State<SESApp> {
  final TextEditingController periodeCtrl = TextEditingController(text: "12");
  final TextEditingController tahunCtrl = TextEditingController(text: "2021");
  final TextEditingController alphaCtrl = TextEditingController(text: "0.5");

  final List<TextEditingController> dataCtrls = [];
  List<Map<String, dynamic>> hasilForecast = [];
  List<Map<String, dynamic>> hasilNext = [];

  void generateDataFields() {
    dataCtrls.clear();
    int n = int.tryParse(periodeCtrl.text) ?? 0;
    for (int i = 0; i < n; i++) {
      dataCtrls.add(TextEditingController());
    }
    setState(() {});
  }

  void hitungSES() {
    int n = int.parse(periodeCtrl.text);
    int startYear = int.parse(tahunCtrl.text);
    double alpha = double.parse(alphaCtrl.text);

    List<double> data = [];
    for (var ctrl in dataCtrls) {
      if (ctrl.text.isNotEmpty) {
        data.add(double.parse(ctrl.text));
      }
    }

    if (data.length != n) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Data periode belum lengkap")),
      );
      return;
    }

    List<double> forecasts = singleExponentialSmoothing(data, alpha);

    hasilForecast = [];
    for (int i = 0; i < data.length; i++) {
      int year = startYear + (i ~/ 12);
      String month = monthNames[i % 12];
      hasilForecast.add({
        "month": month,
        "year": year,
        "actual": data[i].toStringAsFixed(2),
        "forecast": forecasts[i].toStringAsFixed(2),
      });
    }

    // Peramalan 12 bulan berikutnya
    double nextForecast = forecasts.last;
    hasilNext = [];
    for (int j = 0; j < 12; j++) {
      int year = startYear + ((n + j) ~/ 12);
      String month = monthNames[(n + j) % 12];
      hasilNext.add({
        "month": month,
        "year": year,
        "forecast": nextForecast.toStringAsFixed(2),
      });
    }

    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    generateDataFields();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Single Exponential Smoothing")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Input basic
            TextField(
              controller: periodeCtrl,
              decoration: const InputDecoration(labelText: "Jumlah Periode (n)"),
              keyboardType: TextInputType.number,
              onChanged: (_) => generateDataFields(),
            ),
            TextField(
              controller: tahunCtrl,
              decoration: const InputDecoration(labelText: "Tahun Awal"),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: alphaCtrl,
              decoration: const InputDecoration(labelText: "Alpha (0<α<1)"),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 12),
            const Text("Data Aktual"),
            Column(
              children: List.generate(dataCtrls.length, (i) {
                return TextField(
                  controller: dataCtrls[i],
                  decoration: InputDecoration(
                    labelText: "${monthNames[i % 12]}",
                  ),
                  keyboardType: TextInputType.number,
                );
              }),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: hitungSES,
              child: const Text("Hitung SES"),
            ),
            const SizedBox(height: 16),
            if (hasilForecast.isNotEmpty) ...[
              const Text("Hasil Peramalan SES", style: TextStyle(fontWeight: FontWeight.bold)),
              DataTable(
                columns: const [
                  DataColumn(label: Text("Bulan")),
                  DataColumn(label: Text("Tahun")),
                  DataColumn(label: Text("Aktual")),
                  DataColumn(label: Text("Forecast")),
                ],
                rows: hasilForecast.map((row) {
                  return DataRow(cells: [
                    DataCell(Text(row["month"])),
                    DataCell(Text(row["year"].toString())),
                    DataCell(Text(row["actual"])),
                    DataCell(Text(row["forecast"])),
                  ]);
                }).toList(),
              ),
              const SizedBox(height: 16),
              const Text("Peramalan 12 Bulan Berikutnya", style: TextStyle(fontWeight: FontWeight.bold)),
              DataTable(
                columns: const [
                  DataColumn(label: Text("Bulan")),
                  DataColumn(label: Text("Tahun")),
                  DataColumn(label: Text("Forecast")),
                ],
                rows: hasilNext.map((row) {
                  return DataRow(cells: [
                    DataCell(Text(row["month"])),
                    DataCell(Text(row["year"].toString())),
                    DataCell(Text(row["forecast"])),
                  ]);
                }).toList(),
              ),
            ]
          ],
        ),
      ),
    );
  }
}

/// Fungsi Single Exponential Smoothing
List<double> singleExponentialSmoothing(List<double> data, double alpha) {
  List<double> forecasts = [];
  double fPrev = data[0];
  forecasts.add(fPrev);

  for (int t = 0; t < data.length - 1; t++) {
    double fNext = alpha * data[t] + (1 - alpha) * fPrev;
    forecasts.add(fNext);
    fPrev = fNext;
  }
  return forecasts;
}

/// Nama bulan
const List<String> monthNames = [
  "Januari",
  "Februari",
  "Maret",
  "April",
  "Mei",
  "Juni",
  "Juli",
  "Agustus",
  "September",
  "Oktober",
  "November",
  "Desember"
];
