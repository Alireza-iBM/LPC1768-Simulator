import 'package:flutter/material.dart';

import '../core/models/project_model.dart';
import 'persian.dart';

class LanguageScope extends InheritedWidget {
  final ValueChanged<String> change;
  final ValueChanged<ProjectModel> remember;
  const LanguageScope({
    super.key,
    required this.change,
    required this.remember,
    required super.child,
  });
  static LanguageScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>()!;
  @override
  bool updateShouldNotify(LanguageScope oldWidget) =>
      oldWidget.change != change;
}

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key});
  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
    segments: const [
      ButtonSegment(value: 'en', label: Text('English')),
      ButtonSegment(
        value: 'fa',
        label: Text('فارسی', textDirection: TextDirection.rtl),
      ),
    ],
    selected: {Localizations.localeOf(context).languageCode},
    onSelectionChanged: (v) => LanguageScope.of(context).change(v.single),
  );
}

class LanguageChoice extends StatelessWidget {
  const LanguageChoice({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.language,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 18),
              Text(
                'LPC1768 Simulator',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text('Choose your language  /  زبان خود را انتخاب کنید'),
              const SizedBox(height: 24),
              Wrap(
                spacing: 16,
                children: [
                  for (final code in ['fa', 'en'])
                    FilledButton(
                      onPressed: () => LanguageScope.of(context).change(code),
                      child: Text(code == 'fa' ? 'فارسی' : 'English'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

String tr(BuildContext context, String value) =>
    Localizations.localeOf(context).languageCode == 'fa'
    ? persian(value)
    : value;

class UiText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  const UiText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
  });
  @override
  Widget build(BuildContext context) {
    final value = tr(context, data);
    return Text(
      value,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
      textDirection: RegExp(r'[\u0600-\u06ff]').hasMatch(value)
          ? TextDirection.rtl
          : TextDirection.ltr,
    );
  }
}
