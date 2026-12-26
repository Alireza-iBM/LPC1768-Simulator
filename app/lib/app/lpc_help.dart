import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'language.dart';
import 'user_settings.dart';

const _helpAsset = 'assets/help/lpc17xx_help.json';
const _manualAsset = 'assets/help/UM10360.pdf';

typedef _HelpEntry = ({String title, String text});
typedef _HelpContent = ({List<_HelpEntry> tutorial, List<_HelpEntry> faq});

Future<_HelpContent> _loadHelp(String language) async {
  final translations =
      jsonDecode(await rootBundle.loadString(_helpAsset)) as Map;
  final content = (translations[language] ?? translations['en']) as Map;
  List<_HelpEntry> read(String key) => [
    for (final entry in content[key] as List)
      (title: entry['title'] as String, text: entry['text'] as String),
  ];
  return (tutorial: read('tutorial'), faq: read('faq'));
}

void _helpError(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: UiText(message)));
}

Future<void> _openManual(BuildContext context) async {
  try {
    final bundle = p.dirname(Platform.resolvedExecutable);
    var file = File(p.join(bundle, 'data', 'flutter_assets', _manualAsset));
    if (!await file.exists()) {
      final pdf = await rootBundle.load(_manualAsset);
      final folder = await Directory.systemTemp.createTemp('lpc1768-manual-');
      file = File(p.join(folder.path, 'UM10360.pdf'));
      await file.writeAsBytes(
        pdf.buffer.asUint8List(pdf.offsetInBytes, pdf.lengthInBytes),
      );
    }
    if (await launchUrl(file.uri, mode: LaunchMode.externalApplication)) return;
  } catch (error) {
    debugPrint('LPC17xx manual: $error');
  }
  if (context.mounted) _helpError(context, 'Could not open the LPC17xx PDF.');
}

Future<void> showLpcTutorial(
  BuildContext context, {
  UserSettings? settings,
}) async {
  final language = Localizations.localeOf(context).languageCode;
  late final _HelpContent help;
  try {
    help = await _loadHelp(language);
  } catch (error) {
    debugPrint('LPC17xx help: $error');
    if (context.mounted) _helpError(context, 'Could not load LPC17xx help.');
    return;
  }
  if (!context.mounted || help.tutorial.isEmpty) return;
  final completed = await showDialog<bool>(
    context: context,
    builder: (_) => _ManualTutorial(help.tutorial),
  );
  if (context.mounted) {
    try {
      settings?.setTutorial(
        completed == true ? TutorialState.completed : TutorialState.skipped,
      );
    } catch (error) {
      debugPrint('LPC17xx tutorial preferences: $error');
      _helpError(
        context,
        'Settings could not be saved. Changes may be lost on exit.',
      );
    }
  }
}

class _ManualTutorial extends StatefulWidget {
  const _ManualTutorial(this.steps);
  final List<_HelpEntry> steps;

  @override
  State<_ManualTutorial> createState() => _ManualTutorialState();
}

class _ManualTutorialState extends State<_ManualTutorial> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final last = _index == widget.steps.length - 1;
    return AlertDialog(
      title: const UiText('LPC17xx manual tutorial'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_index + 1} / ${widget.steps.length}',
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(height: 8),
            Text(step.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(step.text),
            const SizedBox(height: 12),
            const _OpenPdfButton(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const UiText('Close tutorial'),
        ),
        if (_index > 0)
          TextButton(
            onPressed: () => setState(() => _index--),
            child: const UiText('Previous step'),
          ),
        FilledButton(
          onPressed: last
              ? () => Navigator.pop(context, true)
              : () => setState(() => _index++),
          child: UiText(last ? 'Finish tutorial' : 'Next step'),
        ),
      ],
    );
  }
}

class _OpenPdfButton extends StatelessWidget {
  const _OpenPdfButton();

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => _openManual(context),
    icon: const Icon(Icons.picture_as_pdf_outlined),
    label: const UiText('Open UM10360 PDF'),
  );
}

class LpcHelpCard extends StatefulWidget {
  const LpcHelpCard({this.settings, super.key});
  final UserSettings? settings;

  @override
  State<LpcHelpCard> createState() => _LpcHelpCardState();
}

class _LpcHelpCardState extends State<LpcHelpCard> {
  String? _language;
  late Future<_HelpContent> _help;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (_language == language) return;
    _language = language;
    _help = _loadHelp(language);
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText('LPC17xx help', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const UiText('NXP UM10360 · LPC176x/5x · Rev. 4.1'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              const _OpenPdfButton(),
              FilledButton.tonalIcon(
                onPressed: () =>
                    showLpcTutorial(context, settings: widget.settings),
                icon: const Icon(Icons.school_outlined),
                label: const UiText('Start tutorial'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          UiText(
            'Frequently asked questions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          FutureBuilder<_HelpContent>(
            future: _help,
            builder: (context, snapshot) {
              if (snapshot.hasError)
                return const UiText('Could not load LPC17xx help.');
              final content = snapshot.data;
              if (content == null) return const LinearProgressIndicator();
              return Column(
                children: [
                  for (final entry in content.faq)
                    ExpansionTile(
                      key: PageStorageKey(entry.title),
                      tilePadding: EdgeInsets.zero,
                      title: Text(entry.title),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      childrenPadding: const EdgeInsets.only(bottom: 12),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(entry.text),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
