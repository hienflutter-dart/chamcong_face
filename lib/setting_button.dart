import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:camera/camera.dart';
import '../dangky.dart';
import 'main.dart';
import 'model/config.dart';

class SettingsButton extends StatelessWidget {
  final List<CameraDescription>? cameras;
  final CameraController? cameraController;
  final Future<void> Function()? onBeforeNavigate;
  final Future<void> Function()? onAfterNavigate;

  const SettingsButton({
    super.key,
    this.cameras,
    this.cameraController,
    this.onBeforeNavigate,
    this.onAfterNavigate,
  });

  Future<void> _askForPassword(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final controller = TextEditingController();
    final adminPassword = prefs.getString('admin_password') ?? "admin123";
    bool accessGranted = false;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🔐 Nhập mật khẩu quản trị'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Mật khẩu',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim() == adminPassword) {
                accessGranted = true;
                Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('❌ Mật khẩu sai')),
                );
              }
            },
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );

    if (accessGranted && context.mounted) {
      _openSettingsMenu(context);
    }
  }

  void _openSettingsMenu(BuildContext context) {
    final rootContext = context; // ✅ lưu context gốc
    showModalBottomSheet(
      context: rootContext,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_alt_1, color: Colors.teal),
              title: const Text('Đăng ký khuôn mặt mới'),
              onTap: () async {
                Navigator.pop(sheetContext); // chỉ đóng bottom sheet

                if (onBeforeNavigate != null) await onBeforeNavigate!();

                await Future.delayed(const Duration(milliseconds: 200)); // ⏳ chờ context an toàn

                if (cameraController != null && rootContext.mounted) {
                  await Navigator.of(rootContext).push(
                    MaterialPageRoute(
                      builder: (_) => FaceRegisterPage(
                        cameraController: cameraController!,
                      ),
                    ),
                  );

                  if (onAfterNavigate != null) {
                    await Future.delayed(const Duration(milliseconds: 500));
                    await onAfterNavigate!();
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.link, color: Colors.indigo),
              title: const Text('Đổi địa chỉ server'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showChangeBaseUrlDialog(rootContext);
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_reset, color: Colors.orange),
              title: const Text('Đổi mật khẩu quản trị'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showChangePasswordDialog(rootContext);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangeBaseUrlDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final controller = TextEditingController(
      text: prefs.getString('baseUrl') ?? '',
    );

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🌐 Đổi địa chỉ Server'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Nhập địa chỉ mới (http...)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              final url = controller.text.trim();
              if (url.isNotEmpty) {
                await prefs.setString('baseUrl', url);

                // ✅ Cập nhật lại Config
                await Config.loadBaseUrl();

                // ✅ Tắt camera an toàn trước khi restart
                if (cameraController != null &&
                    cameraController!.value.isInitialized) {
                  await cameraController!.dispose();
                }

                if (context.mounted) {
                  Navigator.pop(context);

                  // 🌀 Restart toàn bộ app với baseUrl mới
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => MyApp(cameras: cameras ?? []),
                    ),
                        (route) => false,
                  );
                }
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }


  Future<void> _showChangePasswordDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final controller = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🔑 Đổi mật khẩu quản trị'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Nhập mật khẩu mới',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newPass = controller.text.trim();
              if (newPass.isNotEmpty) {
                await prefs.setString('admin_password', newPass);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('✅ Đã đổi mật khẩu')),
                  );
                }
                Navigator.pop(context);
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.settings),
      tooltip: 'Cài đặt',
      onPressed: () => _askForPassword(context),
    );
  }
}
