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

class _FaceDetectPageState extends State<FaceDetectPage>
    with WidgetsBindingObserver {
  late CameraController _cameraController;
  late FaceDetector _faceDetector;
  bool _isCameraInitialized = false;
  bool _isDetecting = false;
  bool _hasCaptured = false;
  DateTime? _lastCaptureTime;

  final FlutterTts _tts = FlutterTts();
  String _statusText = "Giữ khuôn mặt trong khung để chấm công";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();

    _tts.setLanguage("vi-VN");
    _tts.setSpeechRate(0.45);
    _tts.setPitch(1.0);
    _tts.setVolume(1.0);
  }

  /// 🧩 Lifecycle
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (!_isCameraInitialized) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (_cameraController.value.isStreamingImages) {
        await _cameraController.stopImageStream();
        debugPrint("🛑 Camera stream paused");
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_cameraController.value.isInitialized) {
        await _initializeCamera();
      } else if (!_cameraController.value.isStreamingImages) {
        await _cameraController.startImageStream(_processCameraImage);
        debugPrint("🔁 Camera stream resumed");
      }
    }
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

    debugPrint("📷 Camera đã sẵn sàng");
  }

  /// 🛑 Dừng camera stream
  Future<void> stopCameraStream() async {
    if (_cameraController.value.isStreamingImages) {
      await _cameraController.stopImageStream();
      debugPrint("🛑 Camera stream stopped");
    }
  }

  /// ▶️ Bật lại camera stream
  Future<void> startCameraStream() async {
    if (!_cameraController.value.isStreamingImages) {
      await _cameraController.startImageStream(_processCameraImage);
      debugPrint("▶️ Camera stream started");
    }
  }

  /// 🧠 Xử lý ảnh từ camera
  Future<void> _processCameraImage(CameraImage image) async {
    if (_isDetecting || !_isCameraInitialized) return;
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

      if (faces.isNotEmpty && !_hasCaptured) {
        _hasCaptured = true;
        setState(() => _statusText = "🔍 Đang nhận diện khuôn mặt...");
        await _captureAndSend();
      } else if (faces.isEmpty &&
          _statusText != "Giữ khuôn mặt trong khung để chấm công") {
        setState(() {
          _statusText = "Giữ khuôn mặt trong khung để chấm công";
        });
      }
    } catch (e) {
      debugPrint('❌ Lỗi phát hiện khuôn mặt: $e');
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
        final int vIndex =
            y * vPlane.bytesPerRow + x * (vPlane.bytesPerPixel ?? 1);
        final int uIndex =
            y * uPlane.bytesPerRow + x * (uPlane.bytesPerPixel ?? 1);
        nv21[uvIndex++] = vPlane.bytes[vIndex];
        nv21[uvIndex++] = uPlane.bytes[uIndex];
      }
    }
    return nv21;
  }

  /// 📤 Gửi ảnh lên server
  Future<void> _captureAndSend() async {
    final now = DateTime.now();
    if (_lastCaptureTime != null &&
        now.difference(_lastCaptureTime!).inSeconds < 5) return;
    _lastCaptureTime = now;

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
          String status = body['status'] ?? "";
          String message = "";
          Color color = Colors.green;

          switch (status) {
            case "vao_thanhcong":
              message = "$name đã chấm công vào thành công.";
              color = Colors.green;
              break;

            case "vao_muon":
              message = "$name đã đến muộn.";
              color = Colors.orange;
              break;

            case "ra_thanhcong":
              message = "$name đã chấm công ra thành công.";
              color = Colors.green;
              break;

            case "ra_som":
              message = "$name đã ra về sớm.";
              color = Colors.orange;
              break;

            case "khong_khop":
              message = "Không nhận diện được khuôn mặt trong hệ thống.";
              color = Colors.red;
              break;

            default:
              message = "Chấm công thành công cho $name.";
              color = Colors.green;
          }

          _showSnack(message, color: color);
          await _tts.speak(message);
        } else {
          _showSnack('⚠️ Giữ khuôn mặt trong khung để chấm công',
              color: Colors.orange);
          await _tts.speak("Giữ khuôn mặt trong khung để chấm công");
        }
      } else {
        _showSnack('🚨 Lỗi server: ${response.statusCode}', color: Colors.red);
      }
    } catch (e) {
      _showSnack('❌ Lỗi gửi ảnh: $e', color: Colors.red);
    } finally {
      _isDetecting = false;

      // ⏳ Cho phép nhận diện lại sau 5 giây
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted) {
          _hasCaptured = false;
          setState(() {
            _statusText = "Giữ khuôn mặt trong khung để chấm công";
          });
        }
      });

      // 🔁 Đảm bảo stream được bật lại
      if (!_cameraController.value.isStreamingImages) {
        await _cameraController.startImageStream(_processCameraImage);
        debugPrint("▶️ Restarted image stream sau khi chấm công");
      }
    }
  }


  /// 🧩 Snack thông báo
  void _showSnack(String msg, {Color color = Colors.green}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating, // 🟢 Nổi lên trên, không dính đáy
        margin: const EdgeInsets.only(bottom: 80, left: 16, right: 16), // cách đáy
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), // 🟢 Bo tròn góc
        ),
        backgroundColor: color,
        elevation: 6, // 🟢 Đổ bóng nhẹ
        content: Row(
          children: [
            const Icon(Icons.info_outline, color: Colors.white, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }


  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
        centerTitle: true,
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
