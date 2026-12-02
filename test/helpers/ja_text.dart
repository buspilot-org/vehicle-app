import 'package:buspilot_vehicle/src/l10n/ja_phrases.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The app's Japanese texts have invisible word joiners between the
/// characters of a phrase (vehicle-app#25), so find.text('乗務を始める')
/// would miss them. These finders compare without the joiners, like
/// find.text and find.textContaining (Text and EditableText), in any language.
Finder findText(String text) => _find((s) => s == text, 'text "$text"');

Finder findTextContaining(Pattern pattern) => _find((s) => s.contains(pattern), 'text containing $pattern');

/// find.widgetWithText for the texts above.
Finder findWidgetWithText(Type type, String text) => find.ancestor(of: findText(text), matching: find.byType(type));

Finder _find(bool Function(String) test, String description) => find.byWidgetPredicate((w) {
  final s = switch (w) {
    Text(:final data, :final textSpan) => data ?? textSpan?.toPlainText(),
    EditableText(:final controller) => controller.text,
    _ => null,
  };
  return s != null && test(s.replaceAll(wordJoiner, ''));
}, description: description);
