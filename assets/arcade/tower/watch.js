// Watching a friend's tower once you are out. The one who plays sends where everything is ten
// times a second, as plain numbers; this page puts the same things in the same places and the
// game's own painters draw them. A CPU has no tower of its own: the page builds one along with
// its score.
(function () {
  var STATES = ['SWING', 'BEFORE_DROP', 'DROP', 'LAND', 'ROTATE_LEFT', 'ROTATE_RIGHT', 'OUT'], HEAD = 8, EACH = 7;
  var game, mine, model, mode = '', shots = [], cpu = 0, owed = 0, floors = 0;
  function r(n) { return Math.round((n || 0) * 1e4) / 1e4; }
  function blocks() { return game.instancesObj.default.filter(function (i) { return /^block_/.test(i.name); }); }
  function nothing() {}

  /** Widths are the measure for everything, and what stands on the ground is counted from below, so any two screens agree. */
  function shot() {
    var W = game.width, H = game.height, hook = game.getInstance('hook'), out = [r((H - (game.getVariable('BACKGROUND_IMG_OFFSET_HEIGHT') || 0)) / W), r((game.getVariable('BACKGROUND_LINEAR_GRADIENT_OFFSET_HEIGHT') || 0) / H), game.getVariable('SUCCESS_COUNT') || 0, game.getVariable('FAILED_COUNT') || 0, game.getVariable('GAME_SCORE') || 0, r(hook.x / W), r(hook.y / W), r(hook.angle)];
    blocks().filter(function (b) { return b.visible && b.ready; }).slice(-7).forEach(function (b) {
      var s = STATES.indexOf(b.status), hangs = s === 0;
      out.push(+b.name.slice(6), s, r((hangs ? b.weightX : b.x) / W), r((hangs ? b.weightY : H - b.y) / W), r(b.rotate), b.perfect ? 1 : 0, 0);
    });
    return out;
  }

  var sent = 0;
  function tell() {
    var now = performance.now();
    if (mode || !arcade.watched || now - sent < 100) return;
    sent = now;
    arcade.peek(shot());
  }

  function put(a, b, k) {
    var W = game.width, H = game.height, mix = function (i) { return a[i] + (b[i] - a[i]) * k; };
    game.setVariable('BACKGROUND_IMG_OFFSET_HEIGHT', H - mix(0) * W || .001);
    game.setVariable('BACKGROUND_LINEAR_GRADIENT_OFFSET_HEIGHT', mix(1) * H);
    if (b[2] > (game.getVariable('SUCCESS_COUNT') || 0)) game.playAudio('drop');
    game.setVariable('SUCCESS_COUNT', b[2]);
    game.setVariable('FAILED_COUNT', b[3]);
    game.setVariable('GAME_SCORE', b[4]);
    var hook = game.getInstance('hook');
    hook.x = mix(5) * W;
    hook.y = mix(6) * W;
    hook.angle = mix(7);
    var before = {}, had = {};
    for (var i = HEAD; i < a.length; i += EACH) before[a[i]] = i;
    blocks().forEach(function (x) { had[x.name] = x; });
    var next = [];
    for (i = HEAD; i < b.length; i += EACH) {
      var x = had['block_' + b[i]] || new model.constructor({ name: 'block_' + b[i], painter: model.painter }), j = before[b[i]], same = j !== undefined && (a[j + 1] === 0) === (b[i + 1] === 0);
      var at = function (o) { return same ? a[j + o] + (b[i + o] - a[j + o]) * k : b[i + o]; };
      x.updateWidth(W * .25);
      x.updateHeight(W * .25 * .71);
      x.status = STATES[b[i + 1]] === 'BEFORE_DROP' ? 'DROP' : STATES[b[i + 1]];
      x.ready = true;
      x.rotate = at(4);
      x.perfect = !!b[i + 5];
      if (b[i + 1] === 0) { x.weightX = at(2) * W; x.weightY = at(3) * W; } else { x.x = at(2) * W; x.y = H - at(3) * W; }
      next.push(x);
    }
    game.instancesObj.default = game.instancesObj.default.filter(function (i) { return !/^block_/.test(i.name); }).concat(next);
  }

  /** A little in the past, so there is always a next shot to move towards. */
  function follow() {
    var t = performance.now() - 160;
    while (shots.length > 2 && shots[1].t <= t) shots.shift();
    if (!shots.length) return;
    var a = shots[0], b = shots[1] || a;
    put(a.s, b.s, b === a ? 1 : Math.max(0, Math.min(1, (t - a.t) / (b.t - a.t))));
  }

  /** One floor for each time the score of the CPU went up. */
  function build() {
    var n = game.getVariable('BLOCK_COUNT'), b = n && game.getInstance('block_' + n), line = game.getInstance('line');
    game.setVariable('GAME_SCORE', cpu);
    if (!owed || !b || b.status !== 'SWING' || game.checkTimeMovement('HOOK_DOWN_MOVEMENT') || game.checkTimeMovement('HOOK_UP_MOVEMENT') || !line) return;
    var want = blocks().some(function (x) { return x.status === 'LAND'; }) ? line.x + b.width : game.width / 2;
    if (Math.abs(b.weightX - want) > b.width * .22) return;
    owed--;
    mine.tap();
  }

  function clear() {
    shots = [];
    ['tutorial', 'tutorial-arrow'].forEach(function (n) { game.removeInstance(n); });
    game.instancesObj.default = game.instancesObj.default.filter(function (i) { return !/^block_/.test(i.name); });
    game.timeMovement = {};
    game.timeMovementStartArr = [];
    game.timeMovementFinishArr = [];
    ['BLOCK_COUNT', 'SUCCESS_COUNT', 'FAILED_COUNT', 'PERFECT_COUNT', 'GAME_SCORE', 'BACKGROUND_IMG_OFFSET_HEIGHT', 'BACKGROUND_LINEAR_GRADIENT_OFFSET_HEIGHT', 'HARD_MODE'].forEach(function (n) { game.setVariable(n, 0); });
    game.setVariable('GAME_START_NOW', true);
    ['hook', 'line'].forEach(function (n) {
      var i = game.getInstance(n), old = mine[n];
      i.action = mode === 'cpu' ? old : nothing;
      i.ready = false;
    });
  }

  window.watchTower = {
    get on() { return !!mode; },
    init: function (g) {
      game = g;
      mine = { start: g.startAnimate, update: g.updateInstances, tap: g.touchStartListener, hook: g.getInstance('hook').action, line: g.getInstance('line').action };
      var add = g.addInstance;
      // The first floor ever made shows how to make more.
      g.addInstance = function (i, layer) { if (!model && /^block_/.test(i.name)) model = i; return add.call(g, i, layer); };
    },
    tick: tell,
  };
  arcade.onPeek = function (s) { if (mode === 'friend') shots.push({ t: performance.now(), s: s }); };
  arcade.watch = function (who) {
    mode = who.cpu ? 'cpu' : 'friend';
    game.touchStartListener = nothing;
    if (!model) { game.setVariable('GAME_START_NOW', true); mine.start(game, 0); }
    clear();
    if (who.cpu) {
      cpu = who.n;
      owed = 0;
      game.startAnimate = mine.start;
      game.updateInstances = function (t) { mine.update.call(game, t); build(); };
      // It has a few floors already, and so does the counter.
      owed = who.n > 0 ? 1 : 0;
    } else {
      game.startAnimate = nothing;
      game.updateInstances = function (t) { follow(); mine.update.call(game, t); };
    }
  };
  arcade.watchScore = function (n) { if (mode === 'cpu' && n > cpu) { cpu = n; owed = Math.min(2, owed + 1); } };
})();
