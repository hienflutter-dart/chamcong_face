class NhanVien {
  final int idNv;        // 🔹 kiểu int vì API trả về int
  final String hoTen;    // 🔹 kiểu String

  NhanVien({
    required this.idNv,
    required this.hoTen,
  });

  factory NhanVien.fromJson(Map<String, dynamic> json) {
    return NhanVien(
      idNv: json['id_nv'] is int
          ? json['id_nv']
          : int.tryParse(json['id_nv'].toString()) ?? 0,
      hoTen: json['ho_ten'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id_nv': idNv,
      'ho_ten': hoTen,
    };
  }

  @override
  String toString() => '$hoTen (ID: $idNv)';
}
