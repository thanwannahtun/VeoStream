
class VideoModel {
  final String id;
  final String name;
  final int viewers;

  VideoModel({required this.id, required this.name, required this.viewers});

  factory VideoModel.fromJson(Map<String, dynamic> json) {
    return VideoModel(
      id: json['id'],
      name: json['name'],
      viewers: json['viewers'] ?? 0,
    );
  }
}