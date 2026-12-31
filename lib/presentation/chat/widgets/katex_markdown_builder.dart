import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:katex/katex.dart';
import 'package:markdown/markdown.dart' as md;

/// Renders markdown LaTeX nodes with the pure-Dart KaTeX port.
/// Invalid expressions are replaced with a quiet, readable fallback.
class KatexMarkdownElementBuilder extends MarkdownElementBuilder {
  final TextStyle? textStyle;
  const KatexMarkdownElementBuilder({this.textStyle});

  @override
  bool isBlockElement() => true;

  @override
  Widget visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final source = element.textContent.trim();
    if (source.isEmpty) return const SizedBox.shrink();
    final explicitDisplay = element.attributes['displayMode'] == 'true' ||
        element.attributes['display-mode'] == 'true' ||
        element.attributes['display'] == 'true';
    final display = explicitDisplay || source.length > 76 || source.contains(r'\\begin{');
    final style = textStyle ?? preferredStyle;
    final math = Math(
      source,
      displayMode: display,
      fontSize: style?.fontSize ?? 15.5,
      color: style?.color ?? Colors.black87,
      throwOnError: false,
      onError: (context, error) => const Text(
        'Formule non prise en charge',
        style: TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
      ),
    );
    if (!display) return math;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Align(
        alignment: Alignment.center,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: math,
        ),
      ),
    );
  }
}
