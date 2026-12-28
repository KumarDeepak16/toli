// Plays every pattern and level of the maze with a finger, without a browser and in no time.
// node tool/maze_check.cjs
const fs = require('fs'), vm = require('vm'), dir = __dirname + '/../assets/arcade/';
const nothing = new Proxy(function () {}, { get: (_, k) => (k === 'canvas' ? {} : nothing), set: () => true, apply: () => nothing });
function world(form, level, seed, other) {
  const on = {}, said = [], frames = [];
  const w = { location: { hash: `#seed=${seed}&top=74&bottom=16&form=${form}&level=${level}&seat=${other ? 1 : 0}&me=ff6040` }, URLSearchParams, Math: Object.create(Math, Object.fromEntries(Object.getOwnPropertyNames(Math).map((k) => [k, { value: Math[k], writable: true }]))), performance, setTimeout: () => 1, innerWidth: 390, innerHeight: 844, devicePixelRatio: 1,
    parent: { postMessage: (m) => said.push(JSON.parse(m)) }, addEventListener: (n, f) => (on[n] = f), requestAnimationFrame: (f) => frames.push(f), getComputedStyle: () => ({ getPropertyValue: () => '16' }), Path2D: nothing.x, Image: function () { this.decode = () => ({ catch: () => ({ then: (f) => f() }) }); },
    document: { createElement: () => ({}), documentElement: { style: { setProperty() {} } }, body: { style: {} }, addEventListener() {}, getElementById: () => ({ style: {}, addEventListener() {}, firstElementChild: { style: {} }, getContext: () => new Proxy({ canvas: {} }, { get: (t, k) => t[k] ?? (() => nothing), set: () => true }) }) } };
  w.window = w; w.matchMedia = () => ({ matches: false }); w.Path2D = function () { return { lineTo() {}, moveTo() {}, closePath() {}, arc() {} }; };
  vm.createContext(w);
  for (const f of ['bridge.js', 'maze/maze.js', 'maze/game.js']) vm.runInContext(fs.readFileSync(dir + f, 'utf8'), w);
  return { w, on, said, frames };
}
function play(form, level, seed) {
  const { w, on, said, frames } = world(form, level, seed), { g, me } = w.race;
  w.arcade.go();
  const best = (at) => w.race.toward(at, g.cells[at].near.filter((n) => n.open).sort((a, b) => g.far[a.to] - g.far[b.to])[0].to), S = w.race.scale();
  // A finger as fast as a person's, that turns a moment after the way does. Odd seeds lift it now and then.
  let now = 0, x = 200, y = 600, down = false, swipes = 0, rested = false;
  const frame = () => { now += 16; frames.splice(0).forEach((f) => f(now)); };
  while (now < 90000 && !said.some((x) => x.k === 'over')) {
    if (!down) { on.pointerdown({ clientX: x, clientY: y }); down = true; swipes++; }
    const at = me.path[me.path.length - 1];
    if (at !== g.goal) { const [dx, dy] = best(at), px = Math.min(7, S * .3); on.pointermove({ clientX: (x += dx * px), clientY: (y += dy * px) }); }
    frame();
    if (seed % 2 && now % 640 === 0) { on.pointerup({}); down = false; }
    // The finger rests on the glass: the player may finish what was pulled, no more, and then stands still.
    if (!rested && me.path.length > 8 && at !== g.goal) {
      rested = true;
      const had = me.path.length;
      for (let i = 0; i < 60; i++) frame();
      if (me.path.length - had > 2) return { won: false, ran: me.path.length - had };
    }
  }
  // A second phone hears where the first one went, and shows the same way. Nonsense changes nothing.
  const b = world(form, level, seed, true), spots = said.filter((x) => x.k === 'peek').map((x) => x.s);
  b.w.arcade.friends = [{ i: 0, n: 0, c: '#3b78ff' }];
  b.w.arcade.go();
  b.frames.splice(0).forEach((f) => f(16));
  spots.forEach((x) => b.w.arcade.onSpot(0, x));
  const way = b.w.race.others[0].path, same = spots.length > 0 && spots.every((x) => x.length <= 80) && way.length > me.path.length - 6 && way.every((c, i) => c === me.path[i]);
  [[0, 0, 0, 0, 0, 0, 2, 0, 1e6], [0, 0, 0, 0, 0, 0, 9, 1e6, 0], [0, 0, 0, 0, 0, 0, 2, 1, g.start, g.goal]].forEach((x) => b.w.arcade.onSpot(0, x));
  if (!same || b.w.race.others[0].path.length !== way.length) return { won: false, seen: way.length, went: me.path.length };
  const forks = g.cells.filter((c) => c.near.filter((n) => n.open).length > 2).length;
  return { won: said.some((x) => x.k === 'over' && x.won), secs: now / 1000, swipes, way: g.far[g.start], lost: g.far.filter((x) => x < 0).length, forks, cells: g.cells.length };
}
let bad = 0;
for (const [f, name] of ['square', 'round', 'honey', 'triangle'].entries()) for (let level = 0; level < 3; level++) {
  const all = Array.from({ length: 40 }, (_, i) => play(f, level, i + 1)), ok = all.filter((x) => x.won && !x.lost), mid = (k) => ok.map((x) => x[k]).sort((a, b) => a - b)[ok.length >> 1];
  bad += all.length - ok.length;
  console.log(name.padEnd(9), level, `won ${ok.length}/40`, `cells ${mid('cells')} way ${mid('way')} forks ${mid('forks')} swipes ${mid('swipes')} best time ${mid('secs')?.toFixed(1)} s`, ok.length < 40 ? JSON.stringify(all.find((x) => !x.won || x.lost)) : '');
}
process.exit(bad ? 1 : 0);
