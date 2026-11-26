// lib/pages/result_page.dart

import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';

import '../models/history_record.dart';
import 'home_page.dart';

/// Copies a temp image into a persistent folder under
/// ApplicationDocumentsDirectory/images and returns its new path.
Future<String> saveImagePermanently(File tempImage) async {
  final appDocDir = await getApplicationDocumentsDirectory();
  final imagesDir = Directory('${appDocDir.path}/images');
  if (!await imagesDir.exists()) {
    await imagesDir.create(recursive: true);
  }
  final segments = tempImage.uri.pathSegments;
  final fileName =
      segments.isNotEmpty
          ? segments.last
          : 'img_${DateTime.now().millisecondsSinceEpoch}.png';
  final savedPath = '${imagesDir.path}/$fileName';
  final newImage = await tempImage.copy(savedPath);
  return newImage.path;
}

class ResultPage extends StatefulWidget {
  final File segmentedFile;
  final double moisture;
  final bool usedSegmentation;

  const ResultPage({
    required this.segmentedFile,
    required this.moisture,
    required this.usedSegmentation,
    super.key,
  });

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _needleAnimation;
  static const double maxValue = 30.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    final gaugeValue = widget.moisture.clamp(0.0, maxValue);
    final target = gaugeValue / maxValue;
    _needleAnimation = Tween<double>(
      begin: 0,
      end: target,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));

    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const basePrice = 9500.0;
    final shrink = ((widget.moisture - 12).clamp(0.0, double.infinity)) * 0.015;
    final estPrice = basePrice * (1 - shrink);

    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/bg.jpg'),
          fit: BoxFit.cover,
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Moisture Meter'),
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
        body: Align(
          alignment: const Alignment(0, -0.8),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Display the segmented crop
                Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 8,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.file(
                      widget.segmentedFile,
                      width: double.infinity,
                      height: 180,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),

                // Gauge, moisture, and price
                Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white70,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 12,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Chip(
                        avatar: Icon(
                          widget.usedSegmentation
                              ? Icons.check_circle
                              : Icons.error_outline,
                          color:
                              widget.usedSegmentation
                                  ? Colors.teal
                                  : Colors.orange,
                        ),
                        label: Text(
                          widget.usedSegmentation
                              ? 'Rice isolated on device'
                              : 'Rice detection unavailable',
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _needleAnimation,
                        builder:
                            (_, __) => CustomPaint(
                              size: const Size(300, 160),
                              painter: _GradientGaugePainter(
                                _needleAnimation.value,
                              ),
                            ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        '${widget.moisture.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.bold,
                          foreground:
                              Paint()
                                ..shader = const LinearGradient(
                                  colors: [Colors.teal, Colors.green],
                                ).createShader(
                                  const Rect.fromLTWH(0, 0, 200, 0),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Price: ${estPrice.toStringAsFixed(0)} ฿/ton',
                        style: const TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w500,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () async {
                            final persistentPath = await saveImagePermanently(
                              File(widget.segmentedFile.path),
                            );

                            final box = Hive.box<HistoryRecord>('historyBox');
                            await box.add(
                              HistoryRecord(
                                imagePath: persistentPath,
                                moisture: widget.moisture,
                                timestamp: DateTime.now(),
                              ),
                            );

                            if (!context.mounted) return;
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(
                                builder: (_) => const HomePage(),
                              ),
                              (route) => false,
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal.shade700,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            elevation: 4,
                          ),
                          child: const Text(
                            'Done',
                            style: TextStyle(fontSize: 18, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom painter for the gradient gauge with needle animation.
class _GradientGaugePainter extends CustomPainter {
  final double t; // normalized [0,1] needle position

  _GradientGaugePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height;
    final r = size.width / 2;
    const start = pi, sweep = pi;

    final glowPaint =
        Paint()
          ..shader = RadialGradient(
            colors: [Colors.teal.withValues(alpha: 0.3), Colors.transparent],
            radius: 0.8,
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      0,
      -pi,
      true,
      glowPaint,
    );

    final gaugePaint =
        Paint()
          ..shader = SweepGradient(
            startAngle: start,
            endAngle: start + sweep,
            tileMode: TileMode.clamp,
            colors: [
              Colors.red.shade700,
              Colors.yellow.shade600,
              Colors.green.shade500,
              Colors.yellow.shade600,
              Colors.red.shade700,
            ],
            stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r))
          ..strokeWidth = 16
          ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      start,
      sweep,
      false,
      gaugePaint,
    );

    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i <= 6; i++) {
      final ang = start + (i / 6) * sweep;
      final inner = Offset(cx + (r - 16) * cos(ang), cy + (r - 16) * sin(ang));
      final outer = Offset(cx + (r + 4) * cos(ang), cy + (r + 4) * sin(ang));
      canvas.drawLine(
        inner,
        outer,
        Paint()
          ..strokeWidth = 2
          ..color = Colors.black54,
      );
      if (i % 2 == 0) {
        final lbl = '${i * 5}%';
        tp.text = TextSpan(text: lbl, style: const TextStyle(fontSize: 12));
        tp.layout();
        final lx = cx + (r + 20) * cos(ang) - tp.width / 2;
        final ly = cy + (r + 20) * sin(ang) - tp.height / 2;
        tp.paint(canvas, Offset(lx, ly));
      }
    }

    final needleAng = start + t * sweep;
    canvas.drawLine(
      Offset(cx, cy),
      Offset(cx + (r - 28) * cos(needleAng), cy + (r - 28) * sin(needleAng)),
      Paint()
        ..color = Colors.redAccent
        ..strokeWidth = 4,
    );
    canvas.drawCircle(Offset(cx, cy), 8, Paint()..color = Colors.redAccent);
  }

  @override
  bool shouldRepaint(covariant _GradientGaugePainter old) => old.t != t;
}
