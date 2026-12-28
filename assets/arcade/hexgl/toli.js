// A race in Toli: one lap, everyone from the same line. The ship drives by itself and the thumbs
// only steer. Score is how much of the lap is done, 0 to 1000. A crash costs time, never the race.
(function () {
  var LAP = window.LAP, N = LAP.length, $ = function (id) { return document.getElementById(id); };
  var Ship = bkcore.hexgl.ShipControls.prototype, play = bkcore.Audio.play;
  bkcore.Audio.play = function (id) { if (arcade.sound && bkcore.Audio.sounds[id] && bkcore.Audio.sounds[id].src) play(id); };
  bkcore.Audio.stop = function () {};

  var hex = window.hexGL = new bkcore.hexgl.HexGL({
    document: document, container: $('main'), overlay: $('main'), quality: 1, difficulty: 0, hud: false, controlType: 0, track: 'Cityscape',
  });
  var on = false, at = 0, done = 0, stuck = 0, ship, keys = { left: false, right: false };

  // A fall or a wreck puts the ship back on the road.
  Ship.fall = Ship.destroy = function () {
    if (this.lost) return;
    this.lost = true;
    this.active = false;
    arcade.buzz(true);
    setTimeout(back, 700);
  };
  function back() {
    var a = LAP[at % N], b = LAP[(at + 2) % N];
    ship.lost = false;
    ship.falling = false;
    ship.reset({ x: a[0], y: 387, z: a[1] }, new THREE.Vector3(0, 0, 0));
    ship.repulsionForce.set(0, 0, 0);
    ship.dummy.quaternion.setFromAxisAngle(new THREE.Vector3(0, 1, 0), Math.atan2(b[0] - a[0], b[1] - a[1]));
    ship.active = on;
    stuck = 0;
  }

  function near(i) {
    var p = LAP[(i + N) % N], o = ship.dummy.position;
    return (p[0] - o.x) * (p[0] - o.x) + (p[1] - o.z) * (p[1] - o.z);
  }
  function progress() {
    // Only a little ahead counts, so there are no short cuts.
    for (var n = 0, best = at, i = 1; i <= 6; i++) if (near(at + i) < near(best)) best = at + i;
    stuck = best === at ? stuck + 1 : 0;
    at = best;
    if (at > done) { done = at; arcade.score(done / N * 1000); }
    if (done >= N) {
      on = false;
      ship.active = false;
      arcade.over(1000, true);
    }
    // Against a wall or the wrong way round for three seconds: help out.
    if (stuck > 180 && !ship.lost) back();
  }

  // The others' ships, in their own colour, where their progress says they are. They glide
  // between two reports and cannot be hit.
  var crew = {}, COLOURS = [0xff8a5c, 0xffd060, 0xf7508f, 0xa98bff, 0x8fd14f, 0x1fc4b2, 0xffffff];
  function friends(now, dt) {
    arcade.friends.forEach(function (o, at) {
      var f = crew[o.i];
      if (!f) {
        var look = new THREE.MeshBasicMaterial({ map: hex.track.lib.get('textures', 'ship.feisar.diffuse'), color: COLOURS[at % COLOURS.length] });
        f = crew[o.i] = { mesh: new THREE.Mesh(ship.mesh.geometry, look), at: 0, n: 0, v: 0, when: now, side: (at % 2 ? -1 : 1) * (9 + 5 * (at % 3)) };
        f.mesh.useQuaternion = true;
        hex.manager.get('game').scene.add(f.mesh);
      }
      if (o.n !== f.n) {
        f.v = (o.n - f.n) / Math.max(400, now - f.when);
        f.n = o.n;
        f.when = now;
      }
      // Half a step ahead of the last report at most, so nobody drives on after a crash.
      var want = f.n + f.v * Math.min(1400, now - f.when);
      f.at += (want - f.at) * Math.min(1, dt / 260);
      var i = f.at / 1000 * N, a = LAP[Math.floor(i) % N], b = LAP[(Math.floor(i) + 1) % N], c = LAP[(Math.floor(i) + 4) % N], k = i % 1;
      var yaw = Math.atan2(c[0] - a[0], c[1] - a[1]), x = a[0] + (b[0] - a[0]) * k + Math.cos(yaw) * f.side, z = a[1] + (b[1] - a[1]) * k - Math.sin(yaw) * f.side;
      var m = ship.heightMap, h = m.getPixelFBilinear(m.pixels.width / 2 + x * ship.heightPixelRatio, m.pixels.height / 2 + z * ship.heightPixelRatio) / ship.heightScale + ship.heightBias;
      f.mesh.position.set(x, h < 16777 ? h : f.mesh.position.y, z);
      f.mesh.quaternion.setFromAxisAngle(new THREE.Vector3(0, 1, 0), yaw);
      // Right on top of the own ship it would only hide the road.
      var d = Math.abs(x - ship.dummy.position.x) + Math.abs(z - ship.dummy.position.z);
      f.mesh.visible = d > 9;
    });
  }

  var shown = -1, before = 0;
  function frame(now) {
    requestAnimationFrame(frame);
    if (now) { friends(now, Math.min(100, now - (before || now))); before = now; }
    if (window.autopilot && on) window.autopilot(ship, LAP, at);
    ship.key.forward = true;
    ship.key.left = keys.left;
    ship.key.right = keys.right;
    hex.manager.renderCurrent();
    if (on && !ship.lost) progress();
    var v = Math.round(ship.getRealSpeed(100));
    if (v !== shown) $('kmh').textContent = shown = v;
  }

  function press(e, down) {
    e.preventDefault();
    var side = e.clientX < window.innerWidth / 2 ? 'left' : 'right';
    if (down) touches[e.pointerId] = side; else delete touches[e.pointerId];
    ['left', 'right'].forEach(function (s) {
      keys[s] = Object.keys(touches).some(function (k) { return touches[k] === s; });
      $(s).classList.toggle('on', keys[s]);
    });
  }
  var touches = {};
  window.addEventListener('pointerdown', function (e) { press(e, true); });
  // A thumb that slides to the other side steers there.
  window.addEventListener('pointermove', function (e) { if (touches[e.pointerId]) press(e, true); });
  window.addEventListener('pointerup', function (e) { press(e, false); });
  window.addEventListener('pointercancel', function (e) { press(e, false); });
  window.addEventListener('keydown', function (e) { if (e.code === 'ArrowLeft') keys.left = true; if (e.code === 'ArrowRight') keys.right = true; });
  window.addEventListener('keyup', function (e) { if (e.code === 'ArrowLeft') keys.left = false; if (e.code === 'ArrowRight') keys.right = false; });

  hex.load({
    onLoad: function () {
      hex.init();
      hex.manager.setCurrent('game');
      ship = window.ship = hex.components.shipControls;
      back();
      $('speed').hidden = false;
      frame();
      arcade.ready(function () { on = true; ship.active = true; }, function () { on = false; ship.active = false; });
    },
    onError: function (s) { console.error('HexGL could not load ' + s); },
  });
})();
