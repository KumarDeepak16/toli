import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/store.dart';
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

enum _Part {
  who('Who'),
  skin('Skin'),
  hair('Hair'),
  beard('Beard'),
  clothes('Clothes'),
  extra('Extras'),
  colour('Colour'),
  eyes('Eyes'),
  mouth('Mouth'),
  top('On top');

  const _Part(this.title);
  final String title;

  /// Its place in a look, and how many there are to pick from.
  (int, int) get slot => switch (this) {
    who => (0, bodyCount),
    colour => (1, colourCount),
    eyes => (2, eyeCount),
    mouth => (3, mouthCount),
    top => (4, topperCount),
    skin => (Parts.skin.slot, Parts.skin.count),
    hair => (Parts.hair.slot, Parts.hair.count),
    beard => (Parts.beard.slot, Parts.beard.count),
    clothes => (Parts.clothes.slot, Parts.clothes.count),
    extra => (Parts.extra.slot, Parts.extra.count),
  };
}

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

  /// Ready-made players come first, then the ones put together here. Changing a ready-made person makes a new one.
  late final List<List<int>> _mine = [...store.looks, if (Parts.has(_look) && !store.looks.any((l) => listEquals(l, _look))) _look];

  late int _page = Parts.has(_look) ? bodyCount + _mine.indexWhere((l) => listEquals(l, _look)) : _look[0];
  late final _pages = PageController(viewportFraction: .58, initialPage: _page);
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
  bool get _boss => _page >= boss && _page < bodyCount;
  List<_Part> get _parts => [
    _Part.who,
    if (!isShape(_look) && !_boss) ...[_Part.skin, _Part.hair, _Part.beard, _Part.clothes, _Part.extra],
    _Part.colour,
    if (!_boss && !hidesEyes(_look)) _Part.eyes,
    if (!_boss) _Part.mouth,
    if (isShape(_look)) _Part.top,
  ];

  void _react(Mood m) {
    _calm?.cancel();
    _mood = m;
    _calm = Timer(const Duration(milliseconds: 900), () => mounted ? setState(() => _mood = Mood.idle) : null);
  }

  void _set(int i, int v) => setState(() {
    if (i > 4 && _page < bodyCount) {
      if (Parts.open(_look)[i] == v) return;
      // The ready-made one stays as it is. When there are too many, the oldest goes.
      if (_mine.length == Store.maxLooks) _mine.removeAt(0);
      _mine.add(_look = Parts.open(_look));
      _page = bodyCount + _mine.length - 1;
      _driving = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pages.jumpToPage(_page);
        _driving = false;
      });
    }
    _look = [..._look]..[i] = v;
    if (_page >= bodyCount) _mine[_page - bodyCount] = _look;
    if (!_boss) _plain = _look.sublist(1, 5);
    if (!_parts.contains(_part)) _part = _Part.who;
    // Eyes and mouth must be seen as chosen, so no mood hides them.
    if (i != 2 && i != 3) _react(Mood.happy);
  });

  /// Colour, eyes, mouth and topper picked last. Ready-made ones wear them, except the portraits, which come with their own.
  late List<int> _plain = _look.sublist(1, 5);

  List<int> _at(int i) => i >= boss && i < bodyCount
      ? [
          i,
          const [4, 2, 6][i - boss],
          0,
          1,
          0,
        ]
      : (i < bodyCount ? [i, ..._plain] : _mine[i - bodyCount]);

  void _turnTo(int i) => setState(() {
    _look = _at(i);
    _page = i;
    if (!_parts.contains(_part)) _part = _Part.who;
    _react(Mood.happy);
  });

  Future<void> _goTo(int page) async {
    _turnTo(page);
    _driving = true;
    await _pages.animateToPage(page, duration: Calm.on.value ? const Duration(milliseconds: 1) : const Duration(milliseconds: 420), curve: Ease.out);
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
      if (next[0] == _look[0]) next[0] = (next[0] + 1) % boss;
      setState(() {
        _look = next;
        _page = next[0];
        _plain = next.sublist(1);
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

  /// The name typed, and whether this phone may have it. The owner of a reserved name types its
  /// code behind a #, once. Whoever had the name before it was reserved keeps it.
  (String?, bool) get _typed {
    final text = _name.text, at = text.indexOf('#'), name = cleanName(at < 0 ? text : text.substring(0, at));
    if (name == null || !reserved(name)) return (cleanName(text), true);
    return (name, at < 0 ? name.toLowerCase() == store.profile?.name.toLowerCase() : opensName(name, text.substring(at + 1)));
  }

  void _save() {
    final (name, free) = _typed;
    if (name == null) {
      Buzz.bad();
      Sound.play('error');
      setState(() => _react(Mood.shock));
      return toast('Give it a name first, or tap the dice', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    if (!free) {
      Buzz.bad();
      Sound.play('error');
      setState(() => _react(Mood.shock));
      return toast('$name is specially reserved. Add something to it, like ${name}01', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    store
      ..looks = _mine
      ..saveProfile(name, _look);
    if (!widget.first) return Navigator.pop(context);
    Sound.play('join');
    Navigator.of(context).pushReplacement(screen<void>(const Home()));
    WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
  }

  @override
  Widget build(BuildContext context) {
    final color = lookColor(_look), typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final own = _page >= bodyCount;
    final who = own ? 'Your own' : (isShape(_look) ? shapeNames[_look[0]] : peopleNames[_look[0] - shapeCount]);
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
                          itemCount: bodyCount + _mine.length,
                          clipBehavior: Clip.none,
                          onPageChanged: (i) {
                            if (_driving) return;
                            Buzz.light();
                            Sound.play('pop', .4);
                            _turnTo(i);
                          },
                          itemBuilder: (_, i) => AnimatedBuilder(
                            animation: _pages,
                            builder: (_, child) {
                              final page = _pages.hasClients && _pages.position.haveDimensions ? _pages.page! : _page.toDouble();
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
                                label: i < shapeCount ? shapeNames[i] : (i < bodyCount ? peopleNames[i - shapeCount] : 'Your own ${i - bodyCount + 1}'),
                                onTap: () => i == _page ? setState(() => _react(Mood.values[1 + Random().nextInt(Mood.values.length - 1)])) : _goTo(i),
                                child: Buddy(i == _page ? _look : _at(i), size: side, disc: false, mood: i == _page ? _mood : Mood.idle, alive: i == _page),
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
                      child: Text('$who, ${_page + 1} of ${bodyCount + _mine.length}', style: T.body(15, weight: 600, color: C.deep(color, .6))),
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
                            if (!typing) ...[
                              _tabs(),
                              const SizedBox(height: 12),
                              SizedBox(height: 74, child: _options()),
                              ?_paints(),
                              const SizedBox(height: 14),
                            ],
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
                            ListenableBuilder(
                              listenable: _name,
                              builder: (_, _) => switch (_typed) {
                                (final name?, false) => Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Column(
                                    children: [
                                      Text(
                                        '$name is a specially reserved name. Add to it:',
                                        textAlign: TextAlign.center,
                                        style: T.body(14.5, color: C.dim),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        alignment: WrapAlignment.center,
                                        children: [
                                          for (final free in ['${name}01', '$name★', 'Its$name'])
                                            Tap(
                                              label: 'Use $free',
                                              onTap: () => _name.text = free,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                                decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(18)),
                                                child: Text(free, style: T.body(15, weight: 650, height: 1.1)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                _ => const SizedBox(),
                              },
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

  Widget _tabs() => SizedBox(
    height: 38,
    child: LayoutBuilder(
      builder: (_, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final p in _parts)
                Semantics(
                  selected: p == _part,
                  child: Tap(
                    onTap: () => setState(() => _part = p),
                    child: AnimatedContainer(
                      duration: Ease.fast,
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p == _part ? C.ink : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(19)),
                      child: Text(p.title, style: T.body(15, weight: 620, color: p == _part ? C.paper : C.ink, height: 1)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _options() {
    final (slot, many) = _part.slot;
    final whole = _part == _Part.who, count = whole ? bodyCount + _mine.length : many;
    // A ready-made person is seen in parts here, but stays whole until something is picked.
    final from = slot > 4 ? Parts.open(_look) : _look, picked = whole ? _page : from[slot];
    return ListView.separated(
      key: ValueKey(_part),
      controller: ScrollController(initialScrollOffset: max(0, picked * 82.0 - 120)),
      scrollDirection: Axis.horizontal,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final on = picked == i, look = whole ? _at(i) : ([...from]..[slot] = i);
        return Semantics(
          selected: on,
          child: Tap(
            sound: 'pop',
            label: '${_part.name} ${i + 1}',
            onTap: () => whole ? _goTo(i) : _set(slot, i),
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

  /// Colours for the part above, where it has one of its own.
  Widget? _paints() {
    if (isShape(_look)) return null;
    final from = Parts.open(_look);
    final part = switch (_part) {
      _Part.hair => Parts.hat(from) ? Parts.second : Parts.hairColour,
      _Part.beard => Parts.hairColour,
      _Part.clothes => Parts.clothesColour,
      _Part.extra => Parts.second,
      _ => null,
    };
    if (part == null) return null;
    final colours = part == Parts.hairColour ? [for (final (root, tips) in Parts.hairs) Color.lerp(root, tips, .5)!] : Parts.cloths;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 40,
        child: ListView(
          key: ValueKey(part),
          scrollDirection: Axis.horizontal,
          children: [
            for (final (i, c) in colours.indexed)
              Semantics(
                selected: part.of(from) == i,
                child: Tap(
                  sound: 'pop',
                  label: '${part.name} ${i + 1}',
                  onTap: () => _set(part.slot, i),
                  child: Container(
                    width: 40,
                    padding: const EdgeInsets.all(3),
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: part.of(from) == i ? C.ink : const Color(0x00000000), width: 2.4),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0x1F15141B)),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
