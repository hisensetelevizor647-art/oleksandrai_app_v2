import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

class CanvasExportResult {
  const CanvasExportResult({
    required this.success,
    this.filePath,
    this.message,
  });

  final bool success;
  final String? filePath;
  final String? message;
}

class ExtractedCodeBlock {
  const ExtractedCodeBlock({
    required this.language,
    required this.code,
    required this.fileExtension,
  });

  final String language;
  final String code;
  final String fileExtension;
}

class CanvasExporter {
  CanvasExporter._();

  static Uint8List createDocxBytes(String text) {
    final archive = Archive();

    // 1. [Content_Types].xml
    const contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

    // 2. _rels/.rels
    const relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

    // 3. word/_rels/document.xml.rels
    const docRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>''';

    // 4. word/document.xml
    final docXmlBuffer = StringBuffer();
    docXmlBuffer.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n');
    docXmlBuffer.write('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">\n');
    docXmlBuffer.write('  <w:body>\n');

    final lines = text.split('\n');
    for (final line in lines) {
      final trimmed = line.trimRight();
      final isHeading1 = trimmed.startsWith('# ');
      final isHeading2 = trimmed.startsWith('## ');
      final isHeading3 = trimmed.startsWith('### ');
      final isBullet = trimmed.startsWith('- ') || trimmed.startsWith('* ');

      var cleanText = trimmed;
      if (isHeading1) cleanText = cleanText.substring(2);
      if (isHeading2) cleanText = cleanText.substring(3);
      if (isHeading3) cleanText = cleanText.substring(4);
      if (isBullet) cleanText = '• ' + cleanText.substring(2);

      final escaped = _escapeXml(cleanText);

      docXmlBuffer.write('    <w:p>\n');
      if (isHeading1 || isHeading2 || isHeading3) {
        final fontSize = isHeading1 ? '36' : (isHeading2 ? '28' : '24');
        docXmlBuffer.write('      <w:pPr>\n');
        docXmlBuffer.write('        <w:rPr>\n');
        docXmlBuffer.write('          <w:b/>\n');
        docXmlBuffer.write('          <w:sz w:val="$fontSize"/>\n');
        docXmlBuffer.write('        </w:rPr>\n');
        docXmlBuffer.write('      </w:pPr>\n');
      }
      docXmlBuffer.write('      <w:r>\n');
      if (isHeading1 || isHeading2) {
        docXmlBuffer.write('        <w:rPr><w:b/></w:rPr>\n');
      }
      docXmlBuffer.write('        <w:t xml:space="preserve">$escaped</w:t>\n');
      docXmlBuffer.write('      </w:r>\n');
      docXmlBuffer.write('    </w:p>\n');
    }

    docXmlBuffer.write('  </w:body>\n');
    docXmlBuffer.write('</w:document>');

    final contentTypesBytes = utf8.encode(contentTypesXml);
    final relsBytes = utf8.encode(relsXml);
    final docRelsBytes = utf8.encode(docRelsXml);
    final docXmlBytes = utf8.encode(docXmlBuffer.toString());

    archive.addFile(ArchiveFile('[Content_Types].xml', contentTypesBytes.length, contentTypesBytes));
    archive.addFile(ArchiveFile('_rels/.rels', relsBytes.length, relsBytes));
    archive.addFile(ArchiveFile('word/_rels/document.xml.rels', docRelsBytes.length, docRelsBytes));
    archive.addFile(ArchiveFile('word/document.xml', docXmlBytes.length, docXmlBytes));

    final zipData = ZipEncoder().encode(archive);
    return Uint8List.fromList(zipData);
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static List<ExtractedCodeBlock> extractCodeBlocks(String content) {
    final blocks = <ExtractedCodeBlock>[];
    final regex = RegExp(r'```([a-zA-Z0-9_-]*)\s*\n([\s\S]*?)```', multiLine: true);
    final matches = regex.allMatches(content);

    for (final match in matches) {
      final rawLang = (match.group(1) ?? '').trim().toLowerCase();
      final code = (match.group(2) ?? '').trim();
      if (code.isNotEmpty) {
        blocks.add(ExtractedCodeBlock(
          language: rawLang.isEmpty ? 'text' : rawLang,
          code: code,
          fileExtension: _extensionForLanguage(rawLang),
        ));
      }
    }
    return blocks;
  }

  static String _extensionForLanguage(String lang) {
    switch (lang.toLowerCase()) {
      case 'python':
      case 'py':
        return 'py';
      case 'javascript':
      case 'js':
        return 'js';
      case 'typescript':
      case 'ts':
        return 'ts';
      case 'html':
        return 'html';
      case 'css':
        return 'css';
      case 'dart':
        return 'dart';
      case 'json':
        return 'json';
      case 'sql':
        return 'sql';
      case 'cpp':
      case 'c++':
        return 'cpp';
      case 'c':
        return 'c';
      case 'java':
        return 'java';
      case 'kotlin':
      case 'kt':
        return 'kt';
      case 'swift':
        return 'swift';
      case 'go':
        return 'go';
      case 'rust':
      case 'rs':
        return 'rs';
      case 'shell':
      case 'bash':
      case 'sh':
        return 'sh';
      default:
        return 'txt';
    }
  }

  static Future<CanvasExportResult> exportDocx({
    required String text,
    String baseName = 'OleksandrAi_Document',
  }) async {
    try {
      final bytes = createDocxBytes(text);
      final fileName = '${baseName}_${DateTime.now().millisecondsSinceEpoch}.docx';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Зберегти як Word (.docx)',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['docx'],
        bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
      );

      if (path == null) {
        return const CanvasExportResult(success: false, message: 'Скасовано');
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsBytes(bytes);
      }
      return CanvasExportResult(success: true, filePath: path, message: 'Файл збережено: $path');
    } catch (e) {
      return CanvasExportResult(success: false, message: 'Помилка збереження DOCX: $e');
    }
  }

  static Future<CanvasExportResult> exportTxt({
    required String text,
    String baseName = 'OleksandrAi_Text',
  }) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(text));
      final fileName = '${baseName}_${DateTime.now().millisecondsSinceEpoch}.txt';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Зберегти як текст (.txt)',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['txt'],
        bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
      );

      if (path == null) {
        return const CanvasExportResult(success: false, message: 'Скасовано');
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsString(text);
      }
      return CanvasExportResult(success: true, filePath: path, message: 'Файл збережено: $path');
    } catch (e) {
      return CanvasExportResult(success: false, message: 'Помилка збереження TXT: $e');
    }
  }

  static Future<CanvasExportResult> exportMarkdown({
    required String text,
    String baseName = 'OleksandrAi_Notes',
  }) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(text));
      final fileName = '${baseName}_${DateTime.now().millisecondsSinceEpoch}.md';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Зберегти як Markdown (.md)',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['md'],
        bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
      );

      if (path == null) {
        return const CanvasExportResult(success: false, message: 'Скасовано');
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsString(text);
      }
      return CanvasExportResult(success: true, filePath: path, message: 'Файл збережено: $path');
    } catch (e) {
      return CanvasExportResult(success: false, message: 'Помилка збереження MD: $e');
    }
  }

  static Future<CanvasExportResult> exportCode({
    required String code,
    required String language,
    String baseName = 'OleksandrAi_Code',
  }) async {
    try {
      final ext = _extensionForLanguage(language);
      final bytes = Uint8List.fromList(utf8.encode(code));
      final fileName = '${baseName}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Завантажити згенерований код (.$ext)',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [ext],
        bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
      );

      if (path == null) {
        return const CanvasExportResult(success: false, message: 'Скасовано');
      }

      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsString(code);
      }
      return CanvasExportResult(success: true, filePath: path, message: 'Код збережено: $path');
    } catch (e) {
      return CanvasExportResult(success: false, message: 'Помилка завантаження коду: $e');
    }
  }

  static Future<void> shareContent({
    required String text,
    String subject = 'OleksandrAi Export',
  }) async {
    await SharePlus.instance.share(
      ShareParams(text: text, subject: subject),
    );
  }
}
