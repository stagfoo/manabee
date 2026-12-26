/// Reading direction, speech speed, online search, and where the data
/// comes from; links to the website, privacy policy, feedback and
/// manifesto.
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/speech.dart';
import '../theme.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.library(context);
    final s = lib.settings;
    return GridScaffold(
      onBack: () => Navigator.maybePop(context),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Settings', style: T.headlineLg),
          const SizedBox(height: 16),
          _Card(
            children: [
              SwitchListTile(
                value: s.rightToLeft,
                onChanged: (v) {
                  s.rightToLeft = v;
                  lib.changed();
                },
                title: Text('Right-to-left pages', style: T.bodyLg),
                subtitle: Text(
                  'Swipe right for the next page, as in a printed manga.',
                  style: T.bodyMd.copyWith(color: C.textDim),
                ),
              ),
              ListTile(
                title: Text(
                  'New flash cards per day: ${s.newPerDay}',
                  style: T.bodyLg,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Slider(
                      value: s.newPerDay.toDouble(),
                      min: 0,
                      max: 50,
                      divisions: 10,
                      label: '${s.newPerDay}',
                      onChanged: (v) {
                        s.newPerDay = v.round();
                        lib.changed();
                      },
                    ),
                    Text(
                      'Across every deck. Each new card turns into about ten '
                      'reviews over the next months — keep it low if '
                      'reviews pile up.',
                      style: T.bodyMd.copyWith(color: C.textDim, fontSize: 12),
                    ),
                  ],
                ),
              ),
              ListTile(
                title: Text('Speech speed', style: T.bodyLg),
                subtitle: Slider(
                  value: s.speechRate,
                  min: 0.2,
                  max: 0.8,
                  divisions: 6,
                  label: s.speechRate.toStringAsFixed(2),
                  onChanged: (v) {
                    s.speechRate = v;
                    Speech.instance.setRate(v);
                    lib.changed();
                  },
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.volume_up_outlined, color: C.text),
                  onPressed: () async {
                    final problem = await Speech.instance.say(
                      'こんにちは、漫画を読みましょう',
                    );
                    if (problem != null && context.mounted) {
                      toast(context, problem);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('ONLINE', style: T.monoSm),
          const SizedBox(height: 8),
          _Card(
            children: [
              SwitchListTile(
                value: s.onlineSearch,
                onChanged: (v) {
                  s.onlineSearch = v;
                  lib.changed();
                },
                title: Text('Search in English online', style: T.bodyLg),
                subtitle: Text(
                  'Sends the English you type to jisho.org to find the '
                  'Japanese word. Off: nothing leaves your phone, and '
                  'Japanese lookups still work offline.',
                  style: T.bodyMd.copyWith(color: C.textDim),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('MANABEE', style: T.monoSm),
          const SizedBox(height: 8),
          const _Card(
            children: [
              _Link('Manabee website', 'stagfoo.com/manabee', siteUrl),
              _Link(
                'Send feedback',
                'Opens a form in your browser',
                feedbackUrl,
              ),
              _Link('Privacy policy', 'Opens in your browser', privacyUrl),
              _Link(
                'The Stagfoo manifesto',
                'How these apps are made',
                manifestoUrl,
              ),
              _Link(
                'More Stagfoo apps',
                'Small, private apps from the same maker',
                shelfUrl,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('ABOUT', style: T.monoSm),
          const SizedBox(height: 8),
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'OCR runs on the device with Google ML Kit (Japanese model). '
                  'The dictionary is JMdict, built into the app and fully '
                  'offline — © the Electronic Dictionary Research and '
                  'Development Group, CC BY-SA 4.0 — with JLPT levels from '
                  'open-anki-jlpt-decks (MIT). Searching by English meaning '
                  'goes to jisho.org, only with Search in English online '
                  'switched on.\n\n'
                  'Kanji Chain builds kanji from KanjiVG (© Ulrich Apel, '
                  'CC BY-SA 3.0) with meanings and readings from KANJIDIC '
                  '(EDRDG, CC BY-SA 4.0).\n\n'
                  'How often a word is said (the ●●●●○ rating, and the '
                  'order of dictionary results) is counted over every '
                  'native-speaker sentence on Tatoeba.\n\n'
                  'Sentence shadowing uses sentences from Tatoeba '
                  '(tatoeba.org), CC BY 2.0 FR — written by native '
                  'speakers, each shown with its author and number.\n\n'
                  'Audio is your phone\'s own text-to-speech voices.\n\n'
                  'Fonts: Outfit and Space Mono, SIL Open Font Licence 1.1.\n\n'
                  'Your manga, bubbles and words never leave this device.',
                  style: T.bodyMd.copyWith(color: C.textDim),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const siteUrl = 'https://stagfoo.com/manabee';
const privacyUrl = 'https://stagfoo.com/manabee/privacy';
const feedbackUrl = 'https://stagfoo.com/manabee/feedback';
const manifestoUrl = 'https://stagfoo.com/manifesto/';

/// The app shelf (tk-9ca9).
const shelfUrl = 'https://stagfoo.com/apps/';

/// A row that opens [url] in the browser, marked with the external-link
/// icon so it's clear the app hands over to the web.
class _Link extends StatelessWidget {
  const _Link(this.title, this.subtitle, this.url);

  final String title;
  final String subtitle;
  final String url;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title, style: T.bodyLg),
    subtitle: Text(subtitle, style: T.bodyMd.copyWith(color: C.textDim)),
    trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: C.text),
    onTap: () async {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) {
        toast(context, 'No browser found. Visit $url');
      }
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  // A Material, not a coloured box, so a row's tap ripple shows on it.
  Widget build(BuildContext context) => Material(
    color: C.surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: C.border),
    ),
    child: Column(children: children),
  );
}
