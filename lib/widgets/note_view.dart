import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../language.dart';
import '../models/note_item.dart';
import '../services/attachment_service.dart';
import '../services/windows_clipboard.dart';
import '../state/app_controller.dart';
import 'image_viewer_page.dart';

class NoteView extends StatefulWidget {
  final AppController controller;
  final VoidCallback? onOpenSettings;

  const NoteView({
    super.key,
    required this.controller,
    this.onOpenSettings,
  });

  @override
  State<NoteView> createState() => _NoteViewState();
}

class _NoteViewState extends State<NoteView> {
  static const _uuid = Uuid();
  String _filter = 'all'; // 'all' | 'uncategorized' | 'trash' | 'cat:<id>'
  bool _showSearch = false;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _noteBg(ColorScheme cs, double? hue) {
    if (hue == null) return cs.surfaceContainerLowest;
    final dark = cs.brightness == Brightness.dark;
    return HSLColor.fromAHSL(
      1.0,
      hue,
      dark ? 0.25 : 0.65,
      dark ? 0.22 : 0.94,
    ).toColor();
  }

  Color _noteDot(ColorScheme cs, double hue) {
    final dark = cs.brightness == Brightness.dark;
    return HSLColor.fromAHSL(1.0, hue, 0.58, dark ? 0.62 : 0.56).toColor();
  }

  Future<NoteCategory?> _createOrRenameCategory(
    BuildContext context, {
    NoteCategory? existing,
  }) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null
              ? tr('新建分类', 'New category')
              : tr('重命名分类', 'Rename category'),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 20,
          decoration: InputDecoration(
            hintText: tr('例如：日常 / 灵感 / 碎碎念', 'e.g. Life / Ideas'),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(tr('保存', 'Save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return null;
    final cat = (existing ??
            NoteCategory(
              id: _uuid.v4(),
              name: name,
              updatedAt: DateTime.now().toUtc(),
            ))
        .copyWith(name: name, updatedAt: DateTime.now().toUtc());
    await widget.controller.saveNoteCategory(cat);
    return cat;
  }

  Future<void> _categoryMenu(BuildContext context, NoteCategory cat) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(tr('重命名', 'Rename')),
              onTap: () => Navigator.of(ctx).pop('rename'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline,
                  color: Theme.of(ctx).colorScheme.error),
              title: Text(
                tr('删除分类（保留随笔）', 'Delete category (keep notes)'),
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
              onTap: () => Navigator.of(ctx).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'rename') {
      await _createOrRenameCategory(context, existing: cat);
    } else if (action == 'delete') {
      await widget.controller.deleteNoteCategory(cat.id);
      if (_filter == 'cat:${cat.id}' && mounted) {
        setState(() => _filter = 'all');
      }
    }
  }

  Future<void> _openEditor(BuildContext context, [NoteItem? existing]) async {
    final initialCatId = existing != null
        ? existing.categoryId
        : (_filter.startsWith('cat:') ? _filter.substring(4) : null);
    await showDialog<void>(
      context: context,
      builder: (_) => _NoteEditorDialog(
        controller: widget.controller,
        existing: existing,
        initialCategoryId: initialCatId,
        onCreateCategory: () => _createOrRenameCategory(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final categories = ctrl.noteCategories;
        final catById = {for (final c in categories) c.id: c};
        if (_filter.startsWith('cat:') &&
            !catById.containsKey(_filter.substring(4))) {
          _filter = 'all';
        }
        final trashed = ctrl.trashedNotes;
        if (_filter == 'trash' && trashed.isEmpty) {
          _filter = 'all';
        }

        final q = _query.trim().toLowerCase();
        List<NoteItem> items =
            _filter == 'trash' ? trashed : ctrl.activeNotes;
        if (_filter == 'uncategorized') {
          items = items
              .where((n) => n.categoryId == null || !catById.containsKey(n.categoryId))
              .toList();
        } else if (_filter.startsWith('cat:')) {
          final cid = _filter.substring(4);
          items = items.where((n) => n.categoryId == cid).toList();
        }
        if (q.isNotEmpty) {
          items = items
              .where((n) =>
                  n.title.toLowerCase().contains(q) ||
                  n.content.toLowerCase().contains(q))
              .toList();
        }

        final twoCol = ctrl.syncedPrefs.noteTwoColumn;

        Widget buildCard(NoteItem n) {
          final cat = n.categoryId == null ? null : catById[n.categoryId!];
          final ts = DateFormat('M/d HH:mm').format(n.updatedAt.toLocal());
          return Material(
            color: _noteBg(cs, n.colorHue),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _filter == 'trash'
                  ? () async {
                      final action = await showDialog<String>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(tr('回收站随笔', 'Trashed note')),
                          content: Text(
                            n.title.isNotEmpty
                                ? n.title
                                : (n.content.isEmpty
                                    ? tr('空白随笔', 'Empty note')
                                    : n.content),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop('delete'),
                              child: Text(
                                tr('彻底删除', 'Delete forever'),
                                style: TextStyle(color: cs.error),
                              ),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop('restore'),
                              child: Text(tr('恢复', 'Restore')),
                            ),
                          ],
                        ),
                      );
                      if (action == 'restore') {
                        await ctrl.restoreNote(n.id);
                      } else if (action == 'delete') {
                        await ctrl.deleteNotePermanently(n.id);
                      }
                    }
                  : () => _openEditor(context, n),
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: cs.outlineVariant.withAlpha(75),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (n.title.trim().isNotEmpty || n.isPinned)
                      Row(
                        children: [
                          if (n.title.trim().isNotEmpty)
                            Expanded(
                              child: Text(
                                n.title.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          if (n.isPinned)
                            Icon(Icons.push_pin_rounded,
                                size: 14, color: cs.primary),
                        ],
                      ),
                    if (n.content.trim().isNotEmpty) ...[
                      if (n.title.trim().isNotEmpty || n.isPinned)
                        const SizedBox(height: 5),
                      Text(
                        n.content.trim(),
                        maxLines: twoCol ? 5 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: cs.onSurface.withAlpha(220),
                        ),
                      ),
                    ],
                    if (n.imageNames.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _NoteThumb(imageName: n.imageNames.first),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          ts,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (cat != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                cat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: cs.primary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('随笔', 'Notes')),
            actions: [
              IconButton(
                tooltip: tr('搜索随笔', 'Search notes'),
                icon: Icon(
                  _showSearch ? Icons.close_rounded : Icons.search_rounded,
                ),
                onPressed: () => setState(() {
                  _showSearch = !_showSearch;
                  if (!_showSearch) {
                    _searchCtrl.clear();
                    _query = '';
                  }
                }),
              ),
              IconButton(
                tooltip: tr('新建随笔', 'New note'),
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openEditor(context),
              ),
              if (widget.onOpenSettings != null)
                IconButton(
                  tooltip: tr('随笔设置', 'Notes settings'),
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: widget.onOpenSettings,
                ),
            ],
          ),
          body: Column(
            children: [
              if (_showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: TextField(
                    controller: _searchCtrl,
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: cs.surfaceContainerLowest,
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      hintText: tr('搜索随笔标题或内容…', 'Search notes…'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(tr('全部', 'All')),
                        selected: _filter == 'all',
                        onSelected: (_) => setState(() => _filter = 'all'),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(tr('未分类', 'Uncategorized')),
                        selected: _filter == 'uncategorized',
                        onSelected: (_) =>
                            setState(() => _filter = 'uncategorized'),
                      ),
                    ),
                    for (final c in categories)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onLongPress: () => _categoryMenu(context, c),
                          child: ChoiceChip(
                            label: Text(c.name),
                            selected: _filter == 'cat:${c.id}',
                            onSelected: (_) =>
                                setState(() => _filter = 'cat:${c.id}'),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 16),
                        label: Text(tr('新建分类', 'New')),
                        onPressed: () => _createOrRenameCategory(context),
                      ),
                    ),
                    if (trashed.isNotEmpty)
                      ChoiceChip(
                        label: Text(
                          tr('回收站 (${trashed.length})',
                              'Trash (${trashed.length})'),
                        ),
                        selected: _filter == 'trash',
                        onSelected: (_) => setState(() => _filter = 'trash'),
                      ),
                  ],
                ),
              ),
              if (_filter == 'trash' && trashed.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: TextButton(
                      onPressed: ctrl.emptyNoteTrash,
                      child: Text(
                        tr('清空回收站', 'Empty trash'),
                        style: TextStyle(color: cs.error),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sticky_note_2_outlined,
                                size: 48, color: cs.outline),
                            const SizedBox(height: 10),
                            Text(
                              tr(
                                '还没有随笔，点右上角 + 记一条吧',
                                'No notes yet. Tap + to write one.',
                              ),
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: twoCol
                              ? ListView(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 8, 16, 28),
                                  children: [
                                    for (var i = 0; i < items.length; i += 2)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(child: buildCard(items[i])),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: i + 1 < items.length
                                                  ? buildCard(items[i + 1])
                                                  : const SizedBox.shrink(),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                )
                              : ListView.builder(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 8, 16, 28),
                                  itemCount: items.length,
                                  itemBuilder: (_, i) => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: buildCard(items[i]),
                                  ),
                                ),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NoteThumb extends StatelessWidget {
  final String imageName;

  const _NoteThumb({required this.imageName});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: AttachmentService.instance.getLocalFile(imageName),
      builder: (ctx, snap) {
        final file = snap.data;
        if (file == null) return const SizedBox.shrink();
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 92,
            width: double.infinity,
            child: Image.file(
              file,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: Theme.of(ctx).colorScheme.surfaceContainerHigh,
                alignment: Alignment.center,
                child: const Icon(Icons.broken_image_outlined, size: 20),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NoteEditorDialog extends StatefulWidget {
  final AppController controller;
  final NoteItem? existing;
  final String? initialCategoryId;
  final Future<NoteCategory?> Function() onCreateCategory;

  const _NoteEditorDialog({
    required this.controller,
    this.existing,
    this.initialCategoryId,
    required this.onCreateCategory,
  });

  @override
  State<_NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends State<_NoteEditorDialog> {
  static const _uuid = Uuid();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contentCtrl;
  String? _categoryId;
  double? _colorHue;
  late List<String> _imageNames;
  late bool _isPinned;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _contentCtrl = TextEditingController(text: e?.content ?? '');
    _categoryId = e?.categoryId ?? widget.initialCategoryId;
    _colorHue = e?.colorHue;
    _imageNames = List<String>.from(e?.imageNames ?? const []);
    _isPinned = e?.isPinned ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _addImage() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
    );
    if (res == null || res.files.isEmpty) return;
    final added = <String>[];
    for (final f in res.files) {
      final path = f.path;
      if (path == null) continue;
      final src = File(path);
      if (!await src.exists()) continue;
      final ext = p.extension(f.name).toLowerCase();
      final safeExt = ext.length <= 10 ? ext : '.png';
      final remoteName = 'note_${_uuid.v4()}$safeExt';
      final dest = await AttachmentService.instance.getLocalFile(remoteName);
      await src.copy(dest.path);
      added.add(remoteName);
    }
    if (added.isNotEmpty && mounted) {
      setState(() => _imageNames.addAll(added));
    }
  }

  Future<void> _pasteImage() async {
    if (!Platform.isWindows) return;
    final remoteName = 'note_${_uuid.v4()}.png';
    final dest = await AttachmentService.instance.getLocalFile(remoteName);
    final ok = await WindowsClipboard.pastePng(dest.path);
    if (ok && await dest.exists() && mounted) {
      setState(() => _imageNames.add(remoteName));
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty && content.isEmpty && _imageNames.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final now = DateTime.now().toUtc();
    final item = widget.existing != null
        ? widget.existing!.copyWith(
            title: title,
            content: content,
            categoryId: _categoryId,
            clearCategory: _categoryId == null,
            colorHue: _colorHue,
            clearColorHue: _colorHue == null,
            imageNames: List<String>.from(_imageNames),
            isPinned: _isPinned,
            updatedAt: now,
          )
        : NoteItem(
            id: _uuid.v4(),
            title: title,
            content: content,
            categoryId: _categoryId,
            colorHue: _colorHue,
            imageNames: List<String>.from(_imageNames),
            isPinned: _isPinned,
            createdAt: now,
            updatedAt: now,
          );
    await widget.controller.saveNote(item);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final categories = widget.controller.noteCategories;
    final dark = cs.brightness == Brightness.dark;
    Color dotColor(double hue) =>
        HSLColor.fromAHSL(1.0, hue, 0.58, dark ? 0.62 : 0.56).toColor();

    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              widget.existing == null
                  ? tr('新建随笔', 'New note')
                  : tr('编辑随笔', 'Edit note'),
            ),
          ),
          IconButton(
            tooltip: _isPinned ? tr('取消置顶', 'Unpin') : tr('置顶', 'Pin'),
            icon: Icon(
              _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _isPinned ? cs.primary : cs.outline,
            ),
            onPressed: () => setState(() => _isPinned = !_isPinned),
          ),
          if (widget.existing != null)
            IconButton(
              tooltip: tr('移入回收站', 'Move to trash'),
              icon: Icon(Icons.delete_outline, color: cs.error),
              onPressed: () async {
                await widget.controller.trashNote(widget.existing!.id);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  hintText: tr('标题（选填）', 'Title (optional)'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _contentCtrl,
                autofocus: widget.existing == null,
                maxLines: 8,
                minLines: 4,
                decoration: InputDecoration(
                  hintText: tr(
                    '记点日常小事、灵感或碎片想法…',
                    'Write down a quick thought or note…',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _addImage,
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: 18),
                    label: Text(tr('添加图片', 'Add photo')),
                  ),
                  if (Platform.isWindows)
                    OutlinedButton.icon(
                      onPressed: _pasteImage,
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: Text(tr('粘贴图片', 'Paste photo')),
                    ),
                ],
              ),
              if (_imageNames.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final img in _imageNames)
                      FutureBuilder<File>(
                        future: AttachmentService.instance.getLocalFile(img),
                        builder: (ctx, snap) {
                          final file = snap.data;
                          if (file == null) return const SizedBox.shrink();
                          return Stack(
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.of(ctx).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ImageViewerPage(
                                      file: file,
                                      title: img,
                                    ),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.file(
                                    file,
                                    width: 72,
                                    height: 72,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 72,
                                      height: 72,
                                      color: cs.surfaceContainerHigh,
                                      child: const Icon(
                                          Icons.broken_image_outlined),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: InkWell(
                                  onTap: () => setState(
                                    () => _imageNames.remove(img),
                                  ),
                                  child: const CircleAvatar(
                                    radius: 9,
                                    backgroundColor: Colors.black54,
                                    child: Icon(
                                      Icons.close,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text(tr('分类', 'Category'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(tr('未分类', 'None')),
                    selected: _categoryId == null,
                    onSelected: (_) => setState(() => _categoryId = null),
                  ),
                  for (final c in categories)
                    ChoiceChip(
                      label: Text(c.name),
                      selected: _categoryId == c.id,
                      onSelected: (_) => setState(() => _categoryId = c.id),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: Text(tr('新建', 'New')),
                    onPressed: () async {
                      final created = await widget.onCreateCategory();
                      if (created != null && mounted) {
                        setState(() => _categoryId = created.id);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(tr('纸张色调', 'Card tint'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _colorHue = null),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLowest,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorHue == null ? cs.primary : cs.outline,
                          width: _colorHue == null ? 2.4 : 1.0,
                        ),
                      ),
                    ),
                  ),
                  for (final hue in NoteItem.huePresets)
                    GestureDetector(
                      onTap: () => setState(() => _colorHue = hue),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: dotColor(hue),
                          shape: BoxShape.circle,
                          border: _colorHue == hue
                              ? Border.all(color: cs.onSurface, width: 2.2)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(tr('保存', 'Save')),
        ),
      ],
    );
  }
}
