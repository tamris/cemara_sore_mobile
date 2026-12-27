class CategoryModel {
  final int id;
  final String name;
  final String station; // 'bar' | 'kitchen'
  final String? createdAt;

  CategoryModel({
    required this.id,
    required this.name,
    this.station = 'bar',
    this.createdAt,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    final rawStation = json['station']?.toString().trim().toLowerCase() ?? '';
    return CategoryModel(
      id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['name'] ?? '',
      station: (rawStation == 'kitchen' || rawStation == 'dapur') ? 'kitchen' : 'bar',
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'station': station,
      'created_at': createdAt,
    };
  }
}
