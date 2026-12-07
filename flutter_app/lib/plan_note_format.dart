import 'dart:convert';
import 'package:flutter/material.dart';

const _heading = TextStyle(
    color: Color(0xff073763),
    fontWeight: FontWeight.bold,
    decoration: TextDecoration.underline);
const _italic = TextStyle(fontStyle: FontStyle.italic);
const _notice = TextStyle(
    color: Color(0xff274e13),
    fontWeight: FontWeight.bold,
    fontStyle: FontStyle.italic);
const _blue = Color(0xff0000ff);

class _ContactLink extends TextSpan {
  const _ContactLink(String text, this.href)
      : super(
            text: text,
            style: const TextStyle(
                color: Color(0xff1155cc),
                decoration: TextDecoration.underline));
  final String href;
}

String? _contactHref(String label, String value) {
  final contact = value.trim();
  if (label == 'Phone:') {
    final number = contact.replaceAll(RegExp(r'[\s().-]'), '');
    return RegExp(r'^\+?\d+$').hasMatch(number) ? 'tel:$number' : null;
  }
  if (label == 'Email:') {
    if (!RegExp(r'^[^\s@<>?#]+@[^\s@<>?#]+\.[^\s@<>?#]+$').hasMatch(contact)) {
      return null;
    }
    return Uri(scheme: 'mailto', path: contact).toString();
  }
  final uri =
      Uri.tryParse(contact.startsWith('www.') ? 'https://$contact' : contact);
  return uri != null &&
          {'https', 'http'}.contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? uri.toString()
      : null;
}

// Both the editor and Gmail use the same styled runs of the current draft.
Iterable<TextSpan> _runs(String text) sync* {
  TextStyle section = const TextStyle();
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (i > 0) yield const TextSpan(text: '\n');
    final label = RegExp(r'^(Client name:|Doctor:|Clinic name:|Requirement:)')
        .firstMatch(line);
    if (label != null) {
      yield TextSpan(text: label.group(0), style: _heading);
      yield TextSpan(text: line.substring(label.end));
      continue;
    }
    var style = section;
    if (line.isEmpty) {
      section = const TextStyle();
    } else if (['ALIGNERS', 'TOTAL TRAYS', 'TREATMENT DURATION']
        .contains(line)) {
      style = _heading;
      section = line == 'TREATMENT DURATION' ? _italic : const TextStyle();
    } else if (line == 'Clinical notes:') {
      style = _heading.copyWith(color: Colors.red, fontStyle: FontStyle.italic);
      section = _italic;
    } else if (line == 'Production notes:') {
      style = _notice.copyWith(decoration: TextDecoration.underline);
      section = _notice;
    } else if (line.contains('Upper templates:') ||
        line.contains('Lower templates:')) {
      style = _heading.copyWith(
          decoration: TextDecoration.none, fontStyle: FontStyle.italic);
    } else if (line.startsWith('Refinement aligners')) {
      style = _notice.copyWith(color: _blue);
    } else if (line.startsWith('Please review the video')) {
      style = const TextStyle(fontWeight: FontWeight.bold);
    } else if (line == 'V-Clear Aligners Pvt Ltd') {
      style = const TextStyle(color: _blue);
    } else if (line.startsWith('Disclaimer:')) {
      style = const TextStyle(fontSize: 11);
    } else if (line.startsWith('Go Green:')) {
      style = _italic.copyWith(color: const Color(0xff38761d));
    }
    final contact = RegExp(r'^(Phone:\s*|Email:\s*|(?=www\.|https?://))(.+)$')
        .firstMatch(line);
    if (contact != null) {
      yield TextSpan(text: contact.group(1));
      final value = contact.group(2)!;
      final href = _contactHref(contact.group(1)!.trim(), value);
      yield href == null ? TextSpan(text: value) : _ContactLink(value, href);
    } else {
      yield TextSpan(text: line, style: style);
    }
  }
}

String planNoteHtml(String text) {
  final body =
      StringBuffer('<div style="font-family:Arial,sans-serif;color:#222222">');
  for (final run in _runs(text)) {
    final value = run.text!;
    if (value == '\n') {
      body.write('<br>');
      continue;
    }
    final style = run.style;
    final color = style?.color?.toARGB32();
    final css = [
      if (color != null) 'color:#${color.toRadixString(16).substring(2)}',
      if (style?.fontWeight == FontWeight.bold) 'font-weight:bold',
      if (style?.fontStyle == FontStyle.italic) 'font-style:italic',
      if (style?.decoration == TextDecoration.underline)
        'text-decoration:underline',
      if (style?.fontSize != null) 'font-size:${style!.fontSize}px',
      'white-space:pre-wrap',
    ].join(';');
    final content = htmlEscape.convert(value);
    if (run is _ContactLink) {
      final href = const HtmlEscape(HtmlEscapeMode.attribute).convert(run.href);
      body.write('<a href="$href" style="$css">$content</a>');
    } else {
      body.write('<span style="$css">$content</span>');
    }
  }
  return (body..write('</div>')).toString();
}

class PlanNoteController extends TextEditingController {
  PlanNoteController({required super.text});

  @override
  TextSpan buildTextSpan(
      {required BuildContext context,
      TextStyle? style,
      required bool withComposing}) {
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super
          .buildTextSpan(context: context, style: style, withComposing: true);
    }
    return TextSpan(style: style, children: _runs(text).toList());
  }
}
