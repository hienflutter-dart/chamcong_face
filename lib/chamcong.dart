import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:luyencode/setting_button.dart';

import 'model/config.dart';

class FaceDetectPage extends StatefulWidget {
  final List<CameraDescription>? cameras;

  const FaceDetectPage({Key? key, this.cameras}) : super(key: key);

  @override
  State<FaceDetectPage> createState() => _FaceDetectPageState();
}

class _FaceDetectPageState extends State<FaceDetectPage> {
  late CameraController _cameraController;
  late FaceDetector _faceDetector;
  bool _isCameraInitialized = false;
  bool _isDetecting = false;
  bool _hasCaptured = false;

  final FlutterTts _tts = FlutterTts();
  String _statusText = "Giữ khuôn mặt trong khung để chấm công";

  @override
  void initState() {
    super.initState();
    _initializeCamera();
    _tts.setLanguage("vi-VN");
    _tts.setSpeechRate(0.45);
    _tts.setPitch(1.0);
    _tts.setVolume(4.0);
  }

  /// 🔧 Hiển thị snackbar
  void _snack(String msg, {Color color = Colors.green}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        backgroundColor: color,
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 100, left: 16, right: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 6,
      ),
    );
  }

  /// 🚀 Khởi tạo camera & face detector
  Future<void> _initializeCamera() async {
    final cameras = widget.cameras ?? await availableCameras();
    final camera = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _cameraController = CameraController(
      camera,
      ResolutionPreset.low,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    await _cameraController.initialize();

    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.accurate,
        enableContours: true,
        enableClassification: true,
      ),
    );

    await _cameraController.startImageStream(_processCameraImage);

    setState(() {
      _isCameraInitialized = true;
    });

    _snack("📷 Camera đã sẵn sàng", color: Colors.blue);
  }

  /// 🛑 Tắt camera stream (dùng trước khi đi trang khác)
  // Dừng camera stream
  Future<void> stopCameraStream() async {
    if (_cameraController.value.isStreamingImages) {
      await _cameraController.stopImageStream();
    }
  }

// Bật lại camera stream
  Future<void> startCameraStream() async {
    if (!_cameraController.value.isStreamingImages) {
      await _cameraController.startImageStream(_processCameraImage);
      setState(() {}); // cập nhật lại UI
    }
  }


  /// 🧠 Xử lý ảnh từ camera
  Future<void> _processCameraImage(CameraImage image) async {
    if (_isDetecting) return;
    _isDetecting = true;

    try {
      final nv21Bytes = _convertYUV420ToNV21(image);

      final inputImage = InputImage.fromBytes(
        bytes: nv21Bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: InputImageRotation.rotation270deg,
          format: InputImageFormat.nv21,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );

      final faces = await _faceDetector.processImage(inputImage);

      if (faces.isNotEmpty) {
        if (!_hasCaptured) {
          setState(() {
            _statusText = "🔍 Đang nhận diện khuôn mặt...";
          });
          _hasCaptured = true;
          await _captureAndSend();
        }
      } else {
        if (_statusText != "Giữ khuôn mặt trong khung để chấm công") {
          setState(() {
            _statusText = "Giữ khuôn mặt trong khung để chấm công";
          });
        }
      }
    } catch (e) {
      debugPrint('❌ Lỗi phát hiện khuôn mặt: $e');
      _snack("Lỗi phát hiện khuôn mặt", color: Colors.red);
    } finally {
      _isDetecting = false;
    }
  }

  /// 🔧 Chuyển YUV420 → NV21
  Uint8List _convertYUV420ToNV21(CameraImage image) {
    final int width = image.width;
    final int height = image.height;
    final int ySize = width * height;
    final int uvSize = width * height ~/ 2;
    final Uint8List nv21 = Uint8List(ySize + uvSize);

    nv21.setRange(0, ySize, image.planes[0].bytes);

    final Plane uPlane = image.planes[1];
    final Plane vPlane = image.planes[2];
    int uvIndex = ySize;
    for (int y = 0; y < height ~/ 2; y++) {
      for (int x = 0; x < width ~/ 2; x++) {
        final int vIndex = y * vPlane.bytesPerRow + x * (vPlane.bytesPerPixel ?? 1);
        final int uIndex = y * uPlane.bytesPerRow + x * (uPlane.bytesPerPixel ?? 1);
        nv21[uvIndex++] = vPlane.bytes[vIndex];
        nv21[uvIndex++] = uPlane.bytes[uIndex];
      }
    }
    return nv21;
  }

  /// 📤 Gửi ảnh lên server & đọc kết quả
  Future<void> _captureAndSend() async {
    final String serverUrl = '${Config.baseUrl}/khuonmat/recognize';

    try {
      await _cameraController.stopImageStream();
      final XFile file = await _cameraController.takePicture();
      final bytes = await File(file.path).readAsBytes();
      final base64Img = base64Encode(bytes);

      final response = await http.post(
        Uri.parse(serverUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'image': 'data:image/jpeg;base64,$base64Img'}),
      );

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        if (body['success'] == true) {
          String name = body['ho_ten'] ?? "bạn";
          String message = "$name chấm công thành công.";
          Color messageColor = Colors.green;

          // 🕒 Xét giờ đến muộn / về sớm
          final now = DateTime.now();
          final hour = now.hour;
          final minute = now.minute;

          if (hour > 6 || (hour == 6 && minute > 30)) {
            if (hour < 12) {
              message = "$name đã đến muộn.";
              messageColor = Colors.orange;
            }
          }
          if (hour < 16 || (hour == 16 && minute < 30)) {
            if (hour >= 12) {
              message = "$name ra về sớm.";
              messageColor = Colors.orange;
            }
          }

          _snack('✅ $message', color: messageColor);
          await _tts.stop();
          await _tts.speak(message);
        } else {
          String msg = "Giữ khuôn mặt trong khung để chấm công";
          _snack('⚠️ $msg', color: Colors.orange);
          await _tts.stop();
          await _tts.speak("Yêu cầu $msg");
        }
      } else {
        _snack('🚨 Lỗi server: ${response.statusCode}', color: Colors.red);
      }
    } catch (e) {
      _snack('❌ Lỗi gửi ảnh: $e', color: Colors.red);
    } finally {
      _hasCaptured = false;
      await _cameraController.startImageStream(_processCameraImage);
    }
  }

  @override
  void dispose() {
    try {
      _cameraController.stopImageStream();
    } catch (_) {}
    _cameraController.dispose();
    _faceDetector.close();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhận diện khuôn mặt'),
        actions: [
          SettingsButton(
            cameras: widget.cameras,
            onBeforeNavigate: stopCameraStream,
            onAfterNavigate: startCameraStream,
              cameraController: _cameraController,
          ),
        ],
      ),
      body: _isCameraInitialized
          ? Stack(
        children: [
          CameraPreview(_cameraController),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.all(12),
              color: Colors.black54,
              child: Text(
                _statusText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      )
          : const Center(child: CircularProgressIndicator()),
    );
  }
}
