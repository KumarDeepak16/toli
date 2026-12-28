// Ties the original 2048 to a round in Toli: nothing is saved, swipes work anywhere on the
// screen and count as soon as they are clear, and play goes on past 2048.
(function () {
  document.querySelector('.grid').innerHTML = new Array(17).join('<i></i>');
  function Nothing() {}
  Nothing.prototype = { getBestScore: function () { return 0; }, setBestScore: function () {}, getGameState: function () { return null; }, setGameState: function () {}, clearGameState: function () {} };

  var on = false, x = 0, y = 0, down = false;
  function Swipe() { KeyboardInputManager.call(this); }
  Swipe.prototype = Object.create(KeyboardInputManager.prototype);
  Swipe.prototype.listen = function () {
    var self = this;
    window.addEventListener('pointerdown', function (e) { down = true; x = e.clientX; y = e.clientY; });
    window.addEventListener('pointermove', function (e) {
      if (!down) return;
      var dx = e.clientX - x, dy = e.clientY - y;
      if (Math.max(Math.abs(dx), Math.abs(dy)) < 22) return;
      down = false;
      self.emit('move', Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 1 : 3) : (dy > 0 ? 2 : 0));
    });
    window.addEventListener('pointerup', function () { down = false; });
    window.addEventListener('keydown', function (e) {
      var d = ['ArrowUp', 'ArrowRight', 'ArrowDown', 'ArrowLeft'].indexOf(e.code);
      if (d >= 0) self.emit('move', d);
    });
  };

  var move = GameManager.prototype.move;
  GameManager.prototype.move = function (d) {
    if (!on) return;
    var before = this.score;
    this.won = false;
    move.call(this, d);
    if (this.score > before) arcade.buzz();
    arcade.score(this.score);
    if (this.over) { on = false; document.body.classList.add('full'); arcade.over(this.score); }
  };
  var game = window.game = new GameManager(4, Swipe, HTMLActuator, Nothing);
  // A game won stays open.
  game.isGameTerminated = function () { return this.over; };
  arcade.ready(function () { on = true; }, function () { on = false; });
})();
