import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:katex/katex.dart';
import 'package:markdown/markdown.dart' as md;

/// KaTeX-backed renderer for the latex nodes emitted by flutter_markdown_latex.
class KatexMarkdownElementBuilder extends MarkdownElementBuilder {
  final TextStyle? textStyle;
  const KatexMarkdownElementBuilder({this.textStyle});

  @override
  Widget visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final source = element.textContent.trim();
    if (source.isEmpty) return const SizedBox.shrink();

    final mathStyle = element.attributes['MathStyle'];
    final isBlock = element.attributes['isBlock'] == 'true';
    final display = mathStyle == 'display' || isBlock || source.length > 76;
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
    final scrollable = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.antiAlias,
      child: math,
    );

    if (!display && !isBlock) {
      return Text.rich(TextSpan(children: [
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: scrollable),
      ]));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Align(alignment: Alignment.center, child: scrollable),
    );
  }
}
