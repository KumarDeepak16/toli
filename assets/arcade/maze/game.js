// Maze race: one maze for all, the first at the star wins. My player leaves a line. Of the others
// only the players themselves show, where they are right now.
(function () {
  var q = new URLSearchParams(location.hash.slice(1)), num = function (k, or, max) { var n = +q.get(k); return q.get(k) !== null && n >= 0 && n <= max ? Math.floor(n) : or; };
  var form = Maze.names[num('form', 0, 3)], level = num('level', 0, 2), seat = num('seat', 0, 7), mine = '#' + (/^[0-9a-f]{6}$/i.test(q.get('me')) ? q.get('me') : 'ff6040'), playing = q.get('look') !== '1';
  // Top of a wall, its foot, and the sky behind the board.
  var LOOK = { square: ['#5db4ff', '#1b63b3', '#cfe8ff', '#f1f8ff'], round: ['#a98bff', '#5232b5', '#e2d9ff', '#f8f5ff'], honey: ['#ffbf40', '#b96c00', '#ffe9bd', '#fff9ec'], triangle: ['#45d596', '#0c7347', '#cdf3e0', '#f3fcf7'] }[form];
  var g = Maze.make(form, level), total = g.far[g.start], still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  // In cells: how thick a wall is, and the board. How far the top of a wall leans away from its foot
  // is the angle we look from: [0, 0] is straight from above.
  var THICK = form === 'honey' ? .16 : .19, SLAB = .3, LEAN = [0, form === 'honey' ? .26 : .34], lean = LEAN.slice(), rise = .12, MOST_X = .4, MOST_Y = .52;
  var $ = function (id) { return document.getElementById(id); }, floor = $('floor').getContext('2d'), trail = $('line').getContext('2d'), walls = $('walls').getContext('2d'), P = $('play').getContext('2d'), star = new Image();
  star.src = 'star.webp';
  document.body.style.background = 'linear-gradient(' + LOOK[2] + ',' + LOOK[3] + ')';

  // ---- the board, drawn once
  var W, H, S, X, Y, D, box = { x1: 1e9, y1: 1e9, x2: -1e9, y2: -1e9 };
  g.rim.forEach(function (w) { (w.r ? [[-w.r, -w.r], [w.r, w.r]] : [[w[0], w[1]], [w[2], w[3]]]).forEach(function (p) { box.x1 = Math.min(box.x1, p[0]); box.y1 = Math.min(box.y1, p[1]); box.x2 = Math.max(box.x2, p[0]); box.y2 = Math.max(box.y2, p[1]); }); });
  function mix(a, b, t) { var x = parseInt(a.slice(1), 16), y = parseInt(b.slice(1), 16), m = function (s) { return Math.round((x >> s & 255) * (1 - t) + (y >> s & 255) * t); }; return 'rgb(' + m(16) + ',' + m(8) + ',' + m(0) + ')'; }
  function clear(c, world) { c.setTransform(D, 0, 0, D, 0, 0); c.clearRect(0, 0, W, H); if (world) c.setTransform(S * D, 0, 0, S * D, X * D, Y * D); c.lineCap = c.lineJoin = 'round'; }
  var lines;
  function size() {
    var bottom = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--bottom')) || 0, pad = .2;
    W = innerWidth; H = innerHeight; D = Math.min(3, devicePixelRatio || 1);
    [floor, trail, walls, P].forEach(function (c) { c.canvas.width = W * D; c.canvas.height = H * D; });
    var top = arcade.top + 14, room = H - bottom - 82 - top, bw = box.x2 - box.x1 + pad * 2, bh = box.y2 - box.y1 + pad * 2 + LEAN[1] + SLAB;
    S = Math.min((W - 24) / bw, room / bh, 64);
    X = W / 2 - (box.x1 + box.x2) / 2 * S;
    Y = top + room / 2 - ((box.y1 + box.y2) / 2 + (SLAB - LEAN[1]) / 2) * S;
    ground();
    raise();
    mark();
  }
  /** The board under the maze: as big as the maze, no frame around it. */
  function ground() {
    var c = floor, area = new Path2D(), all = g.rim.slice();
    clear(c, true);
    if (g.shapes.length) g.shapes.forEach(function (p) { p.forEach(function (v, k) { k ? area.lineTo(v[0], v[1]) : area.moveTo(v[0], v[1]); }); area.closePath(); });
    else area.arc(0, 0, box.x2, 0, 7);
    c.lineWidth = THICK * 1.1;
    var steps = Math.max(4, Math.ceil(SLAB * S * D / 2));
    c.shadowColor = LOOK[1] + '66'; c.shadowBlur = 34 * D; c.shadowOffsetY = 16 * D;
    for (var i = steps; i >= 0; i--) {
      c.save(); c.translate(0, SLAB * i / steps); c.fillStyle = c.strokeStyle = mix(LOOK[1], '#0b1030', .28 * i / steps); c.stroke(area); c.fill(area); c.restore();
      c.shadowColor = 'transparent';
    }
    c.fillStyle = mix(LOOK[2], '#ffffff', .62); c.fill(area);
    var goal = g.cells[g.goal], door = g.cells[g.start], glow = c.createRadialGradient(goal.x, goal.y, 0, goal.x, goal.y, 2.4);
    glow.addColorStop(0, '#ffcf4acc'); glow.addColorStop(1, '#ffcf4a00');
    c.save(); c.clip(area); c.fillStyle = glow; c.fillRect(goal.x - 3, goal.y - 3, 6, 6); c.restore();
    c.fillStyle = LOOK[0] + '55'; c.beginPath(); c.arc(door.x, door.y, .4, 0, 7); c.fill();
    lines = new Path2D();
    g.cells.forEach(function (a, i) { a.near.forEach(function (n) { if (!n.open && n.to > i) all.push(n.wall); }); });
    all.forEach(function (w) { if (w.r) { lines.moveTo(Math.cos(w.a) * w.r, Math.sin(w.a) * w.r); lines.arc(0, 0, w.r, w.a, w.b); } else { lines.moveTo(w[0], w[1]); lines.lineTo(w[2], w[3]); } });
    // Their shade on the floor.
    c.save(); c.clip(area); c.translate(.11, .12); c.strokeStyle = LOOK[1] + '2b'; c.lineWidth = THICK * 1.5; c.stroke(lines); c.restore();
  }
  /** The walls, layer on layer from the foot to the top, as seen from the angle of now. */
  function raise() {
    var c = walls, x = -lean[0] * rise, y = -lean[1] * rise, steps = Math.max(2, Math.ceil(Math.hypot(x, y) * S * D / 2));
    clear(c, true);
    c.lineWidth = THICK;
    for (var i = 0; i <= steps; i++) { c.save(); c.translate(x * i / steps, y * i / steps); c.strokeStyle = i === steps ? LOOK[0] : mix(LOOK[1], LOOK[0], .5 * i / steps); c.stroke(lines); c.restore(); }
    c.save(); c.translate(x - THICK * .1, y - THICK * .2); c.strokeStyle = '#ffffff8c'; c.lineWidth = THICK * .26; c.stroke(lines); c.restore();
  }

  // ---- the angle: drag the round button, or tap it to look straight from above and back
  var pad = $('tilt'), knob = pad.firstElementChild, grip = null, aim = LEAN.slice(), flat = false, born = 0;
  try { var kept = JSON.parse(localStorage.getItem('maze angle')); if (Array.isArray(kept) && kept.length === 2 && kept.every(function (v) { return typeof v === 'number' && Math.abs(v) <= MOST_Y; })) aim = lean = kept; } catch (x) {}
  function show() { knob.style.transform = 'translate(' + aim[0] / MOST_X * 13 + 'px,' + (1 - 2 * aim[1] / MOST_Y) * 13 + 'px)'; }
  pad.addEventListener('pointerdown', function (e) { e.stopPropagation(); try { pad.setPointerCapture(e.pointerId); } catch (x) {} grip = { id: e.pointerId, x: e.clientX, y: e.clientY, at: aim.slice(), moved: false }; });
  pad.addEventListener('pointermove', function (e) {
    e.stopPropagation();
    if (!grip || e.pointerId !== grip.id) return;
    var dx = e.clientX - grip.x, dy = e.clientY - grip.y;
    if (Math.hypot(dx, dy) > 5) grip.moved = true;
    if (!grip.moved) return;
    aim = [Math.max(-MOST_X, Math.min(MOST_X, grip.at[0] + dx / 90 * MOST_X)), Math.max(0, Math.min(MOST_Y, grip.at[1] - dy / 90 * MOST_Y))];
    show();
  });
  ['pointerup', 'pointercancel'].forEach(function (n) { pad.addEventListener(n, function (e) {
    e.stopPropagation();
    if (!grip) return;
    if (!grip.moved) { aim = aim[1] > .06 || Math.abs(aim[0]) > .06 ? [0, 0] : LEAN.slice(); arcade.buzz(); show(); }
    grip = null;
    try { localStorage.setItem('maze angle', JSON.stringify(aim)); } catch (x) {}
  }); });
  show();
  /** Before the start everything is seen from above. Then the walls spring up. */
  function turn(now, dt) {
    var was = [lean[0], lean[1], rise], k = still ? 1 : 1 - Math.exp(-dt * 14);
    lean = [lean[0] + (aim[0] - lean[0]) * k, lean[1] + (aim[1] - lean[1]) * k];
    if (on && !born) born = now;
    if (born && rise !== 1) { var t = (now - born) / 1000; rise = still || t > 1.1 ? 1 : 1 - .88 * Math.exp(-t * 6) * Math.cos(t * 13); }
    if (Math.abs(was[0] - lean[0]) + Math.abs(was[1] - lean[1]) > .0008 || was[2] !== rise) raise();
  }

  // ---- runners. A step takes everyone the same time.
  function runner(i, color) { return { seat: i, color: color, path: [g.start], i: 0, t: 0, rest: 0, face: null, x: 0 }; }
  function advance(r, steps) {
    while (r.i < r.path.length - 1) {
      if (steps < 1 - r.t) { r.t += steps; return; }
      steps -= 1 - r.t; r.i++; r.t = 0;
    }
  }
  var me = runner(seat, mine), speed = [7, 8, 9][level], on = false, done = false, others = {}, faces = {};
  /** The players look as they do in the app: it sends their pictures. */
  arcade.face = function (i, url) { var e = new Image(); e.onload = function () { faces[i] = e; }; e.src = url; };

  // ---- one finger: the player goes as far as the finger does, and stops when it stops
  // [pull] is what the finger moved and the player has not followed yet, in cells.
  var pull = [0, 0], held = false, finger, fx, fy, GAIN = 1.3, NEED = .56, MOST = 1.6;
  function cut(max) { var l = Math.hypot(pull[0], pull[1]); if (l > max) pull = [pull[0] / l * max, pull[1] / l * max]; }
  addEventListener('pointerdown', function (e) { held = true; finger = e.pointerId; pull = [0, 0]; fx = e.clientX; fy = e.clientY; });
  addEventListener('pointermove', function (e) {
    if (!held || e.pointerId !== finger) return;
    pull = [pull[0] + (e.clientX - fx) * GAIN / S, pull[1] + (e.clientY - fy) * GAIN / S];
    fx = e.clientX; fy = e.clientY;
    // Too fast to follow: the rest is dropped, so nobody runs on by himself.
    cut(MOST);
    if (on) $('hint').style.opacity = 0;
  });
  ['pointerup', 'pointercancel'].forEach(function (n) { addEventListener(n, function (e) { if (e.pointerId === finger) { held = false; pull = [0, 0]; } }); });
  addEventListener('keydown', function (e) { var d = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] }[e.code]; if (d) pull = d; });

  function toward(a, b) { var u = g.cells[a], v = g.cells[b], l = Math.hypot(v.x - u.x, v.y - u.y) || 1; return [(v.x - u.x) / l, (v.y - u.y) / l, l]; }
  /** The next cell from [here] the finger pulls to, or -1. More than half a step is needed, so it never shakes between two. */
  function choose(here) {
    var best = -1, top = 0, way;
    g.cells[here].near.forEach(function (n) {
      if (!n.open) return;
      var d = toward(here, n.to), part = (d[0] * pull[0] + d[1] * pull[1]) / d[2];
      if (part > NEED && part > top) { top = part; best = n.to; way = d; }
    });
    if (best >= 0) pull = [pull[0] - way[0] * way[2], pull[1] - way[1] * way[2]];
    // Against a wall: do not save it up, or the next turn would come late.
    else cut(.8);
    return best;
  }
  function run(steps) {
    for (var guard = 0; guard < 9 && steps > 0; guard++) {
      if (me.i === me.path.length - 1) {
        var n = choose(me.path[me.i]);
        if (n < 0) return;
        me.path.push(n);
        told = true;
      }
      var before = me.i, need = 1 - me.t;
      advance(me, Math.min(steps, need));
      if (me.i === before) return;
      steps -= need;
      reached(me.path[me.i]);
      if (done) return;
    }
  }
  /** The way from the door to here without detours, and all the detours. */
  var route = [g.start], lost = [];
  function reached(cell) {
    var k = route.indexOf(cell);
    if (k >= 0) { if (k < route.length - 1) lost.push(route.slice(k)); route.length = k + 1; } else route.push(cell);
    mark();
    arcade.score(Math.round(990 * Math.max(0, 1 - g.far[cell] / total)));
    if (cell !== g.goal) return;
    done = true;
    cheer();
    arcade.buzz(true);
    arcade.over(1000, true);
  }

  // ---- my line, on the floor and so behind the walls. Round at every corner.
  function way(c, cells, end) {
    var p = cells.map(function (i) { return [g.cells[i].x, g.cells[i].y]; });
    if (end) p.push(end);
    c.beginPath(); c.moveTo(p[0][0], p[0][1]);
    for (var i = 1; i < p.length - 1; i++) c.arcTo(p[i][0], p[i][1], p[i + 1][0], p[i + 1][1], .3);
    c.lineTo(p[p.length - 1][0], p[p.length - 1][1]);
  }
  function mark(end) {
    var c = trail;
    clear(c, true);
    if (!playing) return;
    c.strokeStyle = mine; c.globalAlpha = .2; c.lineWidth = .2;
    lost.forEach(function (l) { way(c, l); c.stroke(); });
    way(c, route, end);
    c.globalAlpha = 1; c.strokeStyle = mix(mine, '#15141b', .22); c.lineWidth = .38; c.save(); c.translate(0, .05); c.stroke(); c.restore();
    c.strokeStyle = mine; c.stroke();
    c.strokeStyle = '#ffffff70'; c.lineWidth = .08; c.save(); c.translate(-.03, -.07); c.stroke(); c.restore();
  }

  // ---- the others
  var told = false, sent = 0;
  /** My last cells and where in my way they belong, so a lost one comes again. */
  function tell(now) {
    if (!told || now - sent < 140) return;
    sent = now; told = false;
    var from = Math.max(0, me.path.length - 24);
    arcade.peek([0, 0, 0, 0, 0, 0, me.path.length, from].concat(me.path.slice(from)));
  }
  function near(a, b) { return g.cells[a].near.some(function (n) { return n.open && n.to === b; }); }
  arcade.onSpot = function (i, s) {
    var r = others[i], from = s[7], next = s.slice(8);
    // Only a way that exists in this maze, joined to what is known.
    if (!r || !(from >= 0 && from <= r.path.length) || !next.every(function (c, k) { return g.cells[c] && (k ? near(next[k - 1], c) : from ? near(r.path[from - 1], c) || c === r.path[from] : c === g.start); })) return;
    r.path = r.path.slice(0, from).concat(next);
    if (r.i > r.path.length - 1) { r.i = r.path.length - 1; r.t = 0; }
  };
  /** A CPU has only a score. It walks a good way, as far as the score says. */
  function cpu(r, n) {
    if (!r.way) {
      r.way = [g.start];
      for (var c = g.start; c !== g.goal;) {
        var down = g.cells[c].near.filter(function (x) { return x.open && g.far[x.to] === g.far[c] - 1; });
        r.way.push(c = down[(r.seat + r.way.length) % down.length].to);
      }
    }
    r.path = r.way.slice(0, Math.max(r.path.length, Math.round(n / 1000 * (r.way.length - 1)) + 1));
  }
  function meet() {
    arcade.friends.forEach(function (f) {
      if (!(f.i >= 0 && f.i < 8)) return;
      var r = others[f.i] || (others[f.i] = runner(f.i, /^#[0-9a-f]{6}$/i.test(f.c) ? f.c : '#6c7086'));
      if (f.cpu) cpu(r, f.n);
    });
  }

  // ---- drawing
  /** Where [r] stands on the floor. Others stand a little beside the middle, so nobody hides another. */
  function spot(r, mineToo) {
    var a = g.cells[r.path[r.i]], n = r.path[r.i + 1], b = n === undefined ? a : g.cells[n], off = mineToo ? 0 : .15, v = r.seat * 2.4;
    return [a.x + (b.x - a.x) * r.t + Math.cos(v) * off, a.y + (b.y - a.y) * r.t + Math.sin(v) * off * .6, b.x - a.x];
  }
  function draw(r, strong, now) {
    var c = P, p = spot(r, strong), moves = r.i < r.path.length - 1, z = (strong ? 1.28 : 1.02) * (form === 'triangle' ? .86 : 1), up = 0, flat = 0;
    if (moves) r.rest = now;
    // One hop for each step: long in the air, flat on the ground. After the last one it settles like jelly.
    if (!still) {
      if (moves) { up = Math.sin(Math.PI * r.t) * .26; flat = Math.cos(2 * Math.PI * r.t) * .13; }
      else { var s = (now - r.rest) / 1000; flat = Math.cos(s * 17) * .16 * Math.exp(-s * 5) + Math.sin(now / 420 + r.seat) * .018; }
      if (done && strong) up = Math.abs(Math.sin(now / 170)) * .5;
      r.x += ((moves ? Math.sign(Math.round(p[2] * 9)) * .17 : 0) - r.x) * .2;
    }
    var foot = p[1] + .2;
    c.globalAlpha = strong ? .30 : .2; c.fillStyle = '#15204a';
    c.beginPath(); c.ellipse(p[0], foot, z * (.32 - up * .3), z * (.13 - up * .12), 0, 0, 7); c.fill();
    c.globalAlpha = strong ? 1 : .74;
    c.save(); c.translate(p[0], foot - up); c.rotate(r.x); c.scale(1 + flat, 1 - flat);
    var e = faces[r.seat];
    if (e) c.drawImage(e, -z / 2, -z * .97, z, z);
    else {
      c.fillStyle = r.color; c.beginPath(); c.arc(0, -z * .38, z * .38, 0, 7); c.fill();
      c.fillStyle = '#ffffff80'; c.beginPath(); c.ellipse(-z * .13, -z * .58, z * .1, z * .06, -.6, 0, 7); c.fill();
      c.fillStyle = '#15141b'; [-1, 1].forEach(function (s) { c.beginPath(); c.ellipse(s * z * .13, -z * .37, z * .05, z * .085, 0, 0, 7); c.fill(); });
    }
    c.restore();
    c.globalAlpha = 1;
    // A wall in front covers the feet.
    var x = (p[0] - z / 2) * S + X, y = (p[1] + .1) * S + Y, w = z * S, h = .52 * S;
    c.setTransform(D, 0, 0, D, 0, 0); c.drawImage(walls.canvas, x * D, y * D, w * D, h * D, x, y, w, h); c.setTransform(S * D, 0, 0, S * D, X * D, Y * D);
  }
  var bits = [];
  function cheer() {
    var s = g.cells[g.goal];
    if (!still) for (var i = 0; i < 46; i++) { var v = i * 2.4, f = 2 + (i * 7 % 10) / 3; bits.push({ x: s.x, y: s.y - .4, u: Math.cos(v) * f, v: Math.sin(v) * f - 3.4, c: ['#ffb020', '#f7508f', '#3b78ff', '#22b573', '#8b63f5'][i % 5], t: 0 }); }
  }
  var last = 0;
  function frame(now) {
    requestAnimationFrame(frame);
    var dt = Math.min(.05, (now - last) / 1000), was = me.i + me.t;
    last = now;
    turn(now, dt);
    meet();
    if (on && !done && playing) run(speed * dt);
    if (on) tell(now);
    if (me.i + me.t !== was) { var m = spot(me, true); mark(done ? null : [m[0], m[1]]); }
    clear(P, true);
    var goal = g.cells[g.goal], bob = still ? 0 : Math.sin(now / 300) * .07, all = Object.keys(others).map(function (k) { return others[k]; });
    all.forEach(function (r) {
      var behind = r.path.length - 1 - r.i;
      // What the network was late with is made up for.
      if (on) advance(r, speed * dt * (1 + Math.max(0, behind - 2) * .25));
    });
    P.fillStyle = '#15204a2e'; P.beginPath(); P.ellipse(goal.x, goal.y + .22, .32 - bob, .12 - bob * .4, 0, 0, 7); P.fill();
    if (star.complete && star.naturalWidth) P.drawImage(star, goal.x - .62, goal.y - .86 + bob, 1.24, 1.24);
    // Who is further down stands in front. Mine is always on top.
    all.sort(function (a, b) { return spot(a)[1] - spot(b)[1]; }).forEach(function (r) { draw(r, false, now); });
    if (playing) draw(me, true, now);
    bits = bits.filter(function (b) { b.t += dt; b.x += b.u * dt; b.y += b.v * dt; b.v += 9 * dt; P.globalAlpha = Math.max(0, 1 - b.t / 1.3); P.fillStyle = b.c; P.save(); P.translate(b.x, b.y); P.rotate(b.t * 7 + b.u); P.fillRect(-.09, -.05, .18, .1); P.restore(); return b.t < 1.3; });
    P.globalAlpha = 1;
  }

  addEventListener('resize', size);
  size();
  if (!playing) $('hint').textContent = '';
  // Somebody who only looks on sees everyone, so there is nobody to choose.
  arcade.watch = arcade.watchScore = function () {};
  star.decode().catch(function () {}).then(function () {
    requestAnimationFrame(frame);
    arcade.ready(function () { on = true; }, function () { on = false; });
  });
  window.race = { g: g, me: me, others: others, toward: toward, scale: function () { return S; } };
})();
