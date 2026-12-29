import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../net/room.dart';
import '../net/talk.dart';
import 'board.dart';
import 'buddy.dart';
import 'chat.dart';
import 'kit.dart';
import 'theme.dart';

/// The way into the call. Turns the microphone on, and once you are in, opens the
/// panel. Red while your microphone is heard.
class MicDot extends StatelessWidget {
  const MicDot(this.room, this.talk, {super.key, this.size = 46, this.bg = const Color(0xB3FFFFFF)});
  final Room room;
  final Talk talk;
  final double size;
  final Color bg;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: talk,
    builder: (_, _) {
      final loud = talk.micOn && !talk.hush, tint = loud ? C.coral : (talk.joined ? C.ink : null);
      return Dot(
        talk.micOn && talk.hush ? SolarIconsBold.muted : (talk.joined ? SolarIconsBold.microphone : SolarIconsOutline.microphone),
        talk.joined ? 'Who is in the call' : 'Talk live',
        size: size,
        bg: tint ?? bg,
        fg: tint == null ? C.ink : C.paper,
        onTap: () async {
          if (talk.joined) {
            soundsOpen.value = false;
            talk.open.value = !talk.open.value;
            return;
          }
          if (alone(room)) return needPeople(context, room);
          final err = await talk.toggle();
          if (err != null) toast(err, icon: SolarIconsBold.microphone, color: C.coral);
        },
      );
    },
  );
}

/// Everyone in the room and their voice, floating above the game. Not in the way:
/// the game goes on underneath.
class VoicePanel extends StatelessWidget {
  const VoicePanel(this.room, this.talk, {super.key});
  final Room room;
  final Talk talk;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([talk, talk.open, room.players]),
    builder: (context, _) {
      final show = talk.open.value && talk.joined;
      return IgnorePointer(
        ignoring: !show,
        child: AnimatedOpacity(
          duration: Ease.fast,
          opacity: show ? 1 : 0,
          child: AnimatedScale(
            duration: Ease.base,
            curve: show ? Ease.pop : Ease.out,
            scale: show ? 1 : .92,
            alignment: Alignment.bottomCenter,
            child: show ? _panel(context) : const SizedBox(),
          ),
        ),
      );
    },
  );

  Widget _panel(BuildContext context) {
    final people = [
      for (final p in room.players.value)
        if (!p.isBot && p.online && p.id != room.me.id) p,
    ]..sort((a, b) => (talk.live.contains(b.id) ? 1 : 0) - (talk.live.contains(a.id) ? 1 : 0));
    final others = talk.hearing.where(talk.live.contains).toList(), allMuted = others.isNotEmpty && others.every(talk.muted.contains);
    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: const Color(0xF7FFFFFF),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Color(0x332A2550), blurRadius: 26, offset: Offset(0, 10))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text('In the call', style: T.body(15, weight: 700))),
              Dot(SolarIconsOutline.altArrowDown, 'Hide', size: 34, bg: bare, onTap: () => talk.open.value = false),
            ],
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .34),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _row(
                    room.me,
                    talk.micOn
                        ? talk.hush
                              ? 'Muted'
                              : talk.listeners.isEmpty
                              ? 'Nobody listens yet'
                              : null
                        : 'Listening only',
                    talk.micOn
                        ? _switch(!talk.hush, SolarIconsBold.microphone, SolarIconsBold.muted, 'your microphone', () => talk.setHush(!talk.hush))
                        : Pill(
                            'Talk',
                            small: true,
                            wide: false,
                            onTap: () async {
                              final err = await talk.toggle();
                              if (err != null) toast(err, icon: SolarIconsBold.microphone, color: C.coral);
                            },
                          ),
                  ),
                  for (final p in people)
                    if (!talk.live.contains(p.id))
                      _row(
                        p,
                        !talk.listeners.contains(p.id) ? 'Not in the call' : (talk.connecting(p.id) ? 'Connecting' : 'Listening'),
                        const SizedBox(width: 40),
                        dim: !talk.listeners.contains(p.id),
                      )
                    else if (!talk.hearing.contains(p.id))
                      _row(p, 'Microphone on', Pill('Listen', small: true, wide: false, onTap: () => talk.hear(p.id)))
                    else
                      _row(
                        p,
                        talk.muted.contains(p.id)
                            ? 'Muted for you'
                            : talk.silent.contains(p.id)
                            ? 'Microphone muted'
                            : talk.blocked.contains(p.id)
                            ? 'No direct line. Try the same Wi-Fi'
                            : talk.connecting(p.id)
                            ? 'Connecting'
                            : null,
                        _switch(
                          !talk.muted.contains(p.id),
                          SolarIconsBold.volumeLoud,
                          SolarIconsBold.volumeCross,
                          p.name,
                          () => talk.setMuted(p.id, !talk.muted.contains(p.id)),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (others.length > 1) ...[
                Expanded(
                  child: Pill(
                    allMuted ? 'Hear all' : 'Mute all',
                    small: true,
                    color: C.paper,
                    onTap: () {
                      for (final p in others) {
                        talk.setMuted(p, !allMuted);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Pill('Leave the call', small: true, color: C.coral, onTap: talk.leave),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _switch(bool on, IconData yes, IconData no, String whose, VoidCallback tap) =>
      Dot(on ? yes : no, on ? 'Mute $whose' : 'Unmute $whose', size: 40, bg: on ? C.mist : C.ink, fg: on ? C.ink : C.paper, onTap: tap);

  /// [note] takes the place of the wave when there is nothing to hear.
  Widget _row(Player p, String? note, Widget end, {bool dim = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: AnimatedOpacity(
      duration: Ease.fast,
      opacity: dim ? .5 : 1,
      child: ValueListenableBuilder(
        valueListenable: talk.levels,
        builder: (_, levels, _) {
          final v = levels[p.id] ?? 0;
          return Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: C.green.withValues(alpha: v > .12 ? .9 : 0),
                      spreadRadius: v > .12 ? 1.5 + v * 2.5 : 0,
                    ),
                  ],
                ),
                child: Buddy(p.look, size: 38, alive: false),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.id == room.me.id ? 'You' : p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(15.5, weight: 650, height: 1.2)),
                    SizedBox(
                      height: 17,
                      child: note != null ? Text(note, maxLines: 1, style: T.body(12.5, color: C.dim, height: 1.3)) : _Wave(v),
                    ),
                  ],
                ),
              ),
              end,
            ],
          );
        },
      ),
    ),
  );
}

/// Little bars that jump with a voice.
class _Wave extends StatelessWidget {
  const _Wave(this.level);
  final double level;
  static const _shape = [.45, .8, .6, 1.0, .7, .95, .5, .75, .4];

  @override
  Widget build(BuildContext context) {
    // Every reading moves the shape on by one, so equal levels still look alive.
    final shift = (level * 997).round();
    return Semantics(
      label: level > .12 ? 'Speaking' : 'Quiet',
      child: Row(
        spacing: 3,
        children: [
          for (var i = 0; i < _shape.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Ease.out,
              width: 3,
              height: 3 + 12 * level * _shape[(i + shift) % _shape.length],
              decoration: BoxDecoration(color: level > .12 ? C.green : const Color(0x4015141B), borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    );
  }
}

/// Asks before any voice is played, and takes the question back once it needs no answer.
void askToHear(Room room, Talk talk) {
  final who = talk.asking, p = who == null ? null : room.player(who);
  if (p == null) return toastKey.currentState?.drop(talk.answer);
  toast('is live. Want to listen?', title: p.name, look: p.look, yes: 'Listen', no: 'No', onAnswer: talk.answer);
}
