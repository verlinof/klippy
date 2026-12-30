import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/empty_state.dart';
import '../domain/category.dart';
import 'category_form_dialog.dart';

/// Manages expense/income categories and auto-categorization keywords used by
/// the local OCR parser.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _selectedType = 'expense';

  Future<void> _showCategoryDialog({Category? existing}) async {
    await showCategoryFormDialog(
      context,
      ref,
      type: _selectedType,
      existing: existing,
    );
  }

  Future<void> _confirmDeleteCategory(Category category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Hapus ${category.name}?'),
        content: const Text(
          'Kata kunci di kategori ini ikut dihapus. Transaksi lama tetap tersimpan tanpa kategori.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: const Color(0xFF280C0E),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await ref.read(categoryRepositoryProvider).deleteCategory(category.id);
    refreshAllData(ref);
  }

  Future<void> _showAddKeywordDialog(Category category) async {
    final controller = TextEditingController();
    String? errorText;

    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Tambah kata kunci'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Kata kunci untuk ${category.name}',
              hintText: 'Contoh: indomaret, kopi',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) {
                  setDialogState(() => errorText = 'Kata kunci wajib diisi');
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Tambah'),
            ),
          ],
        ),
      ),
    );

    final keyword = controller.text.trim();
    controller.dispose();
    if (added != true || !mounted) return;

    await ref
        .read(categoryRepositoryProvider)
        .addKeyword(category.id, keyword);
    refreshAllData(ref);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final categoriesAsync = ref.watch(categoriesProvider);
    final categories = (categoriesAsync.value ?? const <Category>[])
        .where((c) => c.type == _selectedType)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kategori & kata kunci'),
        actions: [
          IconButton(
            tooltip: 'Tambah kategori',
            onPressed: () => _showCategoryDialog(),
            icon: const Icon(Icons.add_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _SegmentButton(
                      label: 'Pengeluaran',
                      selected: _selectedType == 'expense',
                      onTap: () => setState(() => _selectedType = 'expense'),
                    ),
                    _SegmentButton(
                      label: 'Pemasukan',
                      selected: _selectedType == 'income',
                      onTap: () => setState(() => _selectedType = 'income'),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: categoriesAsync.isLoading && categories.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.accent),
                    )
                  : categories.isEmpty
                      ? EmptyState(
                          icon: Icons.category_outlined,
                          title: 'Belum ada kategori',
                          description:
                              'Tambahkan kategori dan kata kunci agar hasil scan mutasi otomatis terkelompok.',
                          primaryLabel: 'Tambah kategori',
                          onPrimaryTap: () => _showCategoryDialog(),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            2,
                            16,
                            36 + MediaQuery.paddingOf(context).bottom,
                          ),
                          itemCount: categories.length + 1,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 14),
                          itemBuilder: (context, index) {
                            if (index == categories.length) {
                              return Padding(
                                padding:
                                    const EdgeInsets.only(top: 4, bottom: 8),
                                child: OutlinedButton.icon(
                                  onPressed: () => _showCategoryDialog(),
                                  icon: const Icon(Icons.add_outlined, size: 18),
                                  label: Text(
                                    _selectedType == 'expense'
                                        ? 'Tambah kategori pengeluaran'
                                        : 'Tambah kategori pemasukan',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(50),
                                    side: const BorderSide(
                                      color: AppColors.border,
                                    ),
                                    foregroundColor: AppColors.accent,
                                  ),
                                ),
                              );
                            }
                            final category = categories[index];
                            return Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CategoryIcon.badge(
                                        category.iconKey,
                                        size: 40,
                                        iconSize: 19,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              category.name,
                                              style: textTheme.titleMedium,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${category.keywords.length} kata kunci',
                                              style: textTheme.labelSmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Edit kategori',
                                        onPressed: () => _showCategoryDialog(
                                          existing: category,
                                        ),
                                        style: IconButton.styleFrom(
                                          minimumSize: const Size(40, 40),
                                        ),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 19,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Hapus kategori',
                                        onPressed: () =>
                                            _confirmDeleteCategory(category),
                                        style: IconButton.styleFrom(
                                          minimumSize: const Size(40, 40),
                                        ),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 19,
                                          color: AppColors.danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 10,
                                    children: [
                                      for (final kw in category.keywords)
                                        InputChip(
                                          label: Text(kw.keyword),
                                          backgroundColor: AppColors.elevated,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 6,
                                          ),
                                          deleteIcon: const Icon(
                                            Icons.close_outlined,
                                            size: 15,
                                          ),
                                          onDeleted: () async {
                                            await ref
                                                .read(categoryRepositoryProvider)
                                                .deleteKeyword(kw.id);
                                            refreshAllData(ref);
                                          },
                                        ),
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.add_outlined,
                                          size: 16,
                                          color: AppColors.accent,
                                        ),
                                        label: const Text('Kata kunci'),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                        labelStyle:
                                            textTheme.labelMedium?.copyWith(
                                          color: AppColors.accent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        backgroundColor: AppColors.accentSoft,
                                        onPressed: () =>
                                            _showAddKeywordDialog(category),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected ? AppColors.elevated : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
