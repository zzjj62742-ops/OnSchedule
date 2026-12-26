import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../language.dart';
import '../models/course_item.dart';
import '../services/course_parser.dart';

class _SchoolPreset {
  final String label;
  final String url;
  const _SchoolPreset(this.label, this.url);
}

const List<_SchoolPreset> _kSchoolPresets = [
  _SchoolPreset('国科大 SEP 选课系统', 'https://sep.ucas.ac.cn/'),
  _SchoolPreset('自定义教务网址', ''),
];

/// In-app WebView portal importer (Android):
/// Users sign in to their own university portal directly inside the WebView
/// (zero password storage, handles captchas/campus VPNs natively), navigate to
/// their timetable page, and tap "一键识别并导入" to extract courses locally.
class CourseWebViewImportScreen extends StatefulWidget {
  const CourseWebViewImportScreen({super.key, this.initialUrl});

  final String? initialUrl;

  @override
  State<CourseWebViewImportScreen> createState() =>
      _CourseWebViewImportScreenState();
}

class _CourseWebViewImportScreenState extends State<CourseWebViewImportScreen> {
  late final WebViewController _webController;
  late final TextEditingController _urlCtrl;
  int _progress = 0;
  bool _extracting = false;

  @override
  void initState() {
    super.initState();
    final startUrl = widget.initialUrl?.trim().isNotEmpty == true
        ? widget.initialUrl!.trim()
        : _kSchoolPresets.first.url;
    _urlCtrl = TextEditingController(text: startUrl);
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageStarted: (url) {
            if (mounted) _urlCtrl.text = url;
          },
          onPageFinished: (url) {
            if (mounted) _urlCtrl.text = url;
          },
        ),
      )
      ..loadRequest(Uri.parse(startUrl));
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _navigateTo(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    _urlCtrl.text = url;
    _webController.loadRequest(uri);
  }

  Future<void> _extractAndPreview() async {
    if (_extracting) return;
    setState(() => _extracting = true);
    try {
      final raw = await _webController.runJavaScriptReturningResult(
        CourseParser.webViewExtractTablesJs,
      );
      final courses = CourseParser.parseWebViewPayload(raw.toString());
      if (!mounted) return;
      if (courses.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                '当前页面未识别到课表，请先登录并点开「个人课表 / 已选课程」页面后再试。',
                'No timetable found on this page. Open your personal timetable first.',
              ),
            ),
          ),
        );
        return;
      }

      final confirmed = await showModalBottomSheet<List<CourseItem>>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => _ImportPreviewSheet(courses: courses),
      );
      if (confirmed != null && confirmed.isNotEmpty && mounted) {
        Navigator.of(context).pop(confirmed);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('提取课表失败：$e', 'Failed to extract courses: $e')),
        ),
      );
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _urlCtrl,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          decoration: InputDecoration(
            hintText: tr('输入学校教务系统网址…', 'Enter university portal URL…'),
            border: InputBorder.none,
            isDense: true,
          ),
          onSubmitted: _navigateTo,
        ),
        actions: [
          IconButton(
            tooltip: tr('刷新', 'Reload'),
            icon: const Icon(Icons.refresh),
            onPressed: () => _webController.reload(),
          ),
          PopupMenuButton<_SchoolPreset>(
            tooltip: tr('快捷入口', 'Presets'),
            icon: const Icon(Icons.school_outlined),
            onSelected: (preset) {
              if (preset.url.isNotEmpty) {
                _navigateTo(preset.url);
              } else {
                _urlCtrl.clear();
              }
            },
            itemBuilder: (_) => [
              for (final p in _kSchoolPresets)
                PopupMenuItem(value: p, child: Text(p.label)),
            ],
          ),
        ],
        bottom: _progress > 0 && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
            child: Text(
              tr(
                '登录学校教务系统并打开「个人课表 / 选课课表」页后，点击下方按钮一键导入（账号密码仅在网页内使用，软件不会保存）。',
                'Sign in to your school portal, open your timetable page, then tap Import below.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(child: WebViewWidget(controller: _webController)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              IconButton(
                tooltip: tr('后退', 'Back'),
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                onPressed: () async {
                  if (await _webController.canGoBack()) {
                    await _webController.goBack();
                  }
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _extracting ? null : _extractAndPreview,
                  icon: _extracting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_done_rounded),
                  label: Text(
                    _extracting
                        ? tr('正在识别课表…', 'Extracting…')
                        : tr('一键识别并导入课表', 'Extract & import timetable'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportPreviewSheet extends StatefulWidget {
  const _ImportPreviewSheet({required this.courses});

  final List<CourseItem> courses;

  @override
  State<_ImportPreviewSheet> createState() => _ImportPreviewSheetState();
}

class _ImportPreviewSheetState extends State<_ImportPreviewSheet> {
  late final List<bool> _selected;

  @override
  void initState() {
    super.initState();
    _selected = List<bool>.filled(widget.courses.length, true);
  }

  static const _weekdays = ['', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  @override
  Widget build(BuildContext context) {
    final chosenCount = _selected.where((v) => v).length;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (_, scrollCtrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr(
                      '识别到 ${widget.courses.length} 条课程（已选 $chosenCount 条）',
                      'Found ${widget.courses.length} courses ($chosenCount selected)',
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(tr('取消', 'Cancel')),
                ),
                FilledButton(
                  onPressed: chosenCount == 0
                      ? null
                      : () {
                          final picked = [
                            for (var i = 0; i < widget.courses.length; i++)
                              if (_selected[i]) widget.courses[i],
                          ];
                          Navigator.of(context).pop(picked);
                        },
                  child: Text(tr('确认导入', 'Import')),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              controller: scrollCtrl,
              itemCount: widget.courses.length,
              itemBuilder: (_, i) {
                final c = widget.courses[i];
                final sub = [
                  '${_weekdays[c.weekday]} ${c.sectionLabel}',
                  if (c.weeksLabel.isNotEmpty) c.weeksLabel,
                  if (c.location.isNotEmpty) c.location,
                  if (c.teacher.isNotEmpty) c.teacher,
                ].join(' · ');
                return CheckboxListTile(
                  value: _selected[i],
                  onChanged: (v) => setState(() => _selected[i] = v ?? false),
                  title: Text(c.name),
                  subtitle: Text(sub),
                  dense: true,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
