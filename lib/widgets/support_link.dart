import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../language.dart';

Future<void> openSupportPage(BuildContext context) async {
  final uri = Uri.https('zzjj62742-ops.github.io', '/OnSchedule/',
      {'lang': language.value.languageCode}).replace(fragment: 'support');
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {}
  if (context.mounted) {
    showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(content: SelectableText(uri.toString())));
  }
}
