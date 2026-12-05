import 'package:flutter/material.dart';
import 'package:physical_therapy/models/home_exercise_model.dart';

class _ExerciseRowControllers {
  final TextEditingController textController;
  final TextEditingController urlController;
  final FocusNode textFocusNode;

  _ExerciseRowControllers({
    String text = '',
    String url = '',
  })  : textController = TextEditingController(text: text),
        urlController = TextEditingController(text: url),
        textFocusNode = FocusNode();

  void dispose() {
    textController.dispose();
    urlController.dispose();
    textFocusNode.dispose();
  }
}

/// Reusable editor for a session's home exercise program.
///
/// Renders a flat list of exercise blocks separated by [Divider]s.
/// Emits trimmed [HomeExerciseModel] items via [onChanged] whenever any field
/// changes or an exercise is added/removed; completely empty exercises are
/// omitted from the emitted list.
class HomeProgramEditor extends StatefulWidget {
  final List<HomeExerciseModel> initial;
  final ValueChanged<List<HomeExerciseModel>> onChanged;

  const HomeProgramEditor({
    super.key,
    this.initial = const [],
    required this.onChanged,
  });

  @override
  State<HomeProgramEditor> createState() => _HomeProgramEditorState();
}

class _HomeProgramEditorState extends State<HomeProgramEditor> {
  final List<_ExerciseRowControllers> _rows = [];

  @override
  void initState() {
    super.initState();
    for (final item in widget.initial) {
      _rows.add(
        _ExerciseRowControllers(
          text: item.text,
          url: item.videoUrl ?? '',
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _notifyParent() {
    final result = <HomeExerciseModel>[];
    for (final row in _rows) {
      final text = row.textController.text.trim();
      final url = row.urlController.text.trim();
      if (text.isEmpty && url.isEmpty) {
        continue;
      }
      result.add(
        HomeExerciseModel(
          text: text,
          videoUrl: url.isEmpty ? null : url,
        ),
      );
    }
    widget.onChanged(result);
  }

  void _addExercise() {
    final row = _ExerciseRowControllers();
    setState(() {
      _rows.add(row);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        row.textFocusNode.requestFocus();
      }
    });
    _notifyParent();
  }

  void _removeExercise(int index) {
    final removed = _rows.removeAt(index);
    setState(() {});
    removed.dispose();
    _notifyParent();
  }

  String? _validateUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    final isValid = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    if (!isValid) {
      return 'أدخل رابطاً صحيحاً يبدأ بـ http أو https';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'البرنامج المنزلي',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            TextButton.icon(
              onPressed: _addExercise,
              icon: const Icon(Icons.add),
              label: const Text('إضافة تمرين'),
            ),
          ],
        ),
        if (_rows.isNotEmpty) const SizedBox(height: 8),
        for (int i = 0; i < _rows.length; i++) ...[
          if (i > 0) const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'تمرين ${i + 1}',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              IconButton(
                onPressed: () => _removeExercise(i),
                icon: Icon(
                  Icons.delete_outline,
                  color: theme.colorScheme.error,
                ),
                tooltip: 'حذف التمرين',
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _rows[i].textController,
            focusNode: _rows[i].textFocusNode,
            minLines: 3,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              labelText: 'ما يجب على المريض معرفته وتنفيذه',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => _notifyParent(),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _rows[i].urlController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'رابط فيديو (اختياري)',
              prefixIcon: Icon(Icons.link),
            ),
            validator: _validateUrl,
            onChanged: (_) => _notifyParent(),
          ),
        ],
      ],
    );
  }
}
