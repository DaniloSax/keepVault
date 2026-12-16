import 'package:flutter_test/flutter_test.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:keep_vault/state/notes_controller.dart';

void main() {
  group('NotesController', () {
    late NotesController controller;

    setUp(() async {
      controller = NotesController(
        repository: InMemoryNotesRepository(seedDemoData: false),
        preferencesStore: MemoryPreferencesStore(),
      );
      await controller.loadForUser('user-test');
    });

    test('creates, pins, archives, trashes, restores and empties trash', () async {
      final Note draft = controller.createDraftNote().copyWith(
        title: 'Ideia de projeto',
        content: 'Integrar Flutter e Supabase',
        colorKey: 'mint',
      );
      final Note? saved = await controller.saveNote(draft);
      expect(saved, isNotNull);
      expect(controller.visibleNotes.length, 1);

      await controller.togglePin(saved!);
      expect(controller.pinnedVisibleNotes.length, 1);
      expect(controller.unpinnedVisibleNotes.length, 0);

      final Note pinned = controller.pinnedVisibleNotes.first;
      await controller.toggleArchive(pinned);
      expect(controller.visibleNotes, isEmpty);

      controller.selectDestination(KeepDestination.archive);
      expect(controller.visibleNotes.length, 1);

      await controller.moveToTrash(controller.visibleNotes.first);
      expect(controller.visibleNotes, isEmpty);

      controller.selectDestination(KeepDestination.trash);
      expect(controller.visibleNotes.length, 1);

      await controller.restoreFromTrash(controller.visibleNotes.first);
      expect(controller.visibleNotes, isEmpty);

      controller.selectDestination(KeepDestination.notes);
      expect(controller.visibleNotes.length, 1);

      await controller.moveToTrash(controller.visibleNotes.first);
      controller.selectDestination(KeepDestination.trash);
      await controller.emptyTrash();
      expect(controller.visibleNotes, isEmpty);
    });

    test('does not leak locked note body in search results', () async {
      final Note locked = controller.createDraftNote(locked: true).copyWith(
        title: 'Cofre bancário',
        content: 'codigo-ultra-secreto-9988',
      );
      final Note regular = controller.createDraftNote().copyWith(
        title: 'Lista de tarefas',
        content: 'Revisar codigo-ultra-secreto-publico',
      );
      await controller.saveNote(locked);
      await controller.saveNote(regular);

      controller.setSearchQuery('codigo-ultra-secreto-9988');
      expect(controller.searchResults, isEmpty);

      // Still findable by its visible title.
      controller.setSearchQuery('Cofre bancário');
      expect(controller.searchResults.length, 1);
      expect(controller.searchResults.first.id, locked.id);
    });

    test('manages labels and filters notes by label', () async {
      final NoteLabel? label = await controller.createLabel('Pessoal');
      expect(label, isNotNull);

      final Note note = controller.createDraftNote().copyWith(
        title: 'Consulta médica',
        labelIds: <String>[label!.id],
      );
      await controller.saveNote(note);

      controller.selectDestination(KeepDestination.label, labelId: label.id);
      expect(controller.visibleNotes.length, 1);

      await controller.renameLabel(label.id, 'Saúde');
      expect(controller.activeLabel?.name, 'Saúde');

      await controller.deleteLabel(label.id);
      expect(controller.labels, isEmpty);
      expect(controller.destination, KeepDestination.notes);
      expect(controller.allNotes.first.labelIds, isEmpty);
    });

    test('saves and searches checklist item details', () async {
      final Note checklist = controller
          .createDraftNote(type: NoteType.checklist)
          .copyWith(
            title: 'Checklist de viagem',
            checklistItems: const <ChecklistItem>[
              ChecklistItem(
                id: 'item-1',
                text: 'Passaporte',
                details: 'Verificar validade mínima de 6 meses',
                position: 0,
              ),
            ],
          );

      final Note? saved = await controller.saveNote(checklist);
      expect(saved, isNotNull);
      expect(
        saved!.checklistItems.first.details,
        'Verificar validade mínima de 6 meses',
      );

      controller.setSearchQuery('validade mínima');
      expect(controller.searchResults.length, 1);
      expect(controller.searchResults.first.id, saved.id);
    });
  });
}
