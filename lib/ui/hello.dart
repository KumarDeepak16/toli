import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/usage.dart';
import 'about.dart';
import 'art.dart';
import 'buddy.dart';
import 'kit.dart';
import 'theme.dart';
import 'update.dart';

/// What Toli has to say on the home screen, one thing at a time and never over a game, a room
/// or another sheet: an update, what is counted, a message from us, and later a wish for stars.
Future<void> sayHello(BuildContext context) async {
  bool free() => context.mounted && currentRoom.value == null && (ModalRoute.of(context)?.isCurrent ?? false);
  if (free()) await offerUpdate(context);
  if (Usage.url.isNotEmpty && !Usage.told && free()) {
    if (!context.mounted) return;
    await showCounting(context);
    unawaited(Usage.send());
    return;
  }
  if (Usage.letters.value.firstOrNull case final l? when free()) {
    if (!context.mounted) return;
    Usage.read(l);
    return showLetter(context, l);
  }
  if (Stars.due && free()) {
    if (!context.mounted) return;
    Stars.later();
    return showStars(context);
  }
}

/// All that goes out, and all that never does, before anything is switched on. Keep it true to [Usage].
Future<void> showCounting(BuildContext context) => sheet<void>(
  context,
  (c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Center(child: LiveIcon(size: 92)),
      const SizedBox(height: 14),
      Text('Help Toli grow', textAlign: TextAlign.center, style: T.display(28)),
      const SizedBox(height: 4),
      Text(
        'A small hello to its maker, once in a while. This is all of it.',
        textAlign: TextAlign.center,
        style: T.body(16, color: C.dim),
      ),
      for (final (title, icon, color, words) in const [
        (
          'Goes along',
          SolarIconsBold.checkCircle,
          C.green,
          ['Player name', 'Country', 'Play time', 'Which games', 'Phone model', 'App and Android version', 'A random id'],
        ),
        ('Never', SolarIconsBold.closeCircle, C.coral, ['Chats', 'Voice', 'Drawings', 'Friends', 'Contacts', 'Photos', 'Location']),
      ]) ...[
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 7),
            Text(title, style: T.body(15.5, weight: 700, height: 1.1)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final w in words)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: C.tint(color, .86), borderRadius: BorderRadius.circular(16)),
                child: Text(w, style: T.body(14.5, weight: 600, height: 1.1)),
              ),
          ],
        ),
      ],
      const SizedBox(height: 20),
      for (final (yes, label) in const [(true, 'Fine by me'), (false, 'No, keep it off')]) ...[
        Pill(
          label,
          color: yes ? C.sun : C.paper,
          onTap: () {
            store
              ..setFlag('usage on', yes)
              ..setFlag('usage told', true);
            Navigator.pop(c);
          },
        ),
        const SizedBox(height: 10),
      ],
      Text(
        'A new phone is counted once, without a name. All else waits for your yes, and Settings turns it off.',
        textAlign: TextAlign.center,
        style: T.body(14, color: C.dim),
      ),
    ],
  ),
);

Future<void> showLetter(BuildContext context, Letter l) => sheet<void>(
  context,
  (c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Center(child: Prop('logo', size: 112)),
      const SizedBox(height: 8),
      Text(l.title.isEmpty ? 'A note from Toli' : l.title, textAlign: TextAlign.center, style: T.display(27)),
      const SizedBox(height: 8),
      Text(
        l.text,
        textAlign: TextAlign.center,
        style: T.body(17, color: C.dim),
      ),
      const SizedBox(height: 22),
      if (l.link case final to?) ...[
        Pill(
          'Open ${to.host}',
          onTap: () {
            Navigator.pop(c);
            openLink('$to');
          },
        ),
        const SizedBox(height: 10),
      ],
      Pill(l.link == null ? 'Got it' : 'Close', color: l.link == null ? C.sun : C.paper, onTap: () => Navigator.pop(c)),
    ],
  ),
);

/// When to ask for stars: only people who come back, three times at most, never again after an answer.
abstract final class Stars {
  static const days = 4, matches = 5, again = 7;

  static bool get due {
    final u = store.usage, asked = u['asked'] as int? ?? 0, at = u['asked at'] as int? ?? 0;
    if (u['rated'] == true || asked >= 3 || (store.profile?.played ?? 0) < matches) return false;
    return Usage.visits >= (asked == 0 ? days : at + again);
  }

  static void later() => store.usage = {...store.usage, 'asked': (store.usage['asked'] as int? ?? 0) + 1, 'asked at': Usage.visits};
  static void done() => store.usage = {...store.usage, 'rated': true};
}

Future<void> showStars(BuildContext context) => sheet<void>(context, (_) => const _Stars());

class _Stars extends StatefulWidget {
  const _Stars();
  @override
  State<_Stars> createState() => _StarsState();
}

class _StarsState extends State<_Stars> {
  final _text = TextEditingController(), _mail = TextEditingController();
  int _n = 0;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _mail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final mail = _email(_mail);
    if (mail == null) return;
    setState(() => _busy = true);
    final ok = await Usage.rate(_n, _text.text.trim(), mail);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return toast('Could not send it. Try again in a while', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    Stars.done();
    Navigator.pop(context);
    toast('Thank you, that helps', icon: SolarIconsBold.checkCircle, color: C.green);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Buddy(
          store.profile!.look,
          size: 116,
          disc: false,
          mood: _n == 0
              ? Mood.idle
              : _n > 3
              ? Mood.cheer
              : _n == 3
              ? Mood.happy
              : Mood.sad,
        ),
      ),
      const SizedBox(height: 6),
      Text('How do you like Toli?', textAlign: TextAlign.center, style: T.display(27)),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 1; i <= 5; i++)
            Tap(
              sound: 'pop',
              label: '$i of 5 stars',
              onTap: () => setState(() => _n = i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                child: AnimatedScale(
                  scale: i <= _n ? 1 : .86,
                  duration: Ease.base,
                  curve: Ease.pop,
                  child: Icon(i <= _n ? SolarIconsBold.star : SolarIconsOutline.star, size: 42, color: i <= _n ? C.sun : C.dim),
                ),
              ),
            ),
        ],
      ),
      if (_n > 0) ...[
        if (Usage.url.isNotEmpty) ...[
          const SizedBox(height: 10),
          TextField(controller: _text, maxLength: 500, minLines: 2, maxLines: 4, style: T.body(16), decoration: _box('What should be better?')),
          const SizedBox(height: 10),
          TextField(
            controller: _mail,
            maxLength: 80,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            style: T.body(16),
            decoration: _box('Email, only if you want a reply'),
          ),
          const SizedBox(height: 14),
          Pill('Send', busy: _busy, onTap: _busy ? null : _send),
        ],
        const SizedBox(height: 10),
        Pill(
          'Give Toli a star on GitHub',
          color: Usage.url.isEmpty ? C.sun : C.paper,
          onTap: () {
            if (Usage.url.isEmpty) Stars.done();
            openLink(repo);
          },
        ),
      ],
      const SizedBox(height: 10),
      Pill('Not now', color: C.paper, onTap: () => Navigator.pop(context)),
    ],
  );
}

InputDecoration _box(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: T.body(16, color: C.dim),
  counterText: '',
  filled: true,
  fillColor: C.mist,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
  contentPadding: const EdgeInsets.all(16),
);

/// What was typed, empty is fine. Null after saying what is wrong with it.
String? _email(TextEditingController c) {
  final mail = c.text.trim();
  if (mail.isEmpty || RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(mail)) return mail;
  toast('That email looks wrong. Fix it, or leave it empty', icon: SolarIconsOutline.dangerCircle, color: C.coral);
  return null;
}

/// From Settings: an idea, a problem, or something nice, straight to the maker.
Future<void> showFeedback(BuildContext context) => sheet<void>(context, (_) => const _Feedback());

class _Feedback extends StatefulWidget {
  const _Feedback();
  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  static const _kinds = ['idea', 'problem', 'nice'];
  static const _asks = ['What should Toli have?', 'What went wrong, and in which game?', 'What do you like?'];
  final _text = TextEditingController(), _mail = TextEditingController();
  int _kind = 0;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _mail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim(), mail = _email(_mail);
    if (mail == null) return;
    if (text.isEmpty) return toast('Write a few words first', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    setState(() => _busy = true);
    final ok = await Usage.feedback(_kinds[_kind], text, mail);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return toast('Could not send it. Try again in a while', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    Navigator.pop(context);
    toast('Got it. Thank you', icon: SolarIconsBold.checkCircle, color: C.green);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Tell us', style: T.display(28)),
      Text('It goes straight to the maker of Toli, with your player name.', style: T.body(16, color: C.dim)),
      const SizedBox(height: 16),
      Choice(const ['Idea', 'Problem', 'Love it'], _kind, (i) => setState(() => _kind = i)),
      const SizedBox(height: 12),
      TextField(
        controller: _text,
        maxLength: 1000,
        minLines: 4,
        maxLines: 7,
        textCapitalization: TextCapitalization.sentences,
        style: T.body(16),
        decoration: _box(_asks[_kind]),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _mail,
        maxLength: 80,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        style: T.body(16),
        decoration: _box('Email, only if you want a reply'),
      ),
      const SizedBox(height: 16),
      Pill('Send', busy: _busy, onTap: _busy ? null : _send),
    ],
  );
}
