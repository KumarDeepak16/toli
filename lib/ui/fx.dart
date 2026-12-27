import '../core/app.dart';
import '../games/game.dart';
import '../net/room.dart';

/// Watches the match and turns changes into sound, touch and alerts, so game
/// screens only draw.
class Fx {
  Fx(this.room);
  final Room room;
  MatchView? _old;
  final _spokenTurn = <String>{};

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
      Sound.say(m.round >= m.bestOf && m.bestOf > 1 ? 'last_round' : 'ready', after: 420);
      if (!Device.inFront) Device.notify('${infoOf(m.kind).name} is starting', 'Your gang is waiting');
      return;
    }
    if (old?.phase != m.phase && (m.phase == Phase.roundEnd || m.phase == Phase.matchEnd)) return _end(m, playing, me);
    if (m.phase != Phase.play || m.g == null) return;
    final g = m.g!, was = fresh ? null : old.g;

    if (g['turn'] == me && was?['turn'] != me) {
      Sound.play('turn', .6);
      Buzz.solid();
      if (_spokenTurn.add('${m.id}/${m.round}')) Sound.say('your_turn', after: 120);
      if (!Device.inFront) Device.notify('Your turn', infoOf(m.kind).name);
    }
    switch (m.kind) {
      case 'ttt':
        if (was != null && '${was['board']}' != '${g['board']}') Sound.play('place');
      case 'bingo':
        final a = (was?['called'] as List?)?.length ?? 0, called = g['called'] as List;
        if (called.length > a) {
          Sound.play('pop');
          Sound.number(called.last as int);
        }
      case 'guess':
        final a = (was?['tries'] as List?)?.length ?? 0, tries = g['tries'] as List;
        if (tries.length > a) {
          Sound.play('place');
          Sound.say((tries.last as List)[2] == 1 ? 'higher' : 'lower', after: 150);
        }
      case 'rps':
        if (g['show'] == true && was?['show'] != true) {
          Sound.play('roll');
          Buzz.solid();
        } else if (was == null || was['throw'] != g['throw']) {
          for (final (i, v) in ['stone', 'paper', 'scissors'].indexed) {
            Sound.say(v, after: 150 + i * 520);
          }
        }
      case 'doodle':
        final step = g['step'];
        if (step == was?['step']) {
          if (g['revote'] == true && was?['revote'] != true) Sound.say('tie');
          return;
        }
        if (step == 'draw') {
          Sound.play('roll');
          Sound.say('draw_now', after: 2700);
          if (!Device.inFront) Device.notify('Time to draw', '${g['word']}');
        } else if (step == 'collect') {
          Sound.say('times_up');
          Buzz.solid();
        } else if (step == 'vote') {
          Sound.say('vote', after: 700);
        } else if (step == 'pick' && g['picker'] == me) {
          Sound.play('turn', .6);
          Buzz.solid();
        }
    }
  }

  void _end(MatchView m, bool playing, String me) {
    final last = m.phase == Phase.matchEnd;
    final w = last ? m.champs : m.winners ?? const [];
    if (m.kind == 'bingo' && (m.winners?.isNotEmpty ?? false)) Sound.say('bingo');
    final after = m.kind == 'bingo' ? 900 : 350;
    if (w.isEmpty) {
      Sound.play('boing');
      if (!Sound.own('any', after: after)) Sound.sayOne(['tie', 'barabar', if (!last) 'phir_se'], after: after);
    } else if (w.contains(me)) {
      Sound.play('win');
      Buzz.solid();
      last && leveledUp.value != null ? Sound.say('level_up', after: after + 900) : null;
      if (!Sound.own('win', after: after)) Sound.sayOne(last ? ['you_win', 'king', 'aag'] : ['shabash', 'wah', 'maza', 'hosh', 'aag'], after: after);
    } else if (playing) {
      Sound.play(last ? 'trombone' : 'lose');
      Buzz.bad();
      if (!Sound.own('lose', after: last ? 1500 : after)) {
        Sound.sayOne(last ? ['khatam', 'bhains', 'kismat'] : ['oh_no', 'arre_yaar', 'baap_re', 'kya_tha'], after: last ? 1500 : after);
      }
    } else {
      Sound.play('win');
    }
  }
}
