import 'dart:convert';
import 'package:http/http.dart' as http;
import 'nhanvienmodel.dart';

class NhanVienService {
  final String baseUrl = 'http://10.230.26.136:3000/api/phuhuynh-mobile/nhanvien'; // đổi IP cho phù hợp

  Future<List<NhanVien>> getAllNhanVien() async {
    final url = Uri.parse('$baseUrl/api/nhanvien'); // endpoint Node.js của bạn
    final response = await http.get(url);

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((e) => NhanVien.fromJson(e)).toList();
    } else if (response.statusCode == 404) {
      // Không có nhân viên
      return [];
    } else {
      throw Exception('Lỗi tải danh sách nhân viên: ${response.statusCode}');
    }
  }
}
