import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/usage.dart';
import '../main.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'home.dart';
import 'kit.dart';
import 'theme.dart';

const _nicknames = [
  'CaptainNap', 'DiscoPotato', 'SirClicks', 'TurboToast', 'SneakySocks', 'PixelPickle', 'LazyRocket', //
  'BossNoodle', 'LoudPenguin', 'MangoNinja', 'WifiWizard', 'TinyThunder', 'LateAgain', 'LuckyMuffin',
];

enum _Part { who, colour, eyes, mouth, top }

/// Swipe the character, tap its parts, or let the dice decide.
class ProfileEdit extends StatefulWidget {
  const ProfileEdit({super.key, this.first = false});
  final bool first;
  @override
  State<ProfileEdit> createState() => _ProfileEditState();
}

class _ProfileEditState extends State<ProfileEdit> {
  late final _name = TextEditingController(text: store.profile?.name ?? '');
  late List<int> _look = [
    ...(store.profile?.look ?? const [dumbo, 3, 0, 1, 0]),
  ];
  late final _pages = PageController(viewportFraction: .58, initialPage: _look[0]);
  final _rail = ScrollController();
  _Part _part = _Part.who;
  Mood _mood = Mood.idle;
  Timer? _calm;

  /// True while a tap or the dice moves the pages, so pages passing by on the
  /// way are not mistaken for a choice.
  bool _driving = false, _spinning = false;
  int _burst = 0;

  @override
  void dispose() {
    _calm?.cancel();
    _name.dispose();
    _pages.dispose();
    _rail.dispose();
    super.dispose();
  }

  /// Only parts that really change this character are offered.
  List<_Part> get _parts => [_Part.who, _Part.colour, if (_look[0] != shapeCount + 7) _Part.eyes, _Part.mouth, if (isShape(_look)) _Part.top];

  void _react(Mood m) {
    _calm?.cancel();
    _mood = m;
    _calm = Timer(const Duration(milliseconds: 900), () => mounted ? setState(() => _mood = Mood.idle) : null);
  }

  void _set(int i, int v) => setState(() {
    _look = [..._look]..[i] = v;
    if (!_parts.contains(_part)) _part = _Part.who;
    // Eyes and mouth must be seen as chosen, so no mood hides them.
    if (i == 0 || i == 1 || i == 4) _react(Mood.happy);
  });

  Future<void> _goTo(int body) async {
    _set(0, body);
    _driving = true;
    await _pages.animateToPage(body, duration: Calm.on.value ? const Duration(milliseconds: 1) : const Duration(milliseconds: 420), curve: Ease.out);
    _driving = false;
  }

  /// The dice: a quick slot machine, then a surprise.
  Future<void> _surprise() async {
    if (_spinning) return;
    final rng = Random();
    setState(() => _spinning = _driving = true);
    Sound.play('roll');
    final steps = Calm.on.value ? 1 : 9;
    for (var i = 1; i <= steps && mounted; i++) {
      final next = randomLook(rng);
      if (next[0] == _look[0]) next[0] = (next[0] + 1) % bodyCount;
      setState(() {
        _look = next;
        _mood = i == steps ? Mood.cheer : Mood.shock;
      });
      if (_pages.hasClients) _pages.jumpToPage(next[0]);
      Buzz.light();
      await Future<void>.delayed(Duration(milliseconds: 60 + i * i * 4));
    }
    if (!mounted) return;
    Sound.play('win', .5);
    Buzz.solid();
    setState(() {
      _spinning = _driving = false;
      _burst++;
      if (!_parts.contains(_part)) _part = _Part.who;
      if (_name.text.trim().isEmpty || _nicknames.contains(_name.text)) _name.text = _nicknames[rng.nextInt(_nicknames.length)];
      _react(Mood.cheer);
    });
  }

  void _save() {
    final name = cleanName(_name.text);
    if (name == null) {
      Buzz.bad();
      Sound.play('error');
      setState(() => _react(Mood.shock));
      return toast('Give it a name first, or tap the dice', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    store.saveProfile(name, _look);
    if (!widget.first) return Navigator.pop(context);
    Sound.play('join');
    Navigator.of(context).pushReplacement(screen<void>(const Home()));
    WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
  }

  @override
  Widget build(BuildContext context) {
    final color = lookColor(_look), typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final who = isShape(_look) ? shapeNames[_look[0]] : peopleNames[_look[0] - shapeCount];
    return Scaffold(
      body: Backdrop(
        color,
        strong: true,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        if (!widget.first) Dot(SolarIconsOutline.altArrowLeft, 'Back', onTap: () => Navigator.pop(context)) else const SizedBox(width: 48),
                        Expanded(
                          child: Text(widget.first ? 'Pick your player' : 'Your player', textAlign: TextAlign.center, style: T.display(24)),
                        ),
                        Dot(SolarIconsBold.magicStick, 'Surprise me', bg: C.ink, fg: C.paper, onTap: _surprise),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, box) {
                        final side = min(box.maxHeight * .98, box.maxWidth * .74);
                        return PageView.builder(
                          controller: _pages,
                          itemCount: bodyCount,
                          clipBehavior: Clip.none,
                          onPageChanged: (i) {
                            if (_driving) return;
                            Buzz.light();
                            Sound.play('pop', .4);
                            _set(0, i);
                          },
                          itemBuilder: (_, i) => AnimatedBuilder(
                            animation: _pages,
                            builder: (_, child) {
                              final page = _pages.hasClients && _pages.position.haveDimensions ? _pages.page! : _look[0].toDouble();
                              final far = (page - i).abs().clamp(0.0, 1.0);
                              return Opacity(
                                opacity: 1 - far * .55,
                                child: Transform.scale(scale: 1 - far * .42, child: child),
                              );
                            },
                            child: OverflowBox(
                              minWidth: 0,
                              minHeight: 0,
                              maxWidth: side,
                              maxHeight: side,
                              child: Tap(
                                sound: null,
                                scale: .97,
                                label: i < shapeCount ? shapeNames[i] : peopleNames[i - shapeCount],
                                onTap: () => i == _look[0] ? setState(() => _react(Mood.values[1 + Random().nextInt(Mood.values.length - 1)])) : _goTo(i),
                                child: Buddy([i, ..._look.skip(1)], size: side, disc: false, mood: i == _look[0] ? _mood : Mood.idle, alive: i == _look[0]),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (!typing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text('$who, ${_look[0] + 1} of $bodyCount', style: T.body(15, weight: 600, color: C.deep(color, .6))),
                    ),
                  // Keys, because rows above vanish while typing. Without them this box
                  // is rebuilt, loses focus, and the keyboard shuts at once.
                  Padding(
                    key: const ValueKey('panel'),
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Glass(
                      radius: 34,
                      pad: const EdgeInsets.all(14),
                      child: Fit(
                        pad: EdgeInsets.zero,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!typing) ...[_tabs(), const SizedBox(height: 12), SizedBox(height: 74, child: _options()), const SizedBox(height: 14)],
                            Row(
                              key: const ValueKey('name'),
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _name,
                                    maxLength: 14,
                                    textCapitalization: TextCapitalization.words,
                                    textInputAction: TextInputAction.done,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.deny(RegExp(r'[\n\t]')),
                                      // One word: a space turns the next letter into a capital.
                                      TextInputFormatter.withFunction((_, v) {
                                        final t = v.text.replaceAllMapped(RegExp(r' +(\S)'), (m) => m[1]!.toUpperCase());
                                        return t == v.text
                                            ? v
                                            : TextEditingValue(
                                                text: t,
                                                selection: TextSelection.collapsed(offset: t.length),
                                              );
                                      }),
                                    ],
                                    style: T.body(18, weight: 650),
                                    decoration: InputDecoration(
                                      hintText: 'Your name',
                                      hintStyle: T.body(18, color: C.dim),
                                      counterText: '',
                                      filled: true,
                                      fillColor: C.paper,
                                      contentPadding: const EdgeInsets.symmetric(vertical: 17, horizontal: 20),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(width: 124, child: Pill(widget.first ? "Let's go" : 'Save', onTap: _spinning ? null : _save)),
                              ],
                            ),
                            if (widget.first && Usage.url.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Toli counts each new phone once: country and model, no name.',
                                textAlign: TextAlign.center,
                                style: T.body(12.5, color: C.dim),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_burst > 0) Positioned.fill(child: Confetti(Party.confetti, key: ValueKey(_burst))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() => Row(
    children: [
      for (final p in _parts)
        Expanded(
          child: Semantics(
            selected: p == _part,
            child: Tap(
              onTap: () => setState(() => _part = p),
              child: AnimatedContainer(
                duration: Ease.fast,
                height: 38,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p == _part ? C.ink : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(19)),
                child: FittedBox(
                  child: Text(
                    const {_Part.who: 'Who', _Part.colour: 'Colour', _Part.eyes: 'Eyes', _Part.mouth: 'Mouth', _Part.top: 'On top'}[p]!,
                    style: T.body(15, weight: 620, color: p == _part ? C.paper : C.ink, height: 1),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _options() {
    final slot = _part.index, count = const [bodyCount, colourCount, eyeCount, mouthCount, topperCount][slot];
    return ListView.separated(
      key: ValueKey(_part),
      controller: ScrollController(initialScrollOffset: max(0, _look[slot] * 82.0 - 120)),
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final on = _look[slot] == i, look = [..._look]..[slot] = i;
        return Semantics(
          selected: on,
          child: Tap(
            sound: 'pop',
            label: '${_part.name} ${i + 1}',
            onTap: () => slot == 0 ? _goTo(i) : _set(slot, i),
            child: AnimatedContainer(
              duration: Ease.fast,
              width: 74,
              decoration: BoxDecoration(
                color: on ? C.paper : const Color(0x80FFFFFF),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: on ? C.ink : const Color(0x00000000), width: 2.4),
              ),
              padding: const EdgeInsets.all(5),
              child: Buddy(look, size: 60, alive: false, disc: false),
            ),
          ),
        );
      },
    );
  }
}
