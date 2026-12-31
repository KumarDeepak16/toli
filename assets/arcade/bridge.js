// Joins a web game to Toli. The app opens index.html#seed=..&snd=1&lives=3, waits for "ready",
// starts everyone at the same moment with arcade.go(), and hears scores through one channel.
(function () {
  var q = new URLSearchParams(location.hash.slice(1)), s = (+q.get('seed') || 1) >>> 0;
  // The same luck on every phone.
  Math.random = function () {
    s = (s + 0x6d2b79f5) | 0;
    var t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  // The game fills the screen. The app's own bar lies over the top, this high.
  var top = +q.get('top') || 0;
  document.documentElement.style.setProperty('--top', top + 'px');
  document.documentElement.style.setProperty('--bottom', (+q.get('bottom') || 0) + 'px');
  function post(m) {
    m = JSON.stringify(m);
    window.Toli ? window.Toli.postMessage(m) : parent.postMessage(m, '*');
  }
  var start, stop, going = false, ended = false, best = 0, told = -1, timer = 0;
  function tell() {
    timer = 0;
    if (ended || told === best) return;
    told = best;
    post({ k: 'score', n: best });
  }
  window.arcade = {
    top: top,
    /** Misses until the end. 0 in the address is no limit. */
    lives: q.get('lives') === '0' ? Infinity : +q.get('lives') || 3,
    sound: q.get('snd') !== '0',
    /** The game can be played now. [onStart] runs when everyone starts, [onStop] when time is up. */
    ready: function (onStart, onStop) {
      start = onStart;
      stop = onStop;
      post({ k: 'ready' });
      if (going) start();
    },
    go: function () {
      if (going) return;
      going = true;
      if (start) start();
    },
    stop: function () {
      if (ended) return;
      ended = true;
      if (stop) stop();
    },
    /** At most one message a second, always with the newest number. */
    score: function (n) {
      best = Math.max(best, Math.round(n));
      if (!timer && !ended) timer = setTimeout(tell, 900);
    },
    /** This player is done. [won] ends the round for everyone: the race is over. */
    over: function (n, won) {
      if (ended) return;
      best = Math.max(best, Math.round(n));
      ended = true;
      post({ k: 'over', n: best, won: !!won });
    },
    /** Enough, by the player's own wish. */
    finish: function () {
      if (!going || ended) return;
      if (stop) stop();
      window.arcade.over(best);
    },
    /** The others: [{ i, n }], seat and score of each, sent whenever a score changes. */
    friends: [],
    /** Someone who is out looks on, so the page tells what it shows with peek(numbers). */
    watched: false,
    peek: function (s) { post({ k: 'peek', s: s }); },
    /** Set by games that can show another player: watch({ cpu, n }), watchScore(n), onPeek(numbers). */
    watch: null, watchScore: null, onPeek: null,
    buzz: function (hard) { post({ k: 'buzz', hard: !!hard }); },
  };
  document.addEventListener('contextmenu', function (e) { e.preventDefault(); });
})();
