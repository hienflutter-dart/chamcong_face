import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:camera/camera.dart';
import '../dangky.dart';

class SettingsButton extends StatelessWidget {
  final List<CameraDescription>? cameras;
  final CameraController? cameraController; // 🔹 thêm
  final Future<void> Function()? onBeforeNavigate;
  final Future<void> Function()? onAfterNavigate;

  const SettingsButton({
    super.key,
    this.cameras,
    this.cameraController, // 🔹 thêm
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

    if (accessGranted) {
      _openSettingsMenu(context);
    }
  }

  void _openSettingsMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_alt_1, color: Colors.teal),
              title: const Text('Đăng ký khuôn mặt mới'),
              onTap: () async {
                Navigator.pop(context);

                // 🔒 Tắt camera hiện tại trước khi sang trang đăng ký
                if (onBeforeNavigate != null) await onBeforeNavigate!();

                // 🧭 Mở trang đăng ký khuôn mặt dùng chung camera
                if (cameraController != null) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FaceRegisterPage(
                        cameraController: cameraController!, // dùng chung
                      ),
                    ),
                  );
                }

                // 🔄 Bật lại camera khi quay về
                if (onAfterNavigate != null) await onAfterNavigate!();
              },
            ),
            ListTile(
              leading: const Icon(Icons.link, color: Colors.indigo),
              title: const Text('Đổi địa chỉ server'),
              onTap: () {
                Navigator.pop(context);
                _showChangeBaseUrlDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.lock_reset, color: Colors.orange),
              title: const Text('Đổi mật khẩu quản trị'),
              onTap: () {
                Navigator.pop(context);
                _showChangePasswordDialog(context);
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
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('✅ Đã đổi server: $url')),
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
