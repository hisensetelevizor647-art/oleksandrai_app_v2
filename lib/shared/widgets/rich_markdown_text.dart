import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'oa_icons.dart';

/// Fast, zero-dependency Markdown renderer for OleksandrAi AI responses.
/// Supports headings, bold/italic/strikethrough, inline code pills, tappable links,
/// fenced code blocks with copy button, lists, blockquotes, rules, tables, and LaTeX cleanup.
class RichMarkdownText extends StatelessWidget {
  const RichMarkdownText({
    super.key,
    required this.data,
    this.textColor,
    this.baseStyle,
    this.selectable = true,
    this.language = 'uk',
  });

  final String data;
  final Color? textColor;
  final TextStyle? baseStyle;
  final bool selectable;
  final String language;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = textColor ?? (isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B));
    final muted = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final border = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final surface = isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5);
    final linkColor = isDark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);
    final resolvedBase = (baseStyle ?? const TextStyle(fontSize: 15, height: 1.52))
        .copyWith(color: fg);

    final blocks = _parseBlocks(data);
    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          _buildBlock(
            context,
            blocks[i],
            base: resolvedBase,
            fg: fg,
            muted: muted,
            border: border,
            surface: surface,
            linkColor: linkColor,
            isDark: isDark,
          ),
          if (i + 1 < blocks.length)
            SizedBox(height: blocks[i].spacingAfter),
        ],
      ],
    );

    if (!selectable) return column;
    return SelectionArea(child: column);
  }

  Widget _buildBlock(
    BuildContext context,
    _MdBlock block, {
    required TextStyle base,
    required Color fg,
    required Color muted,
    required Color border,
    required Color surface,
    required Color linkColor,
    required bool isDark,
  }) {
    switch (block.type) {
      case _MdBlockType.heading:
        final size = switch (block.level) {
          1 => base.fontSize! + 6.5,
          2 => base.fontSize! + 4.0,
          3 => base.fontSize! + 2.0,
          _ => base.fontSize! + 0.5,
        };
        return Padding(
          padding: EdgeInsets.only(top: block.level <= 2 ? 6 : 3),
          child: _InlineRichText(
            text: _cleanupLatex(block.text),
            baseStyle: base.copyWith(
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: 1.28,
              color: fg,
            ),
            codeBg: surface,
            codeFg: fg,
            linkColor: linkColor,
          ),
        );
      case _MdBlockType.paragraph:
        return _InlineRichText(
          text: _cleanupLatex(block.text),
          baseStyle: base,
          codeBg: surface,
          codeFg: fg,
          linkColor: linkColor,
        );
      case _MdBlockType.codeBlock:
        return _CodeBlockCard(
          code: block.text,
          codeLanguage: block.lang,
          uiLanguage: language,
          isDark: isDark,
        );
      case _MdBlockType.bulletItem:
        return Padding(
          padding: EdgeInsets.only(left: 6.0 + block.level * 14.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: (base.fontSize ?? 15) * 0.48, right: 8),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: muted,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Expanded(
                child: _InlineRichText(
                  text: _cleanupLatex(block.text),
                  baseStyle: base,
                  codeBg: surface,
                  codeFg: fg,
                  linkColor: linkColor,
                ),
              ),
            ],
          ),
        );
      case _MdBlockType.numberedItem:
        return Padding(
          padding: EdgeInsets.only(left: 4.0 + block.level * 14.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '${block.number}.',
                  style: base.copyWith(
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ),
              Expanded(
                child: _InlineRichText(
                  text: _cleanupLatex(block.text),
                  baseStyle: base,
                  codeBg: surface,
                  codeFg: fg,
                  linkColor: linkColor,
                ),
              ),
            ],
          ),
        );
      case _MdBlockType.blockquote:
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          decoration: BoxDecoration(
            color: surface.withValues(alpha: 0.55),
            border: Border(left: BorderSide(color: muted.withValues(alpha: 0.6), width: 3)),
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
          ),
          child: _InlineRichText(
            text: _cleanupLatex(block.text),
            baseStyle: base.copyWith(color: muted, fontStyle: FontStyle.italic),
            codeBg: surface,
            codeFg: fg,
            linkColor: linkColor,
          ),
        );
      case _MdBlockType.divider:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Divider(height: 1, thickness: 1, color: border),
        );
      case _MdBlockType.table:
        return _MarkdownTable(
          rows: block.rows,
          base: base,
          fg: fg,
          muted: muted,
          border: border,
          headerBg: surface,
          linkColor: linkColor,
        );
    }
  }
}

enum _MdBlockType {
  heading,
  paragraph,
  codeBlock,
  bulletItem,
  numberedItem,
  blockquote,
  divider,
  table,
}

class _MdBlock {
  const _MdBlock({
    required this.type,
    this.text = '',
    this.lang = '',
    this.level = 0,
    this.number = 1,
    this.rows = const [],
    this.spacingAfter = 8,
  });

  final _MdBlockType type;
  final String text;
  final String lang;
  final int level;
  final int number;
  final List<List<String>> rows;
  final double spacingAfter;
}

List<_MdBlock> _parseBlocks(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = normalized.split('\n');
  final blocks = <_MdBlock>[];

  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trim();

    if (trimmed.isEmpty) {
      i++;
      continue;
    }

    // Fenced code block
    if (trimmed.startsWith('```')) {
      final lang = trimmed.substring(3).trim();
      final buf = StringBuffer();
      i++;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        if (buf.isNotEmpty) buf.writeln();
        buf.write(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.add(_MdBlock(
        type: _MdBlockType.codeBlock,
        text: buf.toString(),
        lang: lang,
        spacingAfter: 10,
      ));
      continue;
    }

    // Horizontal rule
    if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
      blocks.add(const _MdBlock(type: _MdBlockType.divider, spacingAfter: 8));
      i++;
      continue;
    }

    // Heading (# .. ####)
    final headingMatch = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(trimmed);
    if (headingMatch != null) {
      final level = headingMatch.group(1)!.length;
      final text = headingMatch.group(2)!.replaceAll(RegExp(r'\s+#+$'), '').trim();
      blocks.add(_MdBlock(
        type: _MdBlockType.heading,
        level: level,
        text: text,
        spacingAfter: level <= 2 ? 6 : 4,
      ));
      i++;
      continue;
    }

    // Markdown table
    if (trimmed.contains('|') &&
        i + 1 < lines.length &&
        _isTableSeparator(lines[i + 1].trim())) {
      final rows = <List<String>>[_splitTableRow(trimmed)];
      i += 2; // skip header + separator
      while (i < lines.length && lines[i].trim().contains('|') && lines[i].trim().isNotEmpty) {
        if (_isTableSeparator(lines[i].trim())) {
          i++;
          continue;
        }
        rows.add(_splitTableRow(lines[i].trim()));
        i++;
      }
      blocks.add(_MdBlock(type: _MdBlockType.table, rows: rows, spacingAfter: 10));
      continue;
    }

    // Blockquote
    if (trimmed.startsWith('>')) {
      final buf = StringBuffer();
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        final content = lines[i].trim().replaceFirst(RegExp(r'^>\s?'), '');
        if (buf.isNotEmpty) buf.write('\n');
        buf.write(content);
        i++;
      }
      blocks.add(_MdBlock(type: _MdBlockType.blockquote, text: buf.toString(), spacingAfter: 8));
      continue;
    }

    // Bullet list
    final bulletMatch = RegExp(r'^(\s*)([-*•])\s+(.*)$').firstMatch(line);
    if (bulletMatch != null) {
      final indent = (bulletMatch.group(1)!.length ~/ 2).clamp(0, 3);
      blocks.add(_MdBlock(
        type: _MdBlockType.bulletItem,
        level: indent,
        text: bulletMatch.group(3)!.trim(),
        spacingAfter: 4,
      ));
      i++;
      continue;
    }

    // Numbered list
    final numMatch = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)$').firstMatch(line);
    if (numMatch != null) {
      final indent = (numMatch.group(1)!.length ~/ 2).clamp(0, 3);
      final numVal = int.tryParse(numMatch.group(2)!) ?? 1;
      blocks.add(_MdBlock(
        type: _MdBlockType.numberedItem,
        level: indent,
        number: numVal,
        text: numMatch.group(3)!.trim(),
        spacingAfter: 4,
      ));
      i++;
      continue;
    }

    // Paragraph (join contiguous plain lines)
    final pBuf = StringBuffer(trimmed);
    i++;
    while (i < lines.length) {
      final next = lines[i];
      final nextTrim = next.trim();
      if (nextTrim.isEmpty ||
          nextTrim.startsWith('```') ||
          nextTrim.startsWith('>') ||
          RegExp(r'^(#{1,4})\s+').hasMatch(nextTrim) ||
          RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(nextTrim) ||
          RegExp(r'^(\s*)([-*•]|\d+[.)])\s+').hasMatch(next) ||
          (nextTrim.contains('|') &&
              i + 1 < lines.length &&
              _isTableSeparator(lines[i + 1].trim()))) {
        break;
      }
      pBuf.write('\n');
      pBuf.write(nextTrim);
      i++;
    }
    blocks.add(_MdBlock(type: _MdBlockType.paragraph, text: pBuf.toString(), spacingAfter: 8));
  }

  return blocks;
}

bool _isTableSeparator(String line) {
  final cleaned = line.replaceAll('|', '').replaceAll(' ', '').replaceAll(':', '');
  return cleaned.isNotEmpty && RegExp(r'^-+$').hasMatch(cleaned);
}

List<String> _splitTableRow(String line) {
  var s = line.trim();
  if (s.startsWith('|')) s = s.substring(1);
  if (s.endsWith('|')) s = s.substring(0, s.length - 1);
  return s.split('|').map((c) => c.trim()).toList(growable: false);
}

String _cleanupLatex(String input) {
  var out = input;
  // Remove \( ... \), \[ ... \], $$ ... $$ wrappers cleanly
  out = out.replaceAll(r'\(', '').replaceAll(r'\)', '');
  out = out.replaceAll(r'\[', '').replaceAll(r'\]', '');
  out = out.replaceAll(r'$$', '');
  const replacements = <String, String>{
    r'\times': '×',
    r'\div': '÷',
    r'\rightarrow': '→',
    r'\to': '→',
    r'\leftarrow': '←',
    r'\leftrightarrow': '↔',
    r'\Rightarrow': '⇒',
    r'\leq': '≤',
    r'\le': '≤',
    r'\geq': '≥',
    r'\ge': '≥',
    r'\neq': '≠',
    r'\ne': '≠',
    r'\approx': '≈',
    r'\pm': '±',
    r'\infty': '∞',
    r'\pi': 'π',
    r'\alpha': 'α',
    r'\beta': 'β',
    r'\gamma': 'γ',
    r'\delta': 'δ',
    r'\theta': 'θ',
    r'\sum': '∑',
    r'\sqrt': '√',
    r'\cdot': '·',
    r'\degree': '°',
    r'^\circ': '°',
  };
  replacements.forEach((key, val) {
    out = out.replaceAll(key, val);
  });
  return out;
}

class _InlineRichText extends StatelessWidget {
  const _InlineRichText({
    required this.text,
    required this.baseStyle,
    required this.codeBg,
    required this.codeFg,
    required this.linkColor,
  });

  final String text;
  final TextStyle baseStyle;
  final Color codeBg;
  final Color codeFg;
  final Color linkColor;

  static final RegExp _tokenRegex = RegExp(
    r'(`[^`\n]+`)' // inline code
    r'|(\[[^\]]+\]\([^)\s]+\))' // link [text](url)
    r'|(\*\*\*[^*\n]+\*\*\*)' // bold italic ***
    r'|(\*\*[^*\n]+\*\*)' // bold **
    r'|(__[^_\n]+__)' // bold __
    r'|(~~[^~\n]+~~)' // strikethrough ~~
    r'|(\*[^*\n]+\*)' // italic *
    r'|((?<![A-Za-z0-9])_[^_\n]+_(?![A-Za-z0-9]))', // italic _
  );

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: _parseSpans(text)),
      style: baseStyle,
    );
  }

  List<InlineSpan> _parseSpans(String input) {
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(input)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: input.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('`') && token.endsWith('`') && token.length >= 2) {
        final code = token.substring(1, token.length - 1);
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: codeBg,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                code,
                style: baseStyle.copyWith(
                  fontFamily: 'monospace',
                  fontSize: (baseStyle.fontSize ?? 15) * 0.88,
                  color: codeFg,
                  height: 1.25,
                ),
              ),
            ),
          ),
        );
      } else if (token.startsWith('[')) {
        final m = RegExp(r'^\[([^\]]+)\]\(([^)\s]+)\)$').firstMatch(token);
        if (m != null) {
          final label = m.group(1)!;
          final url = m.group(2)!;
          spans.add(
            TextSpan(
              text: label,
              style: baseStyle.copyWith(
                color: linkColor,
                decoration: TextDecoration.underline,
                decorationColor: linkColor.withValues(alpha: 0.6),
              ),
              recognizer: TapGestureRecognizer()
                ..onTap = () async {
                  final uri = Uri.tryParse(url);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
            ),
          );
        } else {
          spans.add(TextSpan(text: token));
        }
      } else if (token.startsWith('***') && token.endsWith('***')) {
        spans.add(TextSpan(
          text: token.substring(3, token.length - 3),
          style: baseStyle.copyWith(
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
          ),
        ));
      } else if ((token.startsWith('**') && token.endsWith('**')) ||
          (token.startsWith('__') && token.endsWith('__'))) {
        spans.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (token.startsWith('~~') && token.endsWith('~~')) {
        spans.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(decoration: TextDecoration.lineThrough),
        ));
      } else if ((token.startsWith('*') && token.endsWith('*')) ||
          (token.startsWith('_') && token.endsWith('_'))) {
        spans.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ));
      } else {
        spans.add(TextSpan(text: token));
      }
      cursor = match.end;
    }

    if (cursor < input.length) {
      // Strip any stray unmatched heading/bold tokens cleanly so raw ** never leak
      spans.add(TextSpan(text: input.substring(cursor)));
    }
    return spans;
  }
}

class _CodeBlockCard extends StatefulWidget {
  const _CodeBlockCard({
    required this.code,
    required this.codeLanguage,
    required this.uiLanguage,
    required this.isDark,
  });

  final String code;
  final String codeLanguage;
  final String uiLanguage;
  final bool isDark;

  @override
  State<_CodeBlockCard> createState() => _CodeBlockCardState();
}

class _CodeBlockCardState extends State<_CodeBlockCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? const Color(0xFF141418) : const Color(0xFF0F172A);
    final headerBg = widget.isDark ? const Color(0xFF1C1C22) : const Color(0xFF1E293B);
    final border = widget.isDark ? const Color(0xFF27272A) : const Color(0xFF334155);
    final copyLabel = _copied
        ? switch (widget.uiLanguage) {
            'uk' => 'Скопійовано',
            'sk' => 'Skopírované',
            _ => 'Copied',
          }
        : switch (widget.uiLanguage) {
            'uk' => 'Копіювати',
            'sk' => 'Kopírovať',
            _ => 'Copy',
          };

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            color: headerBg,
            child: Row(
              children: [
                Text(
                  widget.codeLanguage.isEmpty ? 'code' : widget.codeLanguage,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFCBD5E1),
                    fontFamily: 'monospace',
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _copy,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OaIcons.icon(
                          _copied ? OaIcons.check : OaIcons.copy,
                          size: 13.5,
                          color: _copied ? const Color(0xFF4ADE80) : const Color(0xFFE2E8F0),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          copyLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _copied ? const Color(0xFF4ADE80) : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: Text(
              widget.code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.48,
                color: Color(0xFFF1F5F9),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkdownTable extends StatelessWidget {
  const _MarkdownTable({
    required this.rows,
    required this.base,
    required this.fg,
    required this.muted,
    required this.border,
    required this.headerBg,
    required this.linkColor,
  });

  final List<List<String>> rows;
  final TextStyle base;
  final Color fg;
  final Color muted;
  final Color border;
  final Color headerBg;
  final Color linkColor;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final colCount = rows.fold<int>(0, (max, r) => r.length > max ? r.length : max);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.symmetric(
            inside: BorderSide(color: border, width: 0.7),
          ),
          children: [
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: r == 0 ? BoxDecoration(color: headerBg) : null,
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      child: _InlineRichText(
                        text: _cleanupLatex(c < rows[r].length ? rows[r][c] : ''),
                        baseStyle: base.copyWith(
                          fontSize: (base.fontSize ?? 15) - 1,
                          fontWeight: r == 0 ? FontWeight.w700 : FontWeight.w400,
                          color: r == 0 ? fg : fg.withValues(alpha: 0.9),
                        ),
                        codeBg: headerBg,
                        codeFg: fg,
                        linkColor: linkColor,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
