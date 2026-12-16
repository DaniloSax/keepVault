import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/notes_controller.dart';

class LabelsScreen extends StatefulWidget {
  const LabelsScreen({super.key});

  @override
  State<LabelsScreen> createState() => _LabelsScreenState();
}

class _LabelsScreenState extends State<LabelsScreen> {
  final TextEditingController _createController = TextEditingController();
  String? _editingId;
  final TextEditingController _renameController = TextEditingController();

  @override
  void dispose() {
    _createController.dispose();
    _renameController.dispose();
    super.dispose();
  }

  Future<void> _createLabel(NotesController notes) async {
    final String name = _createController.text.trim();
    if (name.isEmpty) return;
    final NoteLabel? created = await notes.createLabel(name);
    if (!mounted) return;
    if (created == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Já existe um marcador com esse nome.')),
      );
      return;
    }
    _createController.clear();
  }

  Future<void> _confirmDelete(NotesController notes, NoteLabel label) async {
    final bool? confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog.adaptive(
        title: const Text('Excluir marcador?'),
        content: Text(
          'O marcador "${label.name}" será removido de todas as notas. As notas não serão excluídas.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await notes.deleteLabel(label.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final NotesController notes = AppScope.of(context).notes;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: notes,
      builder: (BuildContext context, _) {
        final double bottomInset = MediaQuery.paddingOf(context).bottom;

        return Scaffold(
          appBar: AppBar(title: const Text('Editar marcadores')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset + 36),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _createController,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _createLabel(notes),
                      decoration: const InputDecoration(
                        hintText: 'Criar novo marcador',
                        prefixIcon: Icon(Icons.add_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () => _createLabel(notes),
                    child: const Text('Criar'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (notes.labels.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Column(
                    children: <Widget>[
                      Icon(
                        Icons.label_outline_rounded,
                        size: 44,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Organize suas notas com marcadores',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Crie categorias como Trabalho, Pessoal ou Finanças acima.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Card(
                  child: Column(
                    children: <Widget>[
                      for (int i = 0; i < notes.labels.length; i++) ...<Widget>[
                        if (i > 0) const Divider(),
                        _buildLabelTile(notes, notes.labels[i]),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLabelTile(NotesController notes, NoteLabel label) {
    final bool isEditing = _editingId == label.id;
    if (isEditing) {
      return ListTile(
        leading: IconButton(
          tooltip: 'Excluir marcador',
          onPressed: () => _confirmDelete(notes, label),
          icon: const Icon(Icons.delete_outline_rounded),
        ),
        title: TextField(
          controller: _renameController,
          autofocus: true,
          decoration: const InputDecoration(
            isDense: true,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
          ),
          onSubmitted: (String value) async {
            await notes.renameLabel(label.id, value);
            setState(() => _editingId = null);
          },
        ),
        trailing: IconButton(
          tooltip: 'Salvar nome',
          onPressed: () async {
            await notes.renameLabel(label.id, _renameController.text);
            setState(() => _editingId = null);
          },
          icon: const Icon(Icons.check_rounded),
        ),
      );
    }

    return ListTile(
      leading: const Icon(Icons.label_outline_rounded),
      title: Text(label.name),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            tooltip: 'Renomear',
            onPressed: () {
              _renameController.text = label.name;
              setState(() => _editingId = label.id);
            },
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Excluir',
            onPressed: () => _confirmDelete(notes, label),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}
