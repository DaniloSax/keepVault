import 'package:flutter/foundation.dart';

enum NoteType {
  text,
  checklist;

  String get dbValue => switch (this) {
    NoteType.text => 'text',
    NoteType.checklist => 'checklist',
  };

  static NoteType fromDb(String? value) =>
      value == 'checklist' ? NoteType.checklist : NoteType.text;
}

@immutable
class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.text,
    this.details = '',
    this.isChecked = false,
    this.position = 0,
  });

  final String id;
  final String text;
  final String details;
  final bool isChecked;
  final int position;

  bool get hasDetails => details.trim().isNotEmpty;

  ChecklistItem copyWith({
    String? id,
    String? text,
    String? details,
    bool? isChecked,
    int? position,
  }) {
    return ChecklistItem(
      id: id ?? this.id,
      text: text ?? this.text,
      details: details ?? this.details,
      isChecked: isChecked ?? this.isChecked,
      position: position ?? this.position,
    );
  }

  factory ChecklistItem.fromJson(Map<String, dynamic> json) {
    return ChecklistItem(
      id: json['id'] as String,
      text: (json['text'] as String?) ?? '',
      details: (json['details'] as String?) ?? '',
      isChecked: (json['is_checked'] as bool?) ?? false,
      position: (json['position'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toUpsertJson({
    required String noteId,
    required String userId,
    required int index,
  }) {
    return <String, dynamic>{
      'id': id,
      'note_id': noteId,
      'user_id': userId,
      'text': text,
      'details': details,
      'is_checked': isChecked,
      'position': index,
    };
  }

  Map<String, dynamic> toCacheJson() {
    return <String, dynamic>{
      'id': id,
      'text': text,
      'details': details,
      'is_checked': isChecked,
      'position': position,
    };
  }

  bool hasSameContent(ChecklistItem other) =>
      id == other.id &&
      text == other.text &&
      details == other.details &&
      isChecked == other.isChecked &&
      position == other.position;
}

@immutable
class Note {
  const Note({
    required this.id,
    required this.userId,
    required this.title,
    required this.content,
    this.type = NoteType.text,
    this.colorKey = 'default',
    this.isPinned = false,
    this.isArchived = false,
    this.isTrashed = false,
    this.isLocked = false,
    this.checklistItems = const <ChecklistItem>[],
    this.labelIds = const <String>[],
    required this.createdAt,
    required this.updatedAt,
    this.trashedAt,
  });

  final String id;
  final String userId;
  final String title;
  final String content;
  final NoteType type;
  final String colorKey;
  final bool isPinned;
  final bool isArchived;
  final bool isTrashed;
  final bool isLocked;
  final List<ChecklistItem> checklistItems;
  final List<String> labelIds;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? trashedAt;

  bool get isEmptyContent {
    final bool hasTitle = title.trim().isNotEmpty;
    final bool hasBody = content.trim().isNotEmpty;
    final bool hasItems = checklistItems.any(
      (ChecklistItem i) =>
          i.text.trim().isNotEmpty || i.details.trim().isNotEmpty,
    );
    return !hasTitle && !hasBody && !hasItems;
  }

  int get completedChecklistCount =>
      checklistItems.where((ChecklistItem item) => item.isChecked).length;

  Note copyWith({
    String? id,
    String? userId,
    String? title,
    String? content,
    NoteType? type,
    String? colorKey,
    bool? isPinned,
    bool? isArchived,
    bool? isTrashed,
    bool? isLocked,
    List<ChecklistItem>? checklistItems,
    List<String>? labelIds,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? trashedAt,
    bool clearTrashedAt = false,
  }) {
    return Note(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      content: content ?? this.content,
      type: type ?? this.type,
      colorKey: colorKey ?? this.colorKey,
      isPinned: isPinned ?? this.isPinned,
      isArchived: isArchived ?? this.isArchived,
      isTrashed: isTrashed ?? this.isTrashed,
      isLocked: isLocked ?? this.isLocked,
      checklistItems: checklistItems ?? this.checklistItems,
      labelIds: labelIds ?? this.labelIds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      trashedAt: clearTrashedAt ? null : (trashedAt ?? this.trashedAt),
    );
  }

  factory Note.fromJson(
    Map<String, dynamic> json, {
    List<ChecklistItem>? checklistItems,
    List<String>? labelIds,
  }) {
    final List<ChecklistItem> parsedItems = List<ChecklistItem>.from(
      checklistItems ??
          ((json['note_checklist_items'] as List<dynamic>?)
                  ?.map(
                    (dynamic e) =>
                        ChecklistItem.fromJson(e as Map<String, dynamic>),
                  )
                  .toList() ??
              const <ChecklistItem>[]),
    )..sort((ChecklistItem a, ChecklistItem b) => a.position.compareTo(b.position));

    final List<String> parsedLabels = labelIds ??
        ((json['note_labels'] as List<dynamic>?)
                ?.map((dynamic e) => (e as Map<String, dynamic>)['label_id'] as String)
                .toList() ??
            <String>[]);

    return Note(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      type: NoteType.fromDb(json['note_type'] as String?),
      colorKey: (json['color_key'] as String?) ?? 'default',
      isPinned: (json['is_pinned'] as bool?) ?? false,
      isArchived: (json['is_archived'] as bool?) ?? false,
      isTrashed: (json['is_trashed'] as bool?) ?? false,
      isLocked: (json['is_locked'] as bool?) ?? false,
      checklistItems: parsedItems,
      labelIds: parsedLabels,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
      trashedAt: json['trashed_at'] != null
          ? DateTime.parse(json['trashed_at'] as String).toLocal()
          : null,
    );
  }

  Map<String, dynamic> toUpsertJson() {
    return <String, dynamic>{
      'id': id,
      'user_id': userId,
      'title': title,
      'content': content,
      'note_type': type.dbValue,
      'color_key': colorKey,
      'is_pinned': isPinned,
      'is_archived': isArchived,
      'is_trashed': isTrashed,
      'is_locked': isLocked,
      'trashed_at': trashedAt?.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toCacheJson() {
    return <String, dynamic>{
      ...toUpsertJson(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'note_checklist_items': checklistItems
          .map((ChecklistItem item) => item.toCacheJson())
          .toList(),
      'note_labels': labelIds
          .map((String labelId) => <String, dynamic>{'label_id': labelId})
          .toList(),
    };
  }

  bool hasSameEditableState(Note other) {
    if (title != other.title ||
        content != other.content ||
        type != other.type ||
        colorKey != other.colorKey ||
        isPinned != other.isPinned ||
        isArchived != other.isArchived ||
        isTrashed != other.isTrashed ||
        isLocked != other.isLocked) {
      return false;
    }
    if (labelIds.length != other.labelIds.length) return false;
    for (int i = 0; i < labelIds.length; i++) {
      if (labelIds[i] != other.labelIds[i]) return false;
    }
    if (checklistItems.length != other.checklistItems.length) return false;
    for (int i = 0; i < checklistItems.length; i++) {
      if (!checklistItems[i].hasSameContent(other.checklistItems[i])) {
        return false;
      }
    }
    return true;
  }
}
