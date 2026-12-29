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
    final categories = (categoriesAsync.asData?.value ?? const <Category>[])
        .where((c) => c.type == _selectedType)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kategori & kata kunci'),
        actions: [
          IconButton(
            tooltip: 'Tambah kategori',
            onPressed: () => _showCategoryDialog(),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.elevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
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
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                        itemCount: categories.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          if (index == categories.length) {
                            return OutlinedButton.icon(
                              onPressed: () => _showCategoryDialog(),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(
                                _selectedType == 'expense'
                                    ? 'Tambah kategori pengeluaran'
                                    : 'Tambah kategori pemasukan',
                              ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                side: const BorderSide(color: AppColors.border),
                                foregroundColor: AppColors.accent,
                              ),
                            );
                          }
                          final category = categories[index];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CategoryIcon.badge(
                                      category.iconKey,
                                      size: 36,
                                      iconSize: 18,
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
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Hapus kategori',
                                      onPressed: () =>
                                          _confirmDeleteCategory(category),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final kw in category.keywords)
                                      InputChip(
                                        label: Text(kw.keyword),
                                        visualDensity: VisualDensity.compact,
                                        deleteIcon: const Icon(
                                          Icons.close_rounded,
                                          size: 14,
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
                                        Icons.add_rounded,
                                        size: 15,
                                        color: AppColors.accent,
                                      ),
                                      label: const Text('Kata kunci'),
                                      labelStyle:
                                          textTheme.labelMedium?.copyWith(
                                        color: AppColors.accent,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      side: BorderSide(
                                        color: AppColors.accent
                                            .withValues(alpha: 0.45),
                                      ),
                                      backgroundColor: AppColors.accentSoft,
                                      visualDensity: VisualDensity.compact,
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
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: selected
                ? Border.all(
                    color: AppColors.accent.withValues(alpha: 0.45),
                  )
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
