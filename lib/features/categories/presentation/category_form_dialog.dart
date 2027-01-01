import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/category_icon.dart';
import '../domain/category.dart';

const kCategoryIconOptions = [
  'food',
  'drink',
  'snack',
  'groceries',
  'shopping',
  'clothes',
  'gift',
  'transport',
  'motorcycle',
  'fuel',
  'travel',
  'bills',
  'electricity',
  'internet',
  'phone',
  'home',
  'entertainment',
  'game',
  'music',
  'health',
  'fitness',
  'education',
  'pets',
  'salary',
  'bonus',
  'investment',
  'refund',
  'savings',
  'transfer',
  'wallet',
  'other',
];

/// Opens a compact dialog to create or edit a custom category and returns the
/// saved [Category] (or `null` if cancelled).
Future<Category?> showCategoryFormDialog(
  BuildContext context,
  WidgetRef ref, {
  required String type,
  Category? existing,
}) async {
  final formResult = await showDialog<({String name, String iconKey})>(
    context: context,
    builder: (_) => _CategoryFormDialog(existing: existing),
  );
  if (formResult == null || !context.mounted) return null;

  final repo = ref.read(categoryRepositoryProvider);
  final Category result;
  if (existing == null) {
    result = await repo.createCategory(
      name: formResult.name,
      type: type,
      iconKey: formResult.iconKey,
    );
  } else {
    await repo.updateCategory(
      id: existing.id,
      name: formResult.name,
      iconKey: formResult.iconKey,
    );
    result = existing.copyWith(
      name: formResult.name,
      iconKey: formResult.iconKey,
    );
  }
  refreshAllData(ref);
  return result;
}

class _CategoryFormDialog extends StatefulWidget {
  const _CategoryFormDialog({this.existing});

  final Category? existing;

  @override
  State<_CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends State<_CategoryFormDialog> {
  late final TextEditingController _nameController;
  late String _selectedIcon;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _selectedIcon = widget.existing?.iconKey ?? 'other';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;

    return AlertDialog(
      title: Text(isNew ? 'Tambah kategori' : 'Edit kategori'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nama kategori',
                hintText: 'Contoh: Langganan, Kopi, Hobi',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Ikon',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in kCategoryIconOptions)
                  InkWell(
                    onTap: () => setState(() => _selectedIcon = key),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _selectedIcon == key
                              ? CategoryIcon.tone(key).foreground
                              : Colors.transparent,
                          width: 1.6,
                        ),
                      ),
                      child: CategoryIcon.badge(
                        key,
                        size: 40,
                        iconSize: 20,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              setState(() => _errorText = 'Nama kategori wajib diisi');
              return;
            }
            Navigator.of(context).pop((name: name, iconKey: _selectedIcon));
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
