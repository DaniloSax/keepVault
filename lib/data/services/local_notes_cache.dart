import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class CachedVaultSnapshot {
  const CachedVaultSnapshot({
    required this.notes,
    required this.labels,
    required this.syncedAt,
  });

  final List<Note> notes;
  final List<NoteLabel> labels;
  final DateTime syncedAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'synced_at': syncedAt.toUtc().toIso8601String(),
      'notes': notes.map((Note n) => n.toCacheJson()).toList(),
      'labels': labels.map((NoteLabel l) => l.toJson()).toList(),
    };
  }

  factory CachedVaultSnapshot.fromJson(Map<String, dynamic> json) {
    final List<Note> parsedNotes = (json['notes'] as List<dynamic>? ?? <dynamic>[])
        .map((dynamic item) => Note.fromJson(item as Map<String, dynamic>))
        .toList();
    final List<NoteLabel> parsedLabels =
        (json['labels'] as List<dynamic>? ?? <dynamic>[])
            .map(
              (dynamic item) =>
                  NoteLabel.fromJson(item as Map<String, dynamic>),
            )
            .toList();
    final DateTime parsedSyncedAt = json['synced_at'] is String
        ? DateTime.parse(json['synced_at'] as String).toLocal()
        : DateTime.now();

    return CachedVaultSnapshot(
      notes: parsedNotes,
      labels: parsedLabels,
      syncedAt: parsedSyncedAt,
    );
  }
}

abstract class LocalNotesCache {
  Future<CachedVaultSnapshot?> read(String userId);
  Future<void> write(String userId, CachedVaultSnapshot snapshot);
  Future<void> clear(String userId);
}

class SharedPrefsNotesCache implements LocalNotesCache {
  static const String _keyPrefix = 'keepvault_notes_cache_v1_';

  String _keyFor(String userId) => '$_keyPrefix$userId';

  @override
  Future<CachedVaultSnapshot?> read(String userId) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_keyFor(userId));
      if (raw == null || raw.isEmpty) return null;
      final Map<String, dynamic> decoded =
          jsonDecode(raw) as Map<String, dynamic>;
      return CachedVaultSnapshot.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String userId, CachedVaultSnapshot snapshot) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyFor(userId), jsonEncode(snapshot.toJson()));
    } catch (_) {
      // Cache write failure is non-fatal; app continues with in-memory state.
    }
  }

  @override
  Future<void> clear(String userId) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyFor(userId));
    } catch (_) {}
  }
}

class MemoryNotesCache implements LocalNotesCache {
  final Map<String, CachedVaultSnapshot> _store =
      <String, CachedVaultSnapshot>{};

  @override
  Future<CachedVaultSnapshot?> read(String userId) async => _store[userId];

  @override
  Future<void> write(String userId, CachedVaultSnapshot snapshot) async {
    _store[userId] = snapshot;
  }

  @override
  Future<void> clear(String userId) async {
    _store.remove(userId);
  }
}
