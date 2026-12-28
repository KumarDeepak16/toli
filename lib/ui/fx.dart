import '../core/app.dart';
import '../games/game.dart';
import '../net/room.dart';

/// Watches the match and turns changes into sound, touch and alerts, so game
/// screens only draw.
class Fx {
  Fx(this.room);
  final Room room;
  MatchView? _old;

  void start() {
    _old = room.match.value;
    room.match.addListener(_onChange);
  }

  void stop() => room.match.removeListener(_onChange);

  void _onChange() {
    final m = room.match.value, old = _old;
    _old = m;
    if (m == null) return;
    final me = room.me.id, playing = m.all.contains(me);
    final fresh = old == null || old.id != m.id || old.round != m.round;
    if (fresh && m.phase == Phase.intro) {
      Sound.play('roll');
      if (!Device.inFront) Device.notify('${infoOf(m.kind).name} is starting', 'Your gang is waiting');
      return;
    }
    if (old?.phase != m.phase && (m.phase == Phase.roundEnd || m.phase == Phase.matchEnd)) return _end(m, playing, me);
    if (m.phase != Phase.play || m.g == null) return;
    final g = m.g!, was = fresh ? null : old.g;

    if (g['turn'] == me && was?['turn'] != me) {
      Sound.play('turn', .6);
      Buzz.solid();
      if (!Device.inFront) Device.notify('Your turn', infoOf(m.kind).name);
    }
    switch (m.kind) {
      case 'ttt':
        if (was != null && '${was['board']}' != '${g['board']}') Sound.play('place');
      case 'bingo':
        final a = (was?['called'] as List?)?.length ?? 0, called = g['called'] as List;
        if (called.length > a) {
          Sound.play('pop');
        }
      case 'guess':
        final a = (was?['tries'] as List?)?.length ?? 0, tries = g['tries'] as List;
        if (tries.length > a) {
          Sound.play('place');
        }
      case 'rps':
        if (g['show'] == true && was?['show'] != true) {
          Sound.play('roll');
          Buzz.solid();
        } else if (was == null || was['throw'] != g['throw']) {
          // Three beats, as the hands pump.
          for (var i = 0; i < 3; i++) {
            Sound.play('place', .6, 150 + i * 520);
          }
        }
      case 'doodle':
        final step = g['step'];
        if (step == was?['step']) {
          if (g['revote'] == true && was?['revote'] != true) Sound.play('boing');
          return;
        }
        if (step == 'draw') {
          Sound.play('roll');
          if (!Device.inFront) Device.notify('Time to draw', '${g['word']}');
        } else if (step == 'collect') {
          Sound.play('draw');
          Buzz.solid();
        } else if (step == 'vote') {
          Sound.play('turn', .6);
        } else if (step == 'pick' && g['picker'] == me) {
          Sound.play('turn', .6);
          Buzz.solid();
        }
    }
  }

  void _end(MatchView m, bool playing, String me) {
    final last = m.phase == Phase.matchEnd;
    // Rewind ends a round with the song itself.
    final clip = m.kind != 'ulta' || last;
    final w = last ? m.champs : m.winners ?? const [];
    if (w.isEmpty) {
      Sound.play('boing');
      if (clip) Sound.own('any', after: 350);
    } else if (w.contains(me)) {
      Sound.play('win');
      Buzz.solid();
      if (clip) Sound.own('win', after: 350);
    } else if (playing) {
      Sound.play(last ? 'trombone' : 'lose');
      Buzz.bad();
      if (clip) Sound.own('lose', after: last ? 1500 : 350);
    } else {
      Sound.play('win');
    }
  }
}
