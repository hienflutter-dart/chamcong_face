import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:http/http.dart' as http;

import 'model/config.dart';
import 'model/nhanvienmodel.dart';

class FaceRegisterPage extends StatefulWidget {
  final CameraController cameraController; // ✅ dùng chung camera từ cha

  const FaceRegisterPage({super.key, required this.cameraController});

  @override
  State<FaceRegisterPage> createState() => _FaceRegisterPageState();
}

class _FaceRegisterPageState extends State<FaceRegisterPage> {
  late FaceDetector _faceDetector;
  bool _isDetecting = false;
  bool _faceFound = false;
  bool _isProcessing = false;
  String? _lastSnackMessage;
  DateTime? _lastSnackTime;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _idCtrl = TextEditingController();

  List<NhanVien> _nhanVienList = [];
  NhanVien? _selectedNhanVien;

  List<Face> _faces = [];

  @override
  void initState() {
    super.initState();

    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.accurate,
        enableContours: true,
        enableClassification: true,
      ),
    );

    _startImageStream();
    _fetchNhanVienList();
  }

  /// Bắt đầu stream từ camera cha
  void _startImageStream() {
    widget.cameraController.startImageStream(_processCameraImage);
  }

  /// Dừng stream khi cần
  Future<void> _stopImageStream() async {
    if (widget.cameraController.value.isStreamingImages) {
      await widget.cameraController.stopImageStream();
    }
  }

  Future<void> _fetchNhanVienList() async {
    try {
      final response = await http.get(Uri.parse('${Config.baseUrl}/nhanvien'));
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _nhanVienList = data.map((e) => NhanVien.fromJson(e)).toList();
        });
      } else {
        _showSnack('Lỗi tải danh sách nhân viên: ${response.statusCode}', color: Colors.red);
      }
    } catch (e) {
      _showSnack('Lỗi kết nối: $e', color: Colors.red);
    }
  }

  /// Xử lý ảnh từ camera
  Future<void> _processCameraImage(CameraImage image) async {
    if (_isDetecting) return;
    _isDetecting = true;

    try {
      final bytes = _convertYUV420ToNV21(image);
      final inputImage = InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: InputImageRotation.rotation270deg,
          format: InputImageFormat.nv21,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );

      final faces = await _faceDetector.processImage(inputImage);
      final hasFace = faces.isNotEmpty;

      final bool prevFaceFound = _faceFound;

      if (mounted) {
        setState(() {
          _faces = faces;
          _faceFound = hasFace;
        });
      }

      if (hasFace != prevFaceFound) {
        _showSnack(
          hasFace ? '✅ Khuôn mặt đã được phát hiện' : '⚠️ Không phát hiện khuôn mặt',
          color: hasFace ? Colors.green : Colors.orange,
        );
      }
    } catch (e) {
      debugPrint('❌ Lỗi face detection: $e');
    } finally {
      _isDetecting = false;
    }
  }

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

  /// Chụp & gửi ảnh lên server
  Future<void> _captureAndSend() async {
    if (_isProcessing) return;
    if (_selectedNhanVien == null) {
      _showSnack('Vui lòng chọn nhân viên');
      return;
    }
    if (!_faceFound) {
      _showSnack('⚠️ Không phát hiện khuôn mặt');
      return;
    }

    _isProcessing = true;
    await _stopImageStream();

    try {
      final XFile file = await widget.cameraController.takePicture();
      final bytes = await File(file.path).readAsBytes();
      final base64Image = 'data:image/jpeg;base64,${base64Encode(bytes)}';

      final uri = Uri.parse('${Config.baseUrl}/khuonmat/register');
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': _selectedNhanVien!.hoTen,
          'id_nv': _selectedNhanVien!.idNv.toString(),
          'image': base64Image,
        }),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final msg = data['message'] ?? 'Thành công';
        _showSnack('✅ $msg');
      } else {
        _showSnack('❌ Lỗi server: ${res.statusCode}');
      }
    } catch (e) {
      _showSnack('⚠️ Lỗi kết nối: $e');
    } finally {
      _isProcessing = false;
      _startImageStream();
    }
  }



  void _showSnack(String msg, {Color color = Colors.green}) {
    if (!mounted) return;

    // 🧠 Chống spam: bỏ qua nếu cùng nội dung trong vòng 1.5 giây
    final now = DateTime.now();
    if (_lastSnackMessage == msg &&
        _lastSnackTime != null &&
        now.difference(_lastSnackTime!).inMilliseconds < 1500) {
      return;
    }

    _lastSnackMessage = msg;
    _lastSnackTime = now;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 20, left: 12, right: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        content: Text(
          msg,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }


  @override
  void dispose() {
    _stopImageStream();
    _faceDetector.close();
    super.dispose(); // ✅ Không dispose cameraController
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Đăng ký khuôn mặt')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Camera Preview
            SizedBox(
              height: 400,
              child: Stack(
                children: [
                  CameraPreview(widget.cameraController),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: FacePainter(
                        faces: _faces,
                        imageSize: Size(
                          widget.cameraController.value.previewSize!.height,
                          widget.cameraController.value.previewSize!.width,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Chọn nhân viên
            DropdownButtonFormField<NhanVien>(
              isExpanded: true,
              value: _selectedNhanVien,
              items: _nhanVienList.map((nv) {
                return DropdownMenuItem(
                  value: nv,
                  child: Text('${nv.hoTen} (ID: ${nv.idNv})'),
                );
              }).toList(),
              onChanged: (v) => setState(() => _selectedNhanVien = v),
              decoration: InputDecoration(
                labelText: 'Chọn nhân viên',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 20),

            // Chụp & Gửi
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isProcessing ? null : _captureAndSend,
                child: _isProcessing
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('📸 Chụp & Gửi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FacePainter extends CustomPainter {
  final List<Face> faces;
  final Size imageSize;

  FacePainter({required this.faces, required this.imageSize});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.greenAccent
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    for (final face in faces) {
      final rect = Rect.fromLTRB(
        face.boundingBox.left * size.width / imageSize.width,
        face.boundingBox.top * size.height / imageSize.height,
        face.boundingBox.right * size.width / imageSize.width,
        face.boundingBox.bottom * size.height / imageSize.height,
      );
      canvas.drawRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant FacePainter oldDelegate) {
    return oldDelegate.faces != faces;
  }
}
