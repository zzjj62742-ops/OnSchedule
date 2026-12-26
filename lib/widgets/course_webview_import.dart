import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/school_portals.dart';
import '../language.dart';
import '../models/course_item.dart';
import '../services/course_parser.dart';
import 'school_picker_screen.dart';

/// In-app WebView portal importer (Android):
/// Users pick their university, sign in to the official academic portal inside
/// the WebView (zero password storage, handles captchas/campus VPNs natively),
/// navigate to their timetable page, and tap to extract & import courses.
class CourseWebViewImportScreen extends StatefulWidget {
  const CourseWebViewImportScreen({
    super.key,
    this.school,
    this.initialUrl,
  });

  final SchoolPortal? school;
  final String? initialUrl;

  @override
  State<CourseWebViewImportScreen> createState() =>
      _CourseWebViewImportScreenState();
}

class _CourseWebViewImportScreenState extends State<CourseWebViewImportScreen> {
  late final WebViewController _webController;
  late final TextEditingController _urlCtrl;
  SchoolPortal? _currentSchool;
  int _progress = 0;
  int _autoDetectedCount = 0;
  int _linkedCoursesCount = 0;
  int _probeSeq = 0;
  bool _extracting = false;
  bool _pageLoadError = false;
  bool _desktopMode = false;
  Completer<String>? _pendingChannelFetch;
  String? _pendingReqId;

  static const String _kDesktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

  @override
  void initState() {
    super.initState();
    _currentSchool = widget.school;
    final startUrl = widget.school?.url.trim().isNotEmpty == true
        ? widget.school!.url.trim()
        : (widget.initialUrl?.trim().isNotEmpty == true
            ? widget.initialUrl!.trim()
            : SchoolPortalRegistry.builtIn.first.url);
    _urlCtrl = TextEditingController(text: startUrl);
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'OnScheduleExtract',
        onMessageReceived: (JavaScriptMessage msg) {
          try {
            final decoded = jsonDecode(msg.message);
            if (decoded is Map && decoded['reqId'] == _pendingReqId) {
              if (_pendingChannelFetch != null &&
                  !_pendingChannelFetch!.isCompleted) {
                _pendingChannelFetch!.complete(msg.message);
              }
            }
          } catch (_) {
            if (_pendingChannelFetch != null &&
                !_pendingChannelFetch!.isCompleted) {
              _pendingChannelFetch!.completeError(
                const FormatException('Invalid detail payload'),
              );
            }
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _autoDetectedCount = 0;
              _linkedCoursesCount = 0;
              _pageLoadError = false;
              _urlCtrl.text = url;
            });
          },
          onPageFinished: (url) {
            if (!mounted) return;
            _urlCtrl.text = url;
            _scheduleAutoProbe();
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            if (error.isForMainFrame ?? true) {
              setState(() => _pageLoadError = true);
            }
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

  Future<void> _scheduleAutoProbe() async {
    final seq = ++_probeSeq;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted || seq != _probeSeq || _extracting) return;
    try {
      final raw = await _webController.runJavaScriptReturningResult(
        CourseParser.webViewExtractTablesJs,
      );
      if (!mounted || seq != _probeSeq) return;
      final rawStr = raw.toString();
      final parsed = CourseParser.parseWebViewPayload(rawStr);
      final links = parsed.isEmpty
          ? CourseParser.extractDetailLinks(rawStr)
          : const <LinkedCourseLink>[];
      if (parsed.length != _autoDetectedCount ||
          links.length != _linkedCoursesCount) {
        setState(() {
          _autoDetectedCount = parsed.length;
          _linkedCoursesCount = links.length;
        });
      }
    } catch (_) {
      // Silent background probe; ignore transient JS errors during navigation.
    }
  }

  void _navigateTo(String raw) {
    final url = SchoolPortalRegistry.normalizeUrl(raw);
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return;
    setState(() {
      _autoDetectedCount = 0;
      _pageLoadError = false;
      _urlCtrl.text = url;
    });
    _webController.loadRequest(uri);
  }

  Future<void> _switchSchool() async {
    final picked = await Navigator.of(context).push<SchoolPortal>(
      MaterialPageRoute(
        builder: (_) => SchoolPickerScreen(currentSchoolId: _currentSchool?.id),
      ),
    );
    if (picked == null || !mounted) return;
    await SchoolPortalRegistry.saveLastSchool(picked);
    if (!mounted) return;
    setState(() => _currentSchool = picked);
    _navigateTo(picked.url);
  }

  void _searchCurrentSchoolOnline() {
    final url = SchoolPortalRegistry.searchPortalUrl(_currentSchool?.name ?? '');
    _navigateTo(url);
  }

  Future<void> _toggleDesktopMode() async {
    final next = !_desktopMode;
    setState(() => _desktopMode = next);
    await _webController.setUserAgent(next ? _kDesktopUserAgent : null);
    await _webController.reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          next
              ? tr('已切换为电脑版网页，正在刷新…', 'Switched to desktop site, reloading…')
              : tr('已切回手机版网页，正在刷新…', 'Switched to mobile site, reloading…'),
        ),
      ),
    );
  }

  Future<void> _saveCurrentUrlAsSchool() async {
    final currentUrl = SchoolPortalRegistry.normalizeUrl(_urlCtrl.text);
    final nameCtrl = TextEditingController(text: _currentSchool?.name ?? '');
    final urlCtrl = TextEditingController(text: currentUrl);
    final saved = await showDialog<SchoolPortal>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('将当前网址保存为学校', 'Save current URL as school')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: tr('学校名称', 'School name'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: tr('教务系统网址', 'Portal URL'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final url = SchoolPortalRegistry.normalizeUrl(urlCtrl.text);
              final uri = Uri.tryParse(url);
              if (name.isEmpty || uri == null || uri.host.isEmpty) return;
              Navigator.of(ctx).pop(
                SchoolPortal(
                  id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                  url: url,
                  region: '自定义',
                  systemHint: '自定义教务',
                  isCustom: true,
                ),
              );
            },
            child: Text(tr('保存', 'Save')),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    urlCtrl.dispose();
    if (saved == null || !mounted) return;
    await SchoolPortalRegistry.addCustomSchool(saved);
    await SchoolPortalRegistry.saveLastSchool(saved);
    if (!mounted) return;
    setState(() => _currentSchool = saved);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('已保存「${saved.name}」', 'Saved "${saved.name}"'),
        ),
      ),
    );
  }

  Future<void> _extractAndPreview() async {
    if (_extracting) return;
    setState(() => _extracting = true);
    try {
      final raw = await _webController.runJavaScriptReturningResult(
        CourseParser.webViewExtractTablesJs,
      );
      final rawStr = raw.toString();
      var courses = CourseParser.parseWebViewPayload(rawStr);
      if (courses.isEmpty) {
        final links = CourseParser.extractDetailLinks(rawStr);
        if (links.isNotEmpty) {
          final reqId = 'req_${DateTime.now().microsecondsSinceEpoch}';
          final completer = Completer<String>();
          _pendingReqId = reqId;
          _pendingChannelFetch = completer;
          try {
            await _webController.runJavaScript(
              CourseParser.buildFetchLinkedDetailsJs(reqId, links),
            );
            final detailPayload =
                await completer.future.timeout(const Duration(seconds: 25));
            courses = CourseParser.parseLinkedCourseDetails(detailPayload);
          } finally {
            if (_pendingReqId == reqId) {
              _pendingReqId = null;
              _pendingChannelFetch = null;
            }
          }
        }
      }
      if (!mounted) return;
      if (courses.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                '当前页面未识别到课表。请打开「已选课程」页（含「查看」链接）或显示周一～周日上课时间的课表页后再试。',
                'No timetable found. Open your selected-courses page (with detail links) or weekly timetable grid.',
              ),
            ),
          ),
        );
        return;
      }

      setState(() {
        _autoDetectedCount = courses.length;
        _linkedCoursesCount = 0;
      });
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
    final tipText = _currentSchool?.tip.isNotEmpty == true
        ? _currentSchool!.tip
        : SchoolPortalRegistry.defaultTip;
    final bannerPrefix =
        _currentSchool != null ? '[${_currentSchool!.name}] ' : '';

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
          IconButton(
            tooltip: _desktopMode
                ? tr('切回手机版网页', 'Switch to mobile site')
                : tr('切换电脑版网页', 'Switch to desktop site'),
            icon: Icon(
              _desktopMode
                  ? Icons.desktop_windows_rounded
                  : Icons.phone_android_rounded,
              color: _desktopMode
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            onPressed: _toggleDesktopMode,
          ),
          IconButton(
            tooltip: tr('切换学校', 'Switch school'),
            icon: const Icon(Icons.school_outlined),
            onPressed: _switchSchool,
          ),
          PopupMenuButton<String>(
            tooltip: tr('更多操作', 'More actions'),
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v == 'toggle_ua') _toggleDesktopMode();
              if (v == 'search_school') _searchCurrentSchoolOnline();
              if (v == 'save_custom') _saveCurrentUrlAsSchool();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'toggle_ua',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _desktopMode
                        ? Icons.phone_android_rounded
                        : Icons.desktop_windows_outlined,
                    size: 20,
                  ),
                  title: Text(
                    _desktopMode
                        ? tr('切回手机版网页', 'Switch to mobile site')
                        : tr('切换电脑版网页（推荐抓课表）', 'Desktop site (recommended)'),
                  ),
                ),
              ),
              PopupMenuItem(
                value: 'search_school',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.travel_explore_rounded, size: 20),
                  title: Text(
                    tr('联网搜索当前学校教务官网', 'Search school portal online'),
                  ),
                ),
              ),
              PopupMenuItem(
                value: 'save_custom',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bookmark_add_outlined, size: 20),
                  title: Text(
                    tr('将当前网址保存为学校', 'Save current URL as school'),
                  ),
                ),
              ),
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
            color: cs.surfaceContainerHighest.withAlpha(153),
            child: Text(
              '$bannerPrefix$tipText',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (_pageLoadError)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: cs.errorContainer.withAlpha(180),
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 16, color: cs.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('页面加载失败或需要校园网 / VPN', 'Page failed to load'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onErrorContainer,
                          ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _searchCurrentSchoolOnline,
                    child: Text(tr('官网打不开？搜索该校教务网', 'Search portal')),
                  ),
                ],
              ),
            ),
          Expanded(child: WebViewWidget(controller: _webController)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 12),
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
              IconButton(
                tooltip: tr('前进', 'Forward'),
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                onPressed: () async {
                  if (await _webController.canGoForward()) {
                    await _webController.goForward();
                  }
                },
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _extracting ? null : _extractAndPreview,
                  icon: _extracting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          (_autoDetectedCount > 0 || _linkedCoursesCount > 0)
                              ? Icons.auto_awesome_rounded
                              : Icons.download_done_rounded,
                        ),
                  label: Text(
                    _extracting
                        ? tr('正在抓取识别课表…', 'Extracting…')
                        : (_autoDetectedCount > 0
                            ? tr(
                                '已识别 $_autoDetectedCount 门课 · 预览并导入',
                                'Found $_autoDetectedCount · Preview & import',
                              )
                            : (_linkedCoursesCount > 0
                                ? tr(
                                    '检测到 $_linkedCoursesCount 门已选课 · 一键抓取导入',
                                    'Found $_linkedCoursesCount selected · Fetch & import',
                                  )
                                : tr(
                                    '一键识别并导入课表',
                                    'Extract & import timetable',
                                  ))),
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
                  onPressed: () {
                    final selectAll = chosenCount < widget.courses.length;
                    setState(() {
                      for (var i = 0; i < _selected.length; i++) {
                        _selected[i] = selectAll;
                      }
                    });
                  },
                  child: Text(
                    chosenCount < widget.courses.length
                        ? tr('全选', 'All')
                        : tr('取消全选', 'None'),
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
                  if (c.notes.isNotEmpty) c.notes,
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
