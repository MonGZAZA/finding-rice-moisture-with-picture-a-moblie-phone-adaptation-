// lib/pages/realtime.dart

import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/vision_service.dart';
import '../services/segmentation_service.dart';

class RealTimePage extends StatefulWidget {
  const RealTimePage({super.key});

  @override
  State<RealTimePage> createState() => _RealTimePageState();
}

class _RealTimePageState extends State<RealTimePage> {
  CameraController? _controller;
  bool _isCameraInitialized = false;
  Timer? _timer;
  bool _isProcessing = false;
  bool _flashOn = false;

  double? _moisture;
  double? _price;
  String? _measurementError;

  static const double _basePrice = 9500.0;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty || !mounted) {
      return;
    }

    final cam = cameras.first;
    final controller = CameraController(
      cam,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) {
        return;
      }
      setState(() {
        _isCameraInitialized = true;
      });
      _timer = Timer.periodic(const Duration(milliseconds: 1000), (_) {
        _captureAndAnalyze();
      });
    } catch (_) {
      // Camera initialization failure handled by keeping spinner or exiting.
    }
  }

  Future<void> _captureAndAnalyze() async {
    if (!_isCameraInitialized ||
        _controller == null ||
        _isProcessing ||
        SegmentationService().isProcessing ||
        !_controller!.value.isInitialized) {
      return;
    }

    _isProcessing = true;
    File? tempFile;

    try {
      final XFile file = await _controller!.takePicture();
      tempFile = File(file.path);

      final result = await VisionService.analyzeWithSegmentation(
        tempFile,
        saveSegmentedPreview: false,
      );
      final double moisture = result.moisture;
      final double shrink =
          ((moisture - 12).clamp(0.0, double.infinity)) * 0.015;
      final double estPrice = _basePrice * (1 - shrink);

      if (!mounted) {
        return;
      }
      setState(() {
        _moisture = moisture;
        _price = estPrice;
        _measurementError = null;
      });
    } catch (error) {
      debugPrint('[Live] Measurement failed: $error');
      if (mounted) {
        setState(() {
          _moisture = null;
          _price = null;
          _measurementError =
              error is SegmentationException
                  ? error.message
                  : 'Unable to measure this frame. Adjust the camera and try again.';
        });
      }
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
      _isProcessing = false;
    }
  }

  Future<void> _toggleFlash() async {
    if (!_isCameraInitialized || _controller == null) {
      return;
    }
    _flashOn = !_flashOn;
    await _controller!.setFlashMode(_flashOn ? FlashMode.torch : FlashMode.off);
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isCameraInitialized || _controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final camCtrl = _controller!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Real-Time Moisture Meter'),
        actions: [
          IconButton(
            icon: Icon(_flashOn ? Icons.flash_on : Icons.flash_off),
            onPressed: _toggleFlash,
          ),
        ],
      ),
      body: Stack(
        children: [
          CameraPreview(camCtrl),
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _measurementError ??
                      (_moisture == null
                          ? 'Detecting rice…'
                          : 'Rice isolated on device'),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 24,
            left: 24,
            right: 24,
            child: Card(
              color: Colors.white70,
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 24,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.opacity, size: 32, color: Colors.teal),
                        const SizedBox(height: 8),
                        Text(
                          _moisture != null
                              ? '${_moisture!.toStringAsFixed(1)} %'
                              : 'Measuring…',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.attach_money,
                          size: 32,
                          color: Colors.green,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _price != null
                              ? '${_price!.toStringAsFixed(0)} ฿/ton'
                              : '--',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
