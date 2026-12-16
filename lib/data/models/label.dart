import 'package:flutter/foundation.dart';

@immutable
class NoteLabel {
  const NoteLabel({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  final String id;
  final String name;
  final DateTime createdAt;

  NoteLabel copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
  }) {
    return NoteLabel(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory NoteLabel.fromJson(Map<String, dynamic> json) {
    return NoteLabel(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
