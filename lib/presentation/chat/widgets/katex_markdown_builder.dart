import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:katex/katex.dart';
import 'package:flutter_math_fork/flutter_math.dart' as flutter_math;
import 'package:markdown/markdown.dart' as md;

/// KaTeX-backed renderer for the latex nodes emitted by flutter_markdown_latex.
class KatexMarkdownElementBuilder extends MarkdownElementBuilder {
  final TextStyle? textStyle;
  KatexMarkdownElementBuilder({this.textStyle});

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
      // KaTeX ne connaît pas toutes les commandes LaTeX : on essaie un second moteur.
      onError: (context, error) => _FlutterMathFallback(
        source: source,
        display: display,
        color: style?.color ?? Colors.black87,
        fontSize: style?.fontSize ?? 15.5,
      ),
    );
    final scrollable = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.antiAlias,
      child: math,
    );

    if (!isBlock) {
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


/// Second moteur de rendu utilisé lorsque KaTeX échoue.
/// Si ce moteur échoue également, le LaTeX brut reste visible.
class _FlutterMathFallback extends StatelessWidget {
  final String source;
  final bool display;
  final Color color;
  final double fontSize;

  const _FlutterMathFallback({
    required this.source,
    required this.display,
    required this.color,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return flutter_math.Math.tex(
      source,
      mathStyle: display
          ? flutter_math.MathStyle.display
          : flutter_math.MathStyle.text,
      textStyle: TextStyle(
        color: color,
        fontSize: fontSize,
      ),
      onErrorFallback: (error) => SelectableText(
        source,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}
