import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/category_icon.dart';
import '../../../core/widgets/empty_state.dart';
import '../domain/category.dart';
import 'category_form_dialog.dart';

/// Manages expense/income categories and auto-categorization keywords with
/// collapsible cards (collapsed by default) so the full list stays scannable.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _selectedType = 'expense';
  final Set<String> _expandedIds = {};

  void _toggleExpanded(String categoryId) {
    setState(() {
      if (!_expandedIds.add(categoryId)) {
        _expandedIds.remove(categoryId);
      }
    });
  }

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
    _expandedIds.remove(category.id);
    refreshAllData(ref);
  }

  Future<void> _showAddKeywordDialog(Category category) async {
    final controller = TextEditingController();
    String? errorText;

    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Tambah kata kunci'),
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
    setState(() => _expandedIds.add(category.id));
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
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
                          padding: EdgeInsets.fromLTRB(
                            16,
                            2,
                            16,
                            36 + MediaQuery.paddingOf(context).bottom,
                          ),
                          itemCount: categories.length + 1,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            if (index == categories.length) {
                              return Padding(
                                padding:
                                    const EdgeInsets.only(top: 6, bottom: 8),
                                child: OutlinedButton.icon(
                                  onPressed: () => _showCategoryDialog(),
                                  icon:
                                      const Icon(Icons.add_outlined, size: 18),
                                  label: Text(
                                    _selectedType == 'expense'
                                        ? 'Tambah kategori pengeluaran'
                                        : 'Tambah kategori pemasukan',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48),
                                    side: const BorderSide(
                                      color: AppColors.inputBorder,
                                    ),
                                    foregroundColor: AppColors.textPrimary,
                                  ),
                                ),
                              );
                            }

                            final category = categories[index];
                            final isExpanded =
                                _expandedIds.contains(category.id);

                            return Material(
                              color: AppColors.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: AppColors.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  InkWell(
                                    onTap: () => _toggleExpanded(category.id),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        12,
                                        8,
                                        12,
                                      ),
                                      child: Row(
                                        children: [
                                          CategoryIcon.badge(
                                            category.iconKey,
                                            size: 38,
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
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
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
                                            onPressed: () =>
                                                _showCategoryDialog(
                                              existing: category,
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            style: IconButton.styleFrom(
                                              minimumSize: const Size(36, 36),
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
                                                _confirmDeleteCategory(
                                              category,
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            style: IconButton.styleFrom(
                                              minimumSize: const Size(36, 36),
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 18,
                                              color: AppColors.danger,
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 4,
                                            ),
                                            child: Icon(
                                              isExpanded
                                                  ? Icons.expand_less_rounded
                                                  : Icons.expand_more_rounded,
                                              size: 20,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (isExpanded) ...[
                                    const Divider(
                                      height: 1,
                                      color: AppColors.border,
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          for (final kw in category.keywords)
                                            InputChip(
                                              label: Text(kw.keyword),
                                              backgroundColor:
                                                  AppColors.inputFill,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 4,
                                              ),
                                              deleteIcon: const Icon(
                                                Icons.close_outlined,
                                                size: 14,
                                              ),
                                              onDeleted: () async {
                                                await ref
                                                    .read(
                                                      categoryRepositoryProvider,
                                                    )
                                                    .deleteKeyword(kw.id);
                                                refreshAllData(ref);
                                              },
                                            ),
                                          ActionChip(
                                            avatar: const Icon(
                                              Icons.add_outlined,
                                              size: 15,
                                              color: AppColors.accent,
                                            ),
                                            label: const Text('Kata kunci'),
                                            padding:
                                                const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 4,
                                            ),
                                            labelStyle:
                                                textTheme.labelMedium?.copyWith(
                                              color: AppColors.accent,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            backgroundColor:
                                                AppColors.accentSoft,
                                            side: BorderSide(
                                              color: AppColors.accent
                                                  .withValues(alpha: 0.35),
                                            ),
                                            onPressed: () =>
                                                _showAddKeywordDialog(category),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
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
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? AppColors.elevated : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: selected
                  ? Border.all(color: AppColors.border)
                  : null,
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
