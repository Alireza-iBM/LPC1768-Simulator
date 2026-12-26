import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'language.dart';

Future<void> openExternalLink(BuildContext context, Uri url) async {
  try {
    if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
  } catch (error) {
    debugPrint('External link: $error');
  }
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: UiText('Could not open the link.')),
    );
  }
}

class ContactLink extends StatelessWidget {
  const ContactLink({
    required this.label,
    required this.address,
    required this.url,
    required this.icon,
    super.key,
  });

  final String label;
  final String address;
  final Uri url;
  final FaIconData icon;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: address));
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: UiText('Address copied.')));
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      TextButton(
        onPressed: () => openExternalLink(context, url),
        child: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FaIcon(icon, size: 15),
            UiText(label, softWrap: true),
            const Icon(Icons.open_in_new, size: 14),
          ],
        ),
      ),
      IconButton(
        tooltip: tr(context, 'Copy address'),
        icon: const Icon(Icons.content_copy, size: 18),
        onPressed: () => _copy(context),
      ),
      IconButton(
        tooltip: tr(context, 'Show QR code'),
        icon: const Icon(Icons.qr_code, size: 20),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => _ContactQrDialog(link: this),
        ),
      ),
    ],
  );
}

class _ContactQrDialog extends StatefulWidget {
  const _ContactQrDialog({required this.link});
  final ContactLink link;

  @override
  State<_ContactQrDialog> createState() => _ContactQrDialogState();
}

class _ContactQrDialogState extends State<_ContactQrDialog> {
  double _size = 0.6;

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final width = (MediaQuery.sizeOf(context).width - 128).clamp(1.0, 360.0);
    final size = width * (.45 + _size * .55);
    return AlertDialog(
      title: UiText(link.label),
      scrollable: true,
      content: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: size,
              child: QrImageView(
                key: ValueKey(link.url),
                data: link.url.toString(),
                size: size,
                padding: EdgeInsets.all(size * .12),
                backgroundColor: Colors.white,
                semanticsLabel: tr(context, 'QR code'),
              ),
            ),
            Slider(
              value: _size,
              semanticFormatterCallback: (value) => '${(value * 100).round()}%',
              onChanged: (value) => setState(() => _size = value),
            ),
            SelectableText(link.address, textDirection: TextDirection.ltr),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => link._copy(context),
          icon: const Icon(Icons.content_copy),
          label: const UiText('Copy address'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Close'),
        ),
      ],
    );
  }
}

class CommunityNoticeContent extends StatelessWidget {
  const CommunityNoticeContent({super.key});

  static final _telegram = Uri.parse('https://t.me/FHPardazan');
  static final _repository = Uri.parse(
    'https://github.com/Alireza-iBM/LPC1768-Simulator',
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const UiText('Welcome to LPC1768 Simulator.'),
      const UiText('Sponsored by Farahoosh Pardazan'),
      ContactLink(
        label: 'Telegram channel',
        address: _telegram.toString(),
        url: _telegram,
        icon: FontAwesomeIcons.telegram,
      ),
      ContactLink(
        label: 'GitHub repository',
        address: _repository.toString(),
        url: _repository,
        icon: FontAwesomeIcons.github,
      ),
    ],
  );
}

class CommunityLinksCard extends StatelessWidget {
  const CommunityLinksCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.tertiaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.tertiary),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: colors.onTertiaryContainer),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiText(
                'Community links',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.onTertiaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const CommunityNoticeContent(),
            ],
          ),
        ),
      ),
    );
  }
}
