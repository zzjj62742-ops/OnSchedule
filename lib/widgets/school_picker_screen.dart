import 'package:flutter/material.dart';

import '../data/school_portals.dart';
import '../language.dart';

/// Searchable university selector backed by [SchoolPortalRegistry].
/// Returns the selected [SchoolPortal] (built-in, custom, or online search).
class SchoolPickerScreen extends StatefulWidget {
  const SchoolPickerScreen({super.key, this.currentSchoolId});

  final String? currentSchoolId;

  @override
  State<SchoolPickerScreen> createState() => _SchoolPickerScreenState();
}

class _SchoolPickerScreenState extends State<SchoolPickerScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  SchoolPortal? _lastSchool;
  List<SchoolPortal> _customSchools = const [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final last = await SchoolPortalRegistry.loadLastSchool();
    final custom = await SchoolPortalRegistry.loadCustomSchools();
    if (!mounted) return;
    setState(() {
      _lastSchool = last;
      _customSchools = custom;
    });
  }

  Future<void> _removeCustom(SchoolPortal school) async {
    final next = await SchoolPortalRegistry.removeCustomSchool(school.id);
    if (!mounted) return;
    setState(() {
      _customSchools = next;
      if (_lastSchool?.id == school.id) {
        _lastSchool = null;
      }
    });
  }

  Future<void> _openAddCustomDialog({String initialName = ''}) async {
    final created = await showDialog<SchoolPortal>(
      context: context,
      builder: (_) => _AddCustomSchoolDialog(initialName: initialName),
    );
    if (created == null || !mounted) return;
    final next = await SchoolPortalRegistry.addCustomSchool(created);
    if (!mounted) return;
    setState(() => _customSchools = next);
    Navigator.of(context).pop(created);
  }

  Widget _buildSectionHeader(String label) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: cs.primary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  Widget _buildSchoolTile(
    SchoolPortal school, {
    bool isRecent = false,
    bool showDelete = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isCurrent = widget.currentSchoolId == school.id;
    final subtitleParts = [
      if (school.region.isNotEmpty) school.region,
      if (school.systemHint.isNotEmpty) school.systemHint,
      school.hostLabel,
    ];
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isCurrent || isRecent
            ? cs.primary.withAlpha(32)
            : cs.surfaceContainerHighest,
        foregroundColor: isCurrent || isRecent ? cs.primary : cs.onSurfaceVariant,
        child: Icon(
          isRecent
              ? Icons.history_rounded
              : (school.isCustom ? Icons.link_rounded : Icons.school_outlined),
          size: 20,
        ),
      ),
      title: Text(
        school.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: isCurrent || isRecent ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitleParts.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: showDelete
          ? IconButton(
              tooltip: tr('删除', 'Delete'),
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () => _removeCustom(school),
            )
          : (isCurrent
              ? Icon(Icons.check_rounded, color: cs.primary)
              : const Icon(Icons.arrow_forward_ios_rounded, size: 14)),
      onTap: () => Navigator.of(context).pop(school),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim();
    final isSearching = trimmed.isNotEmpty;
    final allSources = <SchoolPortal>[
      ..._customSchools,
      ...SchoolPortalRegistry.builtIn,
    ];
    final filtered = isSearching
        ? SchoolPortalRegistry.filter(allSources, trimmed)
        : const <SchoolPortal>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('选择学校', 'Select school')),
        actions: [
          IconButton(
            tooltip: tr('添加自定义学校', 'Add custom school'),
            icon: const Icon(Icons.add_link_rounded),
            onPressed: () => _openAddCustomDialog(initialName: trimmed),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr(
                  '搜索学校名、简称或缩写（如：国科大、北大、zju）',
                  'Search university name or abbreviation…',
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                suffixIcon: trimmed.isNotEmpty
                    ? IconButton(
                        tooltip: tr('清空', 'Clear'),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              children: [
                if (!isSearching) ...[
                  if (_lastSchool != null) ...[
                    _buildSectionHeader(tr('上次使用', 'Recent')),
                    _buildSchoolTile(_lastSchool!, isRecent: true),
                  ],
                  if (_customSchools.isNotEmpty) ...[
                    _buildSectionHeader(tr('自定义学校', 'Custom schools')),
                    for (final s in _customSchools)
                      _buildSchoolTile(s, showDelete: true),
                  ],
                  _buildSectionHeader(
                    tr(
                      '内置高校教务官网（${SchoolPortalRegistry.builtIn.length} 所）',
                      'Built-in portals (${SchoolPortalRegistry.builtIn.length})',
                    ),
                  ),
                  for (final s in SchoolPortalRegistry.builtIn)
                    _buildSchoolTile(s),
                ] else ...[
                  for (final s in filtered)
                    _buildSchoolTile(s, showDelete: s.isCustom),
                  if (filtered.isNotEmpty) const Divider(height: 16),
                  ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.travel_explore_rounded, size: 20),
                    ),
                    title: Text(
                      tr(
                        '联网搜索「$trimmed 教务系统官网」',
                        'Search "$trimmed" official portal',
                      ),
                    ),
                    subtitle: Text(
                      tr(
                        '未在列表中？直接搜索并打开该校教务官网',
                        'Not listed? Search and open the official portal directly',
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                    onTap: () => Navigator.of(context).pop(
                      SchoolPortalRegistry.createSearchPortal(trimmed),
                    ),
                  ),
                  ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.add_link_rounded, size: 20),
                    ),
                    title: Text(tr('手动输入教务网址并保存', 'Enter & save portal URL')),
                    subtitle: Text(
                      tr(
                        '保存「$trimmed」后，下次可直接点击打开',
                        'Save "$trimmed" for quick access next time',
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                    onTap: () => _openAddCustomDialog(initialName: trimmed),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddCustomSchoolDialog extends StatefulWidget {
  const _AddCustomSchoolDialog({this.initialName = ''});

  final String initialName;

  @override
  State<_AddCustomSchoolDialog> createState() => _AddCustomSchoolDialogState();
}

class _AddCustomSchoolDialogState extends State<_AddCustomSchoolDialog> {
  late final TextEditingController _nameCtrl;
  final TextEditingController _urlCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final url = SchoolPortalRegistry.normalizeUrl(_urlCtrl.text);
    final uri = Uri.tryParse(url);
    if (name.isEmpty) {
      setState(() => _error = tr('请输入学校名称', 'Enter school name'));
      return;
    }
    if (uri == null || uri.host.isEmpty) {
      setState(
        () => _error = tr('请输入有效的教务系统网址', 'Enter a valid portal URL'),
      );
      return;
    }
    Navigator.of(context).pop(
      SchoolPortal(
        id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        url: url,
        region: '自定义',
        systemHint: '自定义教务',
        isCustom: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('添加自定义学校', 'Add custom school')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: tr('学校名称', 'School name'),
              hintText: tr('例如：某某大学', 'e.g., My University'),
            ),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _urlCtrl,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: tr('教务系统网址', 'Portal URL'),
              hintText: 'https://jwxt.xxx.edu.cn/',
            ),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(tr('保存并打开', 'Save & open')),
        ),
      ],
    );
  }
}
