import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'chamcong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'model/config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cameras = await availableCameras();
  WakelockPlus.enable();
  await Config.loadBaseUrl();

  runApp(MyApp(cameras: cameras));
}

class MyApp extends StatefulWidget {
  final List<CameraDescription> cameras;
  const MyApp({super.key, required this.cameras});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late List<CameraDescription> _cameras;

  @override
  void initState() {
    super.initState();
    _cameras = widget.cameras;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Face App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF5F6FA),
      ),
      home: FaceDetectPage(cameras: _cameras),
    );
  }
}
