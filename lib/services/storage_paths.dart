// Existing installations and the single-instance lock depend on these names.
const dataDirectoryName = 'TickFlow';
const databaseFileName = 'tickflow.db';

String checkedAttachmentName(String name) {
  final stem = name.split('.').first.toUpperCase();
  if (!RegExp(r'^[a-zA-Z0-9_-]+(?:\.[^\\/:*?"<>|\x00-\x1f]+)?$')
          .hasMatch(name) ||
      name.contains('..') ||
      name.endsWith('.') ||
      name.endsWith(' ') ||
      RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$').hasMatch(stem)) {
    throw const FormatException('无效的附件文件名');
  }
  return name;
}
