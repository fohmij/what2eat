class Dish {
  Dish({
    required this.id,
    required this.title,
    required this.description,
    required this.imageUrl,
    this.localImagePath,
    this.tags = const [],
    this.isSaved = false,
  });

  final String id;
  final String title;
  final String description;
  final String imageUrl;
  final String? localImagePath;
  final List<String> tags;
  final bool isSaved;

  Dish copyWith({
    String? id,
    String? title,
    String? description,
    String? imageUrl,
    String? localImagePath,
    List<String>? tags,
    bool? isSaved,
  }) {
    return Dish(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      localImagePath: localImagePath ?? this.localImagePath,
      tags: tags ?? this.tags,
      isSaved: isSaved ?? this.isSaved,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'imageUrl': imageUrl,
      'localImagePath': localImagePath,
      'tags': tags,
      'isSaved': isSaved,
    };
  }

  factory Dish.fromJson(Map<String, dynamic> json) {
    return Dish(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      imageUrl: json['imageUrl'] as String,
      localImagePath: json['localImagePath'] as String?,
      tags: List<String>.from(json['tags'] ?? []),
      isSaved: json['isSaved'] is bool ? json['isSaved'] as bool : false,
    );
  }
}