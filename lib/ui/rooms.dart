import 'dart:math';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/bell.dart';
import '../net/code.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'invite.dart';
import 'kit.dart';
import 'settings.dart';
import 'story.dart';
import 'theme.dart';

/// The friend to ping, or nobody: a room just to talk.
typedef GangPick = ({Player? call});

/// Your tag and your friends. Without [room] a ping opens it first.
Future<GangPick?> showGang(BuildContext context, {Room? room}) => sheet<GangPick>(context, (_) => _Gang(room));

/// What a shared tag says. One tap on the link and both phones know each other.
String tagText(Player me) => '${me.name} wants you in the gang on Toli.\nTap to connect:\n${tagLink(me)}\n\nTag: ${prettyNumber(me.no!)}';

/// The phones that ring right now, by number: how each goes, and whether there is still something to wait for.
typedef Ringing = ({Player who, String text, bool on});
final ValueNotifier<Map<String, Ringing>> ringing = ValueNotifier(const {});
final _calls = <String, Object>{};

void stopRinging(String no) => ringing.value = {...ringing.value}..remove(no);

/// Rings at someone's phone and shows what comes of it. Several can ring at once. [half] is there
/// for someone met online.
Future<void> callFriend(Room room, Player p, {String? half}) async {
  final no = p.no!, call = _calls[no] = Object();
  bool mine() => currentRoom.value == room && _calls[no] == call;
  void say(String text, {bool on = true}) => mine() ? ringing.value = {...ringing.value, no: (who: p, text: text, on: on)} : null;
  say('Opening your room');
  // A room that has just been switched on needs a moment.
  for (var i = 0; i < 40 && room.net.value == Net.opening; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  if (!mine()) return;
  say('Ringing at their phone');
  final before = {for (final x in room.players.value) x.id}, refused = Completer<String>(), came = Completer<String>();
  // The tag is for friends.
  final me = half == null ? room.me : Player.parse(room.me.toJson()..remove('no'))!;
  final ok =
      room.net.value == Net.live &&
      await Bell.ring(no, me, room.code, half: half, onNo: () => refused.isCompleted ? null : refused.complete('Cannot play right now'));
  if (!mine()) return;
  if (ok) {
    say('It rings. Waiting for a yes');
    // Others may come in meanwhile. Someone from Online has another id here, so face and name tell. The
    // host puts a number at the end of a name that is taken.
    final name = String.fromCharCodes(p.name.runes.take(12));
    bool them(Player x) => x.online && (x.id == p.id || !before.contains(x.id) && !x.isBot && x.name.startsWith(name) && listEquals(x.look, p.look));
    void look() => !came.isCompleted && room.players.value.any(them) ? came.complete('') : null;
    room.players.addListener(look);
    look();
    final end = await Future.any([came.future, refused.future, Future.delayed(callLasts, () => 'No answer')]);
    room.players.removeListener(look);
    if (!mine()) return;
    return end.isEmpty ? stopRinging(no) : say(end, on: false);
  }
  say(room.net.value == Net.live ? 'Did not answer' : 'No way to the internet', on: false);
  if (half != null) return;
  toast(
    'Does not have Toli open. Send the link instead?',
    title: p.name,
    look: p.look,
    yes: 'Send',
    no: 'No',
    onAnswer: (yes) => yes ? shareWhatsApp(room) : null,
  );
}

class _Gang extends StatefulWidget {
  const _Gang(this.room);
  final Room? room;
  @override
  State<_Gang> createState() => _GangState();
}

class _GangState extends State<_Gang> {
  final _no = TextEditingController();

  /// How it works. Open by itself until there is a friend.
  late bool _how = store.friends.isEmpty;

  void _news() => setState(() {});

  @override
  void initState() {
    super.initState();
    Reach.news.addListener(_news);
  }

  @override
  void dispose() {
    Reach.news.removeListener(_news);
    _no.dispose();
    super.dispose();
  }

  void _add() {
    final p = parseTag(_no.text);
    if (p == null) return toast('A tag has ten digits. A tag link works too', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    if (p.no == store.number) return toast('That one is yours', color: C.coral);
    // Without a link the name and the face come as soon as both phones have Toli open.
    final fresh = Reach.add(p);
    FocusScope.of(context).unfocus();
    setState(_no.clear);
    toast(fresh ? 'is in your gang now' : 'is in your gang already', title: p.name, look: p.look);
  }

  Future<void> _drop(Player p) async {
    if (!await confirm(context, 'Remove ${p.name}?', 'They leave this list. Play together again and they are back.', 'Remove')) return;
    store.unfriend(p.id);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final friends = store.friends, room = widget.room, mine = prettyNumber(store.number);
    final here = {for (final p in room?.players.value ?? const <Player>[]) p.no};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Ping your gang', style: T.display(28))),
            if (friends.isNotEmpty) Dot(SolarIconsOutline.questionCircle, 'How it works', size: 40, bg: C.mist, onTap: () => setState(() => _how = !_how)),
          ],
        ),
        AnimatedSize(
          duration: Ease.base,
          curve: Ease.out,
          alignment: Alignment.topCenter,
          child: _how ? _Guide(room == null) : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 10, 12),
          decoration: BoxDecoration(color: C.tint(lookColor(store.profile!.look), .72), borderRadius: BorderRadius.circular(26)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your tag, for your friends', style: T.body(13.5, color: C.dim, height: 1.2)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(mine, style: T.count(25)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Dot(SolarIconsBold.copy, 'Copy your tag', size: 42, onTap: () => copyText(mine, 'Tag copied')),
              const SizedBox(width: 6),
              Pill(
                'Send',
                icon: SolarIconsBold.share,
                small: true,
                wide: false,
                onTap: () {
                  final me = store.profile!;
                  showStory(context, (
                    look: me.look,
                    title: '${me.name} wants you in the gang',
                    code: mine,
                    link: tagLink(me),
                    hint: 'Whoever scans it becomes your friend and can ping you.',
                    text: tagText(me),
                  ));
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final p in friends)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Buddy(p.look, size: 46, alive: false),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 660, height: 1.2)),
                      Text(prettyNumber(p.no!), style: T.body(14, color: C.dim, height: 1.2)),
                    ],
                  ),
                ),
                if (here.contains(p.no))
                  Text('Here', style: T.body(14.5, weight: 600, color: C.dim))
                else ...[
                  Dot(SolarIconsOutline.trashBinMinimalistic, 'Remove ${p.name}', size: 38, bg: bare, fg: C.dim, onTap: () => _drop(p)),
                  Pill('Ping', icon: SolarIconsBold.bell, small: true, wide: false, onTap: () => Navigator.pop<GangPick>(context, (call: p))),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _no,
          maxLength: 300,
          onSubmitted: (_) => _add(),
          style: T.body(17, weight: 600),
          decoration: InputDecoration(
            hintText: "Friend's tag or link",
            hintStyle: T.body(16, color: C.dim),
            counterText: '',
            filled: true,
            fillColor: C.mist,
            contentPadding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
            suffixIcon: Padding(
              padding: const EdgeInsets.all(5),
              child: Dot(SolarIconsBold.userPlus, 'Add friend', size: 40, bg: C.ink, fg: C.paper, onTap: _add),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'A ping only reaches an open Toli. If theirs is closed, you can send a link instead. Share your tag with friends only.',
          textAlign: TextAlign.center,
          style: T.body(13.5, color: C.dim),
        ),
        if (room == null) ...[
          const SizedBox(height: 14),
          Tap(
            label: 'Just want to talk? Open a chat room, no game',
            onTap: () => Navigator.pop<GangPick>(context, (call: null)),
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              decoration: BoxDecoration(
                border: Border.all(color: C.line, width: 1.5),
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: C.tint(C.green, .8), shape: BoxShape.circle),
                    child: Icon(SolarIconsBold.chatRoundLine, size: 19, color: C.deep(C.green, .4)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Just want to talk?', style: T.body(15.5, weight: 680, height: 1.2)),
                        Text('Open a chat room, no game', style: T.body(13.5, color: C.dim, height: 1.2)),
                      ],
                    ),
                  ),
                  const Icon(SolarIconsOutline.altArrowRight, size: 18),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A ping in one picture: the ball goes over, the friend hits it back. Below, what to do.
class _Guide extends StatelessWidget {
  const _Guide(this.home);

  /// Seen from home, where a ping also opens the room.
  final bool home;

  @override
  Widget build(BuildContext context) {
    final steps = [
      ('1', 'Send your link. They tap it'),
      ('2', home ? 'Tap Ping. Your room opens' : 'Tap Ping. Their phone rings'),
      ('3', 'They tap Join and are in'),
    ];
    return Column(
      children: [
        const SizedBox(height: 12),
        const _Rally(),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            for (final (n, text) in steps)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: C.sun, shape: BoxShape.circle),
                      child: Text(n, style: T.count(15)),
                    ),
                    const SizedBox(height: 5),
                    Text(text, textAlign: TextAlign.center, style: T.body(14, weight: 600, height: 1.2)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// You and a friend at a table, playing the ping over the net.
class _Rally extends StatefulWidget {
  const _Rally();
  @override
  State<_Rally> createState() => _RallyState();
}

class _RallyState extends State<_Rally> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600), value: .2);

  @override
  void initState() {
    super.initState();
    if (!Calm.on.value) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const _h = 132.0, _face = 78.0, _table = 26.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: _h,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFDDE8FF), Color(0xFFC3D6FF)]),
        borderRadius: BorderRadius.circular(26),
      ),
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (_, b) {
            final me = Buddy(store.profile!.look, size: _face, disc: false, alive: false);
            final friend = Buddy(store.friends.firstOrNull?.look ?? const [3, 3, 0, 1, 0], size: _face, disc: false, alive: false);
            return AnimatedBuilder(
              animation: _c,
              builder: (_, _) {
                final t = _c.value, over = t < .5, k = over ? t * 2 : t * 2 - 1;
                final from = b.maxWidth * .27, to = b.maxWidth * .73;
                // One high arc over the net, one bounce, one low arc to the other bat.
                final high = k < .68 ? sin(k / .68 * pi) * 56 + (1 - k / .68) * 22 : sin((k - .68) / .32 * pi / 2) * 22;
                double hit(double d) => max(0, 1 - d.abs() / .07);
                final mine = max(hit(t), hit(t - 1)), theirs = hit(t - .5);
                return Stack(
                  children: [
                    Positioned(left: 14, bottom: _table - 6 + mine * 6, child: me),
                    Positioned(right: 14, bottom: _table - 6 + theirs * 6, child: friend),
                    Positioned.fill(child: CustomPaint(painter: _Table(Offset(over ? from + (to - from) * k : to - (to - from) * k, high)))),
                    _word('Ping!', over, k, left: 18),
                    _word('Pong!', !over, k, right: 18),
                  ],
                );
              },
            );
          },
        ),
      ),
    ),
  );

  Widget _word(String s, bool on, double k, {double? left, double? right}) => Positioned(
    top: 6,
    left: left,
    right: right,
    child: Opacity(
      opacity: on ? (k < .7 ? min(1, k * 8) : (1 - k) / .3).clamp(0, 1).toDouble() : 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(12)),
        child: Text(s, style: T.body(13, weight: 740, color: C.paper)),
      ),
    ),
  );
}

/// The table, its net, and the ball [ball].dy above it.
class _Table extends CustomPainter {
  const _Table(this.ball);
  final Offset ball;

  @override
  void paint(Canvas c, Size s) {
    final top = s.height - _RallyState._table, x = s.width / 2;
    c
      ..drawRect(Rect.fromLTRB(0, top, s.width, s.height), Paint()..color = C.blue)
      ..drawRect(Rect.fromLTWH(0, top, s.width, 4), Paint()..color = C.paper)
      ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 2.5, top - 20, 5, 26), const Radius.circular(3)), Paint()..color = C.paper)
      ..drawOval(Rect.fromCenter(center: Offset(ball.dx, top + 9), width: 16 - ball.dy * .1, height: 5), Paint()..color = const Color(0x40000000))
      ..drawCircle(Offset(ball.dx, top - 7 - ball.dy), 7.5, Paint()..color = C.sun);
  }

  @override
  bool shouldRepaint(_Table old) => old.ball != ball;
}
