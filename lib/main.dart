import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';

void main() {
  runApp(MaterialApp(
    home: const SESApp(),
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.light(
        primary: Colors.indigo,
        secondary: Colors.indigoAccent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
        fillColor: Colors.indigo.shade50,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: MaterialStatePropertyAll(Colors.indigo),
          foregroundColor: MaterialStatePropertyAll(Colors.white),
          padding: MaterialStatePropertyAll(
              EdgeInsets.symmetric(vertical: 14, horizontal: 24)),
          shape: MaterialStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          textStyle: MaterialStatePropertyAll(
              TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 2,
        centerTitle: true,
      ),
      textTheme: TextTheme(
        titleLarge:
        TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Colors.indigo),
        bodyMedium: TextStyle(fontSize: 16),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: MaterialStatePropertyAll(Colors.indigo.shade100),
        dataRowColor: MaterialStatePropertyAll(Colors.white),
        headingTextStyle: TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo),
      ),
    ),
  ));
}

class SESApp extends StatefulWidget {
  const SESApp({super.key});

  @override
  State<SESApp> createState() => _SESAppState();
}

class _SESAppState extends State<SESApp> {
  // Manual inputs
  final TextEditingController periodeCtrl = TextEditingController(text: "12");
  final TextEditingController tahunCtrl = TextEditingController(text: "2021");
  final TextEditingController alphaCtrl = TextEditingController(text: "0.5");
  final List<TextEditingController> dataCtrls = [];

  // CSV inputs & results
  String selectedColumn = "AveragePrice";
  List<double> csvData = [];
  int csvLimit = 12; // cached integer limit
  final TextEditingController csvLimitCtrl = TextEditingController(text: "12");
  List<Map<String, dynamic>> hasilCsvForecast = [];
  List<Map<String, dynamic>> hasilCsvNext = [];

  // Manual results
  List<Map<String, dynamic>> hasilManual = [];

  @override
  void initState() {
    super.initState();
    generateDataFields();
  }

  @override
  void dispose() {
    periodeCtrl.dispose();
    tahunCtrl.dispose();
    alphaCtrl.dispose();
    csvLimitCtrl.dispose();
    for (var c in dataCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void generateDataFields() {
    int n = int.tryParse(periodeCtrl.text) ?? 0;
    // dispose old first
    for (var c in dataCtrls) {
      c.dispose();
    }
    dataCtrls.clear();
    for (int i = 0; i < n; i++) {
      dataCtrls.add(TextEditingController());
    }
    setState(() {});
  }

  /// Upload CSV (mengutamakan bytes agar aman di Web)
  Future<void> uploadCSV() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      withData: true, // penting untuk web agar bytes tersedia
    );

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tidak ada file yang dipilih")),
      );
      return;
    }

    final platformFile = result.files.single;
    String content = "";

    try {
      if (platformFile.bytes != null) {
        // Gunakan bytes — aman untuk web & biasanya tersedia di mobile/desktop jika withData true
        Uint8List bytes = platformFile.bytes!;
        content = String.fromCharCodes(bytes);
      } else {
        // Jika bytes null (jarang jika withData true), tampilkan error agar user tahu
        throw Exception("File bytes tidak tersedia. Pastikan withData=true atau jalankan di platform non-web.");
      }
    } catch (e) {
      print("DEBUG: Gagal membaca file: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Gagal membaca file: $e")),
      );
      return;
    }

    // Parse CSV
    List<List<dynamic>> csvTable;
    try {
      csvTable = const CsvToListConverter().convert(content);
      if (csvTable.isEmpty) throw Exception("CSV kosong");
    } catch (e) {
      print("DEBUG: Gagal parse CSV: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Gagal parse CSV: $e")),
      );
      return;
    }

    // Debug header
    print("DEBUG: Header CSV => ${csvTable[0]}");

    // cari index kolom data terpilih (AveragePrice/Total Volume)
    List<dynamic> header = csvTable[0];
    int colIndex = header.indexOf(selectedColumn);
    if (colIndex == -1) {
      // try case-insensitive contains
      for (int i = 0; i < header.length; i++) {
        if (header[i].toString().toLowerCase().contains(selectedColumn.toLowerCase())) {
          colIndex = i;
          break;
        }
      }
    }

    if (colIndex == -1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Kolom '$selectedColumn' tidak ditemukan di CSV.")),
      );
      print("DEBUG: Kolom $selectedColumn tidak ditemukan dalam header ${header.map((e) => e.toString()).toList()}");
      return;
    }

    // --- Cari kolom tanggal (jika ada) dan set tahunCtrl ke tahun pertama yang tersedia ---
    int dateColIndex = -1;
    // cari header yang mengandung 'date' atau 'year'
    for (int i = 0; i < header.length; i++) {
      final h = header[i].toString().toLowerCase();
      if (h.contains('date') || h.contains('tanggal') || h.contains('year') || h.contains('tahun')) {
        dateColIndex = i;
        break;
      }
    }

    int? detectedMinYear;
    if (dateColIndex != -1) {
      List<int> years = [];
      for (int i = 1; i < csvTable.length; i++) {
        try {
          final cell = csvTable[i][dateColIndex].toString();
          // coba parse ISO-like
          DateTime? dt;
          try {
            dt = DateTime.tryParse(cell);
          } catch (_) {
            dt = null;
          }
          if (dt != null) {
            years.add(dt.year);
            continue;
          }
          // jika gagal, cari sequence 4 digit (tahun)
          final match = RegExp(r'(\d{4})').firstMatch(cell);
          if (match != null) {
            final y = int.parse(match.group(1)!);
            // skip unrealistic years
            if (y >= 1900 && y <= 2100) years.add(y);
          }
        } catch (e) {
          // skip
          print("DEBUG: gagal mengekstrak tahun dari row $i dateColIndex $dateColIndex => ${csvTable[i][dateColIndex]} ($e)");
        }
      }
      if (years.isNotEmpty) {
        years.sort();
        detectedMinYear = years.first;
        print("DEBUG: detected min year = $detectedMinYear from column index $dateColIndex");
      } else {
        print("DEBUG: tidak berhasil ekstrak tahun dari kolom tanggal");
      }
    } else {
      print("DEBUG: tidak menemukan kolom tanggal di header");
    }

    // Ambil semua nilai dari kolom terpilih
    List<double> values = [];
    for (int i = 1; i < csvTable.length; i++) {
      try {
        final cell = csvTable[i][colIndex];
        final s = cell.toString().replaceAll(',', ''); // remove thousand separators if any
        final v = double.parse(s);
        values.add(v);
      } catch (e) {
        // skip non-parsable rows but print debug
        print("DEBUG: skip row $i value='${csvTable[i][colIndex]}' ($e)");
      }
    }

    if (values.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tidak ditemukan nilai numerik di kolom terpilih")),
      );
      return;
    }

    // simpan ke csvData dan reset csvLimit ke default 12 atau minimal
    setState(() {
      csvData = values;
      csvLimit = (csvData.length >= 12) ? 12 : csvData.length;
      csvLimitCtrl.text = csvLimit.toString();
      // set tahunCtrl jika detectedMinYear tersedia
      if (detectedMinYear != null) {
        tahunCtrl.text = detectedMinYear.toString();
      }
      hasilCsvForecast.clear();
      hasilCsvNext.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("CSV berhasil dimuat (${csvData.length} baris) - kolom: $selectedColumn")),
    );

    // langsung hitung SES untuk csvLimit terakhir
    hitungSESdariCSV();
  }

  int _parseAndClampCsvLimit() {
    int n = int.tryParse(csvLimitCtrl.text) ?? 12;
    if (n < 1) n = 1;
    if (n > csvData.length) n = csvData.length;
    // update cached and controller (to reflect clamp)
    setState(() {
      csvLimit = n;
      csvLimitCtrl.text = n.toString();
    });
    return n;
  }

  void hitungSESdariCSV() {
    if (csvData.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Belum ada data CSV")),
      );
      return;
    }

    int n = _parseAndClampCsvLimit();
    if (n <= 0) return;

    final data = csvData.sublist(csvData.length - n);
    final startYear = int.tryParse(tahunCtrl.text) ?? 2021;
    final alpha = double.tryParse(alphaCtrl.text) ?? -1.0;

    // Validasi alpha (0 < alpha < 1)
    if (!(alpha > 0 && alpha < 1)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Alpha tidak valid. Masukkan 0 < α < 1.")),
      );
      return;
    }

    final forecasts = singleExponentialSmoothing(data, alpha);

    List<Map<String, dynamic>> f = [];
    for (int i = 0; i < data.length; i++) {
      int year = startYear + (i ~/ 12);
      String month = monthNames[i % 12];
      f.add({
        "month": month,
        "year": year,
        "actual": data[i].toStringAsFixed(2),
        "forecast": forecasts[i].toStringAsFixed(2),
      });
    }

    double nextForecast = forecasts.last;
    List<Map<String, dynamic>> next = [];
    for (int j = 0; j < 12; j++) {
      int year = startYear + ((n + j) ~/ 12);
      String month = monthNames[(n + j) % 12];
      next.add({
        "month": month,
        "year": year,
        "forecast": nextForecast.toStringAsFixed(2),
      });
    }

    setState(() {
      hasilCsvForecast = f;
      hasilCsvNext = next;
    });
  }

  // Manual SES calculation
  void hitungSESmanual() {
    int n = int.tryParse(periodeCtrl.text) ?? 0;
    final alpha = double.tryParse(alphaCtrl.text) ?? -1.0;

    if (n <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Jumlah periode tidak valid")),
      );
      return;
    }

    // Validasi alpha
    if (!(alpha > 0 && alpha < 1)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Alpha tidak valid. Masukkan 0 < α < 1.")),
      );
      return;
    }

    List<double> data = [];
    for (int i = 0; i < n; i++) {
      if (i >= dataCtrls.length) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Data periode belum lengkap")),
        );
        return;
      }
      final txt = dataCtrls[i].text;
      if (txt.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Data periode belum lengkap")),
        );
        return;
      }
      data.add(double.parse(txt));
    }

    final forecasts = singleExponentialSmoothing(data, alpha);
    List<Map<String, dynamic>> f = [];
    for (int i = 0; i < data.length; i++) {
      f.add({
        "periode": i + 1,
        "actual": data[i].toStringAsFixed(2),
        "forecast": forecasts[i].toStringAsFixed(2),
      });
    }
    setState(() {
      hasilManual = f;
    });
  }

  // Helper to build line chart from a result list (expects actual and forecast fields)
  Widget buildLineChartFromResult(List<Map<String, dynamic>> result) {
    if (result.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 300,
      child: LineChart(
        LineChartData(
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(result.length, (i) {
                return FlSpot(i.toDouble(), double.parse(result[i]["actual"]));
              }),
              isCurved: true,
              color: Colors.indigo,
              dotData: FlDotData(show: false),
            ),
            LineChartBarData(
              spots: List.generate(result.length, (i) {
                return FlSpot(i.toDouble(), double.parse(result[i]["forecast"]));
              }),
              isCurved: true,
              color: Colors.red,
              dotData: FlDotData(show: false),
            ),
          ],
        ),
      ),
    );
  }

  // UI
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Single Exponential Smoothing"),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.edit), text: "Manual Input"),
              Tab(icon: Icon(Icons.upload_file), text: "CSV Input"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // TAB 1: Manual Input
            SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          TextField(
                            controller: periodeCtrl,
                            decoration:
                            const InputDecoration(labelText: "Jumlah Periode (n)"),
                            keyboardType: TextInputType.number,
                            onChanged: (_) => generateDataFields(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: tahunCtrl,
                            decoration:
                            const InputDecoration(labelText: "Tahun Awal"),
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: alphaCtrl,
                            decoration:
                            const InputDecoration(labelText: "Alpha (0<α<1)"),
                            keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Text("Data Aktual (Manual)", style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Column(
                    children: List.generate(dataCtrls.length, (i) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: TextField(
                          controller: dataCtrls[i],
                          decoration: InputDecoration(
                            labelText: monthNames[i % 12],
                            filled: true,
                            fillColor: Colors.indigo.shade50,
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: hitungSESmanual,
                      child: const Text("Hitung SES"),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (hasilManual.isNotEmpty) ...[
                    Text("Hasil Peramalan Manual", style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    DataTable(
                      columns: const [
                        DataColumn(label: Text("Periode")),
                        DataColumn(label: Text("Aktual")),
                        DataColumn(label: Text("Forecast")),
                      ],
                      rows: hasilManual.map((row) {
                        return DataRow(cells: [
                          DataCell(Text(row["periode"].toString())),
                          DataCell(Text(row["actual"])),
                          DataCell(Text(row["forecast"])),
                        ]);
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    buildLineChartFromResult(hasilManual.map((r) => {
                      "actual": r["actual"],
                      "forecast": r["forecast"],
                    }).toList()),
                  ],
                ],
              ),
            ),

            // TAB 2: CSV Input (mirip versi sebelumnya; pilih kolom, upload, pilih bulan terakhir via TextField, hasil tabel + grafik)
            SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      DropdownButton<String>(
                        value: selectedColumn,
                        items: const [
                          DropdownMenuItem(value: "AveragePrice", child: Text("AveragePrice")),
                          DropdownMenuItem(value: "Total Volume", child: Text("Total Volume")),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => selectedColumn = val);
                        },
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: uploadCSV,
                        icon: const Icon(Icons.upload_file),
                        label: const Text("Upload CSV"),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          TextField(
                            controller: tahunCtrl,
                            decoration: const InputDecoration(labelText: "Tahun Awal"),
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: alphaCtrl,
                            decoration: const InputDecoration(labelText: "Alpha (0<α<1)"),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Text("Jumlah bulan terakhir:"),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 100,
                                child: TextField(
                                  controller: csvLimitCtrl,
                                  decoration: const InputDecoration(
                                    hintText: "12",
                                    contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                                  ),
                                  keyboardType: TextInputType.number,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: csvData.isEmpty
                                  ? null
                                  : () {
                                hitungSESdariCSV();
                              },
                              child: const Text("Hitung SES dari CSV"),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // RESULTS: tabel + next 12 + grafik (mirip versi sebelumnya)
                  if (hasilCsvForecast.isNotEmpty) ...[
                    Text("Hasil Peramalan CSV", style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    DataTable(
                      columns: const [
                        DataColumn(label: Text("Bulan")),
                        DataColumn(label: Text("Tahun")),
                        DataColumn(label: Text("Aktual")),
                        DataColumn(label: Text("Forecast")),
                      ],
                      rows: hasilCsvForecast.map((row) {
                        return DataRow(cells: [
                          DataCell(Text(row["month"])),
                          DataCell(Text(row["year"].toString())),
                          DataCell(Text(row["actual"])),
                          DataCell(Text(row["forecast"])),
                        ]);
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    Text("Prediksi 12 Bulan Berikutnya", style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    DataTable(
                      columns: const [
                        DataColumn(label: Text("Bulan")),
                        DataColumn(label: Text("Tahun")),
                        DataColumn(label: Text("Forecast")),
                      ],
                      rows: hasilCsvNext.map((row) {
                        return DataRow(cells: [
                          DataCell(Text(row["month"])),
                          DataCell(Text(row["year"].toString())),
                          DataCell(Text(row["forecast"])),
                        ]);
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    buildLineChartFromResult(hasilCsvForecast),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fungsi Single Exponential Smoothing
List<double> singleExponentialSmoothing(List<double> data, double alpha) {
  if (data.isEmpty) return [];
  List<double> forecasts = [];
  double fPrev = data[0];
  forecasts.add(fPrev);

  for (int t = 1; t < data.length; t++) {
    double fNext = alpha * data[t - 1] + (1 - alpha) * fPrev;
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
