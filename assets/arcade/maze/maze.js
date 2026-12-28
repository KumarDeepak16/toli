// One maze, the same for everyone (Math.random is shared, see bridge.js), in four patterns and three
// levels. A cell is { x, y, near: [{ to, wall, open }] }, a wall a line [x1, y1, x2, y2] or a piece
// of a circle { r, a, b }.
var Maze = (function () {
  // By level: how big, and how many dead ends are opened into a second way round.
  var SIZE = { square: [[8, 13], [11, 18], [15, 25]], round: [6, 8, 11], honey: [[7, 12], [9, 15], [11, 19]], triangle: [[9, 9], [13, 13], [17, 17]] }, LOOPS = [.6, .4, .2];
  var any = function (n) { return Math.floor(Math.random() * n); };

  function join(g, a, b, wall) { g.cells[a].near.push({ to: b, wall: wall, open: false }); g.cells[b].near.push({ to: a, wall: wall, open: false }); }
  /** Cells given by their corners. Two that share a side are neighbours, a side of only one is outer wall. */
  function tiled(polys) {
    var g = { cells: [], rim: [], shapes: polys }, sides = {};
    polys.forEach(function (p, i) {
      var x = 0, y = 0;
      p.forEach(function (c) { x += c[0] / p.length; y += c[1] / p.length; });
      g.cells.push({ x: x, y: y, near: [] });
      p.forEach(function (c, k) {
        var d = p[(k + 1) % p.length], ends = [c, d].map(function (v) { return Math.round(v[0] * 50) + ',' + Math.round(v[1] * 50); }).sort().join(' '), wall = [c[0], c[1], d[0], d[1]];
        if (sides[ends]) { join(g, sides[ends].i, i, wall); sides[ends] = null; } else sides[ends] = { i: i, wall: wall };
      });
    });
    for (var k in sides) if (sides[k]) g.rim.push(sides[k].wall);
    return g;
  }

  var forms = {
    square: function (s) {
      var p = [];
      for (var y = 0; y < s[1]; y++) for (var x = 0; x < s[0]; x++) p.push([[x, y], [x + 1, y], [x + 1, y + 1], [x, y + 1]]);
      return tiled(p);
    },
    honey: function (s) {
      var p = [], h = 1 / Math.sqrt(3);
      for (var y = 0; y < s[1]; y++) for (var x = 0; x < s[0] - (y % 2); x++) {
        var c = [];
        for (var k = 0; k < 6; k++) c.push([x + (y % 2) / 2 + h * Math.sin(k * Math.PI / 3), y * h * 1.5 - h * Math.cos(k * Math.PI / 3)]);
        p.push(c);
      }
      return tiled(p);
    },
    triangle: function (s) {
      var p = [], e = 1.5, h = e * Math.sqrt(3) / 2;
      for (var y = 0; y < s[1]; y++) for (var k = 0; k < s[0]; k++) {
        var x = k * e / 2, t = y * h, b = t + h;
        p.push((k + y) % 2 ? [[x - e / 2, t], [x + e / 2, t], [x, b]] : [[x, t], [x + e / 2, b], [x - e / 2, b]]);
      }
      return tiled(p);
    },
    round: function (n) {
      var g = { cells: [{ x: 0, y: 0, near: [] }], rim: [{ r: n + 1, a: 0, b: 2 * Math.PI }], shapes: [] }, rows = [[0]], count = 6;
      for (var r = 1; r <= n; r++) {
        if (r > 1 && 2 * Math.PI * r / count > 1.8) count *= 2;
        var row = [], step = 2 * Math.PI / count;
        for (var k = 0; k < count; k++) {
          var a = k * step, m = a + step / 2, id = g.cells.length;
          g.cells.push({ x: Math.cos(m) * (r + .5), y: Math.sin(m) * (r + .5), near: [] });
          row.push(id);
          join(g, rows[r - 1][Math.floor(k * rows[r - 1].length / count)], id, { r: r, a: a, b: a + step });
          if (k) join(g, id - 1, id, [Math.cos(a) * r, Math.sin(a) * r, Math.cos(a) * (r + 1), Math.sin(a) * (r + 1)]);
        }
        join(g, row[count - 1], row[0], [r, 0, r + 1, 0]);
        rows.push(row);
      }
      return g;
    },
  };

  /** How many steps every cell is from [from], through open walls. */
  function far(g, from) {
    var d = g.cells.map(function () { return -1; }), todo = [from];
    d[from] = 0;
    for (var i = 0; i < todo.length; i++) g.cells[todo[i]].near.forEach(function (n) { if (n.open && d[n.to] < 0) { d[n.to] = d[todo[i]] + 1; todo.push(n.to); } });
    return d;
  }
  function open(g, a, n) { n.open = true; g.cells[n.to].near.forEach(function (m) { if (m.to === a) m.open = true; }); }
  function most(list, of) { return list.reduce(function (a, b) { return of(b) > of(a) ? b : a; }); }

  function carve(form, level) {
    var g = forms[form](SIZE[form][level]), ids = g.cells.map(function (c, i) { return i; }), high = Math.min.apply(null, g.cells.map(function (c) { return c.y; })), low = Math.max.apply(null, g.cells.map(function (c) { return c.y; }));
    var up = ids.filter(function (i) { return g.cells[i].y < high + .3; }), edge = ids.filter(function (i) { var c = g.cells[i]; return form === 'round' ? Math.hypot(c.x, c.y) > SIZE.round[level] : c.y > low - .3; });
    // Out at the top, or in the middle of a round one.
    g.goal = form === 'round' ? 0 : up[any(up.length)];
    // Growing tree: mostly on from the newest cell, for long ways, now and then from any other, for more turns to choose.
    var seen = {}, live = [g.goal];
    seen[g.goal] = 1;
    while (live.length) {
      var at = Math.random() < .74 ? live.length - 1 : any(live.length), a = live[at], next = g.cells[a].near.filter(function (n) { return !seen[n.to]; });
      if (!next.length) { live.splice(at, 1); continue; }
      var n = next[any(next.length)];
      open(g, a, n);
      seen[n.to] = 1;
      live.push(n.to);
    }
    // Loops, so there is more than one way, but never a big short cut.
    var d = far(g, g.goal), long = d[most(edge, function (i) { return d[i]; })];
    ids.forEach(function (i) {
      if (i === g.goal || g.cells[i].near.filter(function (n) { return n.open; }).length !== 1 || Math.random() > LOOPS[level]) return;
      var shut = g.cells[i].near.filter(function (n) { return !n.open && n.to !== g.goal && Math.abs(d[n.to] - d[i]) < long * .28; });
      if (shut.length) open(g, i, shut[any(shut.length)]);
    });
    g.far = far(g, g.goal);
    // In at the other side, where the way is longest.
    g.start = most(edge, function (i) { return g.far[i]; });
    return g;
  }
  /** The best of some: a long way. */
  function make(form, level) {
    var best;
    for (var i = 0; i < 10; i++) { var g = carve(form, level); if (!best || g.far[g.start] > best.far[best.start]) best = g; }
    return best;
  }
  return { make: make, names: ['square', 'round', 'honey', 'triangle'] };
})();
