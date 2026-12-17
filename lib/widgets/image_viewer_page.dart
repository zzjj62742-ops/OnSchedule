import 'dart:io';

import 'package:flutter/material.dart';
import 'attachment_menu.dart';
import 'package:flutter/services.dart';

class ImageViewerDialog extends StatefulWidget {
  final List<File> files;
  final List<String> titles;
  final int initialIndex;
  final Future<void> Function(int index)? onCopy;
  final Future<void> Function(int index)? onSave;

  const ImageViewerDialog({
    super.key,
    required this.files,
    required this.titles,
    this.initialIndex = 0,
    this.onCopy,
    this.onSave,
  });

  @override
  State<ImageViewerDialog> createState() => _ImageViewerDialogState();
}

class _ImageViewerDialogState extends State<ImageViewerDialog> {
  late final PageController _pageCtrl;
  late int _currentIndex;
  bool _isImageHovered = false;
  bool _isArrowHovered = false;

  bool get _isDesktop =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.files.length - 1);
    _pageCtrl = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.files.length) return;
    _pageCtrl.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Widget _buildNavArrow({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    required bool visible,
  }) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isArrowHovered = true),
      onExit: (_) => setState(() => _isArrowHovered = false),
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 160),
        child: IgnorePointer(
          ignoring: !visible,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black54,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white24),
            ),
            child: IconButton(
              tooltip: tooltip,
              icon: Icon(icon, size: 28, color: Colors.white),
              onPressed: onPressed,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.files.length;
    final screen = MediaQuery.of(context).size;
    final maxImgW = (screen.width * 0.82).clamp(260.0, 1200.0);
    final maxImgH = (screen.height * 0.78).clamp(240.0, 900.0);
    final showArrows = !_isDesktop || _isImageHovered || _isArrowHovered;

    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
              _goTo(_currentIndex - 1);
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
              _goTo(_currentIndex + 1);
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              Navigator.of(context).pop();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: SizedBox.expand(
          child: Stack(
            children: [
              // Full-screen PageView; tapping empty dark backdrop closes preview
              Positioned.fill(
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: total,
                  onPageChanged: (i) => setState(() => _currentIndex = i),
                  itemBuilder: (_, idx) {
                    final file = widget.files[idx];
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).pop(),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 48,
                            vertical: 56,
                          ),
                          child: MouseRegion(
                            onEnter: (_) =>
                                setState(() => _isImageHovered = true),
                            onExit: (_) =>
                                setState(() => _isImageHovered = false),
                            child: GestureDetector(
                              // Consume tap on the image itself so it doesn't close
                              onTap: () {},
                              onSecondaryTapUp:
                                  Platform.isWindows && widget.onCopy != null
                                      ? (e) => attachmentMenu(
                                          context,
                                          e.globalPosition,
                                          () => widget.onCopy!(idx))
                                      : null,
                              onLongPress:
                                  !Platform.isWindows && widget.onSave != null
                                      ? () => widget.onSave!(idx)
                                      : null,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxImgW,
                                  maxHeight: maxImgH,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black54,
                                            blurRadius: 28,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: InteractiveViewer(
                                          minScale: 0.5,
                                          maxScale: 5.0,
                                          child: Image.file(
                                            file,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, __, ___) =>
                                                const Padding(
                                              padding: EdgeInsets.all(24),
                                              child: Text(
                                                '无法加载图片',
                                                style: TextStyle(
                                                  color: Colors.white70,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (Platform.isWindows &&
                                        widget.onCopy != null)
                                      Positioned(
                                        right: 12,
                                        bottom: 12,
                                        child: AnimatedOpacity(
                                          opacity: _isImageHovered ? 1.0 : 0.0,
                                          duration:
                                              const Duration(milliseconds: 160),
                                          child: IgnorePointer(
                                            ignoring: !_isImageHovered,
                                            child: FilledButton.icon(
                                              style: FilledButton.styleFrom(
                                                backgroundColor: Colors.black87,
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 14,
                                                  vertical: 10,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                              ),
                                              onPressed: () =>
                                                  widget.onCopy!(idx),
                                              icon: const Icon(
                                                Icons.copy_outlined,
                                                size: 18,
                                              ),
                                              label: const Text(
                                                '复制图片',
                                                style: TextStyle(fontSize: 13),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Hover-reveal left/right arrows for multi-image
              if (total > 1 && _currentIndex > 0)
                Positioned(
                  left: 20,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _buildNavArrow(
                      icon: Icons.chevron_left,
                      tooltip: '上一张 (←)',
                      onPressed: () => _goTo(_currentIndex - 1),
                      visible: showArrows,
                    ),
                  ),
                ),
              if (total > 1 && _currentIndex < total - 1)
                Positioned(
                  right: 20,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _buildNavArrow(
                      icon: Icons.chevron_right,
                      tooltip: '下一张 (→)',
                      onPressed: () => _goTo(_currentIndex + 1),
                      visible: showArrows,
                    ),
                  ),
                ),

              // Bottom-center page indicator pill
              Positioned(
                left: 0,
                right: 0,
                bottom: 22,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Text(
                        '${_currentIndex + 1} / $total',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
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
