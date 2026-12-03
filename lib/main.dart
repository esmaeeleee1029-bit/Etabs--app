import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

void main() => runApp(const StructProApp());

class StructProApp extends StatelessWidget {
  const StructProApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'STRUCT-PRO 3D',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        primaryColor: Colors.cyanAccent,
      ),
      home: const EngineeringWorkspace(),
    );
  }
}

class EngineeringWorkspace extends StatefulWidget {
  const EngineeringWorkspace({super.key});
  @override
  State<EngineeringWorkspace> createState() => _EngineeringWorkspaceState();
}

class _EngineeringWorkspaceState extends State<EngineeringWorkspace> {
  // العقد الإحداثية (Nodes)
  List<Map<String, dynamic>> nodes = [
    {"id": 1, "x": 0.0, "y": 0.0, "z": 0.0, "support": "Fixed"},
    {"id": 2, "x": 0.0, "y": 3.5, "z": 0.0, "support": "Free"},
    {"id": 3, "x": 5.0, "y": 3.5, "z": 0.0, "support": "Free"},
    {"id": 4, "x": 5.0, "y": 0.0, "z": 0.0, "support": "Fixed"},
  ];

  // العناصر الإنشائية (Elements)
  List<Map<String, dynamic>> elements = [
    {"id": 1, "n1": 1, "n2": 2, "b": 300.0, "h": 300.0},
    {"id": 2, "n1": 2, "n2": 3, "b": 250.0, "h": 500.0},
    {"id": 3, "n1": 4, "n2": 3, "b": 300.0, "h": 300.0},
  ];

  double angleY = 0.35;
  double appliedLoadkN = 35.0;
  String selectedCode = "ACI 318-19";
  String status = "جاهز - اسحب لتدوير المنشأ 3D";
  
  // نتائج التحليل والتصميم
  double maxMoment = 0.0;
  double maxDeflectionMm = 0.0;
  double reqAsMm2 = 0.0;
  String rebarDetail = "-";
  double concreteVol = 0.0;
  double steelWeightKg = 0.0;

  @override
  void initState() {
    super.initState();
    _runOfflineAnalysisAndDesign();
  }

  // محرك التحليل والتصميم المحلي بدون إنترنت
  void _runOfflineAnalysisAndDesign() {
    setState(() {
      // حساب أقصى بحر (Span)
      double span = 5.0;
      for (var el in elements) {
        var n1 = nodes.firstWhere((n) => n["id"] == el["n1"]);
        var n2 = nodes.firstWhere((n) => n["id"] == el["n2"]);
        double dx = (n2["x"] - n1["x"]).abs();
        if (dx > 0) span = dx;
      }

      // 1. التحليل الإنشائي (عزم الانحناء والترخيم)
      double factor = selectedCode == "ACI 318-19" ? 1.4 : 1.5;
      double wu = appliedLoadkN * factor;
      maxMoment = (wu * span * span) / 10.0; // عزم إطار مستمر
      maxDeflectionMm = (5 * appliedLoadkN * math.pow(span * 1000, 4)) / (384 * 25000 * 2.6e9);

      // 2. التصميم الخرساني (b=250mm, h=500mm, d=450mm, fc=25MPa, fy=420MPa)
      double d = 450.0;
      double fy = 420.0;
      double phi = selectedCode == "ACI 318-19" ? 0.90 : 0.87;
      reqAsMm2 = (maxMoment * 1e6) / (phi * fy * 0.9 * d);
      double minAs = 0.0033 * 250.0 * d;
      if (reqAsMm2 < minAs) reqAsMm2 = minAs;

      // 3. تفريد حديد التسليح (اختيار القطر والعدد)
      int dia = 16;
      double barArea = math.pi * math.pow(dia / 2.0, 2);
      int count = (reqAsMm2 / barArea).ceil();
      if (count < 2) count = 2;
      rebarDetail = "$count Φ $dia mm";

      // 4. حصر الكميات
      concreteVol = span * 0.25 * 0.50;
      steelWeightKg = ((dia * dia) / 162.0) * span * count;
      status = "اكتمل التحليل والتصميم ($selectedCode) ✓";
    });
  }

  // إضافة عقدة جديدة
  void _addNodeDialog() {
    final xC = TextEditingController();
    final yC = TextEditingController();
    final zC = TextEditingController(text: "0.0");
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("إضافة عقدة إحداثية"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: xC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: "إحداثي X (متر)")),
            TextField(controller: yC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: "الارتفاع Y (متر)")),
            TextField(controller: zC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: "العمق Z (متر)")),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              setState(() {
                nodes.add({
                  "id": nodes.length + 1,
                  "x": double.tryParse(xC.text) ?? 0.0,
                  "y": double.tryParse(yC.text) ?? 0.0,
                  "z": double.tryParse(zC.text) ?? 0.0,
                  "support": (double.tryParse(yC.text) ?? 0.0) == 0 ? "Fixed" : "Free",
                });
              });
              Navigator.pop(ctx);
            },
            child: const Text("إضافة"),
          )
        ],
      ),
    );
  }

  // تصدير المذكرة الحسابية PDF
  Future<void> _exportPdf() async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.Page(
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text("STRUCT-PRO 3D - DESIGN REPORT", style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.Divider(),
            pw.Text("Design Code: $selectedCode"),
            pw.Text("Applied Load: $appliedLoadkN kN/m"),
            pw.SizedBox(height: 10),
            pw.Text("Max Design Moment (Mu): ${maxMoment.toStringAsFixed(2)} kN.m"),
            pw.Text("Required Steel Area (As): ${reqAsMm2.toStringAsFixed(0)} mm2"),
            pw.Text("Rebar Detailing: $rebarDetail"),
            pw.Text("Concrete Volume: ${concreteVol.toStringAsFixed(2)} m3 | Steel Weight: ${steelWeightKg.toStringAsFixed(1)} kg"),
          ],
        ),
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("STRUCT-PRO 3D", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        actions: [
          DropdownButton<String>(
            value: selectedCode,
            underline: const SizedBox(),
            items: ["ACI 318-19", "BS 8110"].map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
            onChanged: (v) {
              selectedCode = v!;
              _runOfflineAnalysisAndDesign();
            },
          ),
          IconButton(icon: const Icon(Icons.picture_as_pdf, color: Colors.orangeAccent), onPressed: _exportPdf),
          IconButton(icon: const Icon(Icons.play_arrow, color: Colors.greenAccent, size: 30), onPressed: _runOfflineAnalysisAndDesign),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(6),
            color: Colors.blueGrey.shade900,
            child: Text(status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.cyanAccent, fontSize: 12)),
          ),
          // شريط التحكم بالأحمال
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Text("الحمل الموزع:", style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: appliedLoadkN,
                    min: 10,
                    max: 150,
                    activeColor: Colors.cyanAccent,
                    onChanged: (val) {
                      appliedLoadkN = val;
                      _runOfflineAnalysisAndDesign();
                    },
                  ),
                ),
                Text("${appliedLoadkN.toInt()} kN/m", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.amber)),
              ],
            ),
          ),
          // منطقة العرض ثلاثي الأبعاد
          Expanded(
            child: GestureDetector(
              onHorizontalUpdate: (d) => setState(() => angleY += d.delta.dx * 0.01),
              child: CustomPaint(
                painter: _Model3DPainter(nodes: nodes, elements: elements, angleY: angleY),
                child: Container(width: double.infinity),
              ),
            ),
          ),
          // لوحة النتائج الهندسية وحصر الكميات
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Color(0xFF161B22),
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _statBox("العزم الأقصى", "${maxMoment.toStringAsFixed(1)} kN.m", Colors.cyanAccent),
                    _statBox("التسليح المطلوب", "${reqAsMm2.toInt()} mm²", Colors.amberAccent),
                    _statBox("تفريد الحديد", rebarDetail, Colors.greenAccent),
                  ],
                ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Text("الخرسانة: ${concreteVol.toStringAsFixed(2)} m³", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    Text("الحديد: ${steelWeightKg.toStringAsFixed(1)} kg", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    Text("الترخيم: ${maxDeflectionMm.toStringAsFixed(2)} mm", style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.small(
        backgroundColor: Colors.cyanAccent,
        onPressed: _addNodeDialog,
        
