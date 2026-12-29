import 'dart:math';

/// Words offered when only people play: one or two words, real things everyone knows and can draw.
const words = [
  // Home
  'Mouse', 'Wi-Fi', 'Television', 'Remote', 'Fan', 'Fridge', 'Cooler', 'Sofa', 'Bed', 'Pillow', 'Chair', 'Table lamp', 'Bulb', 'Mirror', 'Clock', 'Door',
  'Window', 'Lock', 'Key', 'Bucket', 'Mug', 'Broom', 'Slippers', 'Toothbrush', 'Soap', 'Towel', 'Iron', 'Washing machine', 'Pressure cooker', 'Gas stove',
  'Spoon', 'Plate', 'Water bottle', 'Kettle', 'Matchbox', 'Candle', 'Scissors', 'Stairs', 'Flower pot', 'Lizard', 'Mosquito', 'Spider',
  // Road
  'Auto rickshaw', 'Car', 'Bus', 'Truck', 'Bicycle', 'Scooter', 'Bike', 'Train', 'Aeroplane', 'Helicopter', 'Boat', 'Traffic light', 'Zebra crossing',
  'Street light', 'Helmet', 'Petrol pump', 'Bridge', 'Railway track', 'Traffic jam', 'Food stall', 'Hospital', 'Temple', 'ATM', 'Speed breaker',
  // Food
  'Samosa', 'Jalebi', 'Pizza', 'Burger', 'Momos', 'Noodles', 'Pani puri', 'Dosa', 'Paratha', 'Roti', 'Lassi', 'Cutting chai', 'Biscuit', 'Birthday cake',
  'Ice cream', 'Kulfi', 'Popcorn', 'Chocolate', 'Egg', 'Lunch box', 'Sandwich', 'Cold drink', 'Laddu',
  // Fruit and vegetables
  'Mango', 'Banana', 'Apple', 'Grapes', 'Watermelon', 'Pineapple', 'Orange', 'Coconut', 'Papaya', 'Strawberry', 'Lemon', 'Carrot', 'Onion', 'Tomato',
  'Potato', 'Chilli', 'Corn', 'Brinjal',
  // College and work
  'Laptop', 'Mobile phone', 'Charger', 'Headphones', 'Keyboard', 'School bag', 'Pencil', 'Book', 'Calculator', 'Blackboard', 'Classroom', 'ID card',
  'Exam', 'Library', 'Canteen', 'Hostel room', 'Specs', 'Wallet', 'Selfie', 'Camera',
  // Punjab
  'Tractor', 'Turban', 'Dhol', 'Bhangra', 'Wheat field', 'Sugarcane', 'Hand pump', 'Farmer', 'Buffalo', 'Kabaddi', 'Tandoor', 'Moustache',
  // Animals
  'Dog', 'Cat', 'Cow', 'Elephant', 'Tiger', 'Lion', 'Monkey', 'Horse', 'Camel', 'Goat', 'Rabbit', 'Parrot', 'Peacock', 'Pigeon', 'Owl', 'Fish', 'Snake',
  'Frog', 'Tortoise', 'Butterfly', 'Penguin', 'Duck',
  // Play and outside
  'Kite', 'Cricket bat', 'Football', 'Carrom board', 'Balloon', 'Guitar', 'Swing', 'Umbrella', 'Rain', 'Rainbow', 'Sun', 'Moon', 'Cloud', 'Tree',
  'Mountain', 'Beach', 'River', 'House', 'Wedding', 'Bride', 'Diwali lamp', 'Fireworks', 'Gym', 'Robot', 'Ghost', 'Superhero',
];

/// Words a CPU knows how to draw, with the strokes for each.
final Map<String, List<List<int>> Function()> sketches = {
  'Sun': () => [_oval(2, 40, 500, 500, 170, 170), for (var i = 0; i < 10; i++) _ray(2, 26, 500, 500, 230, 340, i * pi / 5), ..._face(500, 500, 1)],
  'House': () => [
    _poly(0, 18, [250, 480, 250, 820, 750, 820, 750, 480]),
    _poly(1, 26, [190, 490, 500, 220, 810, 490, 190, 490]),
    _poly(7, 18, [440, 820, 440, 620, 560, 620, 560, 820]),
    _poly(4, 14, [310, 560, 390, 560, 390, 640, 310, 640, 310, 560]),
    _poly(4, 14, [610, 560, 690, 560, 690, 640, 610, 640, 610, 560]),
  ],
  'Tree': () => [
    _poly(7, 60, [500, 860, 500, 560]),
    for (final (x, y) in [(400, 480), (600, 480), (500, 360), (500, 500)]) _oval(3, 44, x, y, 110, 100),
    for (final (x, y) in [(420, 420), (580, 500), (520, 330)]) _oval(1, 20, x, y, 12, 12),
  ],
  'Cat': () => [
    _oval(0, 18, 500, 540, 230, 200),
    _poly(0, 18, [310, 420, 300, 230, 430, 350]),
    _poly(0, 18, [690, 420, 700, 230, 570, 350]),
    ..._face(500, 540, 1.2),
    for (final d in [-20, 20]) ...[
      _poly(0, 8, [330, 570 + d, 180, 560 + d * 2]),
      _poly(0, 8, [670, 570 + d, 820, 560 + d * 2]),
    ],
  ],
  'Fish': () => [
    _oval(4, 24, 450, 500, 240, 150),
    _poly(4, 24, [680, 500, 840, 370, 840, 630, 680, 500]),
    _oval(0, 20, 330, 460, 12, 12),
    _arc(8, 14, 480, 500, 70, 90, -1.2, 1.2),
    _arc(8, 14, 560, 500, 60, 80, -1.2, 1.2),
    for (final (x, y) in [(150, 380), (120, 300), (160, 220)]) _oval(8, 10, x, y, 20, 20),
  ],
  'Kite': () => [
    _poly(1, 22, [500, 180, 700, 420, 500, 700, 300, 420, 500, 180]),
    _poly(2, 14, [500, 180, 500, 700]),
    _poly(2, 14, [300, 420, 700, 420]),
    _wave(0, 10, 500, 700, 560, 950, 30),
    _poly(5, 18, [520, 780, 470, 760, 480, 810, 520, 780, 570, 760]),
  ],
  'Cutting chai': () => [
    _poly(0, 16, [340, 340, 390, 800, 610, 800, 660, 340]),
    _oval(0, 16, 500, 340, 160, 36),
    for (var y = 470; y < 780; y += 60) _poly(7, 60, [410 + (y - 470) ~/ 8, y, 590 - (y - 470) ~/ 8, y]),
    for (final x in [430, 500, 570]) _wave(0, 10, x, 270, x, 110, 22),
  ],
  'Mango': () => [
    _arc(2, 60, 500, 560, 210, 240, 0, 6.4),
    for (final r in [150, 90, 30]) _oval(2, 80, 500, 570, r, r + 30),
    _poly(7, 24, [510, 320, 540, 220]),
    _poly(3, 40, [545, 260, 640, 200, 720, 220, 640, 270, 545, 260]),
  ],
  'Umbrella': () => [
    _arc(5, 26, 500, 480, 320, 280, pi, 2 * pi),
    for (final x in [290, 500, 710]) _arc(5, 20, x, 480, 105, 50, pi, 2 * pi),
    _poly(0, 20, [500, 200, 500, 800]),
    _arc(0, 20, 440, 800, 60, 60, 0, pi),
    for (final (x, y) in [(150, 120), (850, 160), (120, 640), (880, 700)]) _poly(8, 12, [x, y, x - 20, y + 60]),
  ],
  'Boat': () => [
    _poly(7, 26, [220, 620, 780, 620, 680, 780, 320, 780, 220, 620]),
    _poly(0, 18, [500, 620, 500, 200]),
    _poly(1, 20, [520, 220, 740, 560, 520, 560, 520, 220]),
    _poly(2, 20, [480, 280, 320, 560, 480, 560, 480, 280]),
    for (final y in [830, 890]) _wave(4, 18, 120, y, 880, y, 22),
  ],
  'Flower': () => [
    _poly(3, 26, [500, 560, 490, 880]),
    _arc(3, 24, 580, 760, 80, 50, pi * .9, pi * 2),
    for (var i = 0; i < 6; i++) _oval(5, 34, 500 + (130 * cos(i * pi / 3)).round(), 400 + (130 * sin(i * pi / 3)).round(), 62, 62),
    _oval(2, 60, 500, 400, 36, 36),
  ],
  'Ice cream': () => [
    _poly(7, 20, [370, 480, 500, 880, 630, 480, 370, 480]),
    _poly(7, 10, [430, 500, 560, 690]),
    _poly(7, 10, [570, 500, 440, 690]),
    _arc(5, 40, 500, 460, 140, 150, pi, 2 * pi),
    for (final r in [90, 40]) _arc(5, 60, 500, 450, r, r, pi, 2 * pi),
    _oval(1, 36, 500, 270, 18, 18),
  ],
  'Auto rickshaw': () => [
    _poly(2, 28, [250, 420, 330, 260, 720, 260, 780, 420]),
    _poly(3, 28, [250, 430, 200, 640, 250, 710, 800, 710, 800, 430]),
    _poly(0, 14, [400, 270, 400, 600, 560, 600, 560, 270]),
    for (final x in [310, 700]) ...[_oval(0, 26, x, 740, 62, 62), _oval(0, 18, x, 740, 12, 12)],
    _oval(2, 22, 215, 590, 16, 16),
  ],
  'Snowman': () => [
    _oval(0, 16, 500, 700, 180, 170),
    _oval(0, 16, 500, 420, 120, 115),
    ..._face(500, 410, .7),
    _poly(1, 30, [400, 530, 600, 530, 640, 640]),
    _poly(0, 26, [380, 310, 620, 310]),
    _poly(0, 60, [450, 260, 550, 260]),
  ],
  'Balloon': () => [
    _oval(1, 40, 500, 380, 190, 220),
    for (final r in [120, 60]) _oval(1, 80, 500, 380, r, r + 30),
    _poly(1, 20, [500, 610, 470, 640, 530, 640, 500, 610]),
    _wave(0, 10, 500, 640, 480, 930, 24),
    _arc(9, 18, 500, 380, 120, 150, 3.5, 4.3),
  ],
  'Mountain': () => [
    _poly(6, 24, [80, 800, 360, 300, 560, 640]),
    _poly(6, 24, [470, 520, 640, 260, 930, 800]),
    _poly(0, 12, [290, 420, 340, 470, 370, 420, 410, 460, 430, 420]),
    _oval(2, 40, 820, 200, 60, 60),
    _poly(3, 40, [60, 830, 940, 830]),
  ],
};

/// The sketch a CPU uses for [word]: a flower for a flower pot. Null when it knows none.
String? sketchFor(String word) {
  final parts = word.toLowerCase().split(RegExp('[^a-z]+')).toSet();
  for (final k in sketches.keys) {
    final key = switch (k) {
      'Cutting chai' => 'chai',
      'Auto rickshaw' => 'auto',
      _ => k.toLowerCase(),
    };
    if (key.split(' ').every(parts.contains)) return k;
  }
  return null;
}

List<List<int>> sketchOf(String word, Random rng, int level) {
  final wobble = const [26, 14, 6][level];
  final base = (sketches[sketchFor(word)] ?? _puzzled)();
  final dx = rng.nextInt(61) - 30, dy = rng.nextInt(61) - 30;
  return [
    for (final s in base)
      [
        s[0],
        s[1],
        for (var i = 2; i < s.length; i++) (s[i] + (i.isEven ? dx : dy) + (s.length > 6 ? rng.nextInt(wobble + 1) - wobble ~/ 2 : 0)).clamp(0, 1000),
      ],
  ];
}

/// What a CPU draws when it has no idea: a face and a question mark.
List<List<int>> _puzzled() => [
  _oval(6, 22, 420, 560, 220, 220),
  _oval(0, 24, 350, 510, 14, 14),
  _oval(0, 24, 490, 510, 14, 14),
  _oval(0, 16, 430, 650, 30, 36),
  _arc(1, 26, 760, 250, 80, 80, pi, pi * 2.5),
  _poly(1, 26, [760, 330, 760, 400]),
  _oval(1, 24, 760, 470, 8, 8),
];

List<List<int>> _face(int x, int y, double k) => [
  _oval(0, 20, x - (60 * k).round(), y - (30 * k).round(), 12, 12),
  _oval(0, 20, x + (60 * k).round(), y - (30 * k).round(), 12, 12),
  _arc(0, 14, x, y + (20 * k).round(), (60 * k).round(), (50 * k).round(), .3, pi - .3),
];

List<int> _arc(int c, int w, int x, int y, int rx, int ry, double from, double to) {
  final n = max(8, (max(rx, ry) * (to - from).abs() / 30).round());
  return [
    c,
    w,
    for (var i = 0; i <= n; i++) ...[(x + rx * cos(from + (to - from) * i / n)).round(), (y + ry * sin(from + (to - from) * i / n)).round()],
  ];
}

List<int> _oval(int c, int w, int x, int y, int rx, int ry) => _arc(c, w, x, y, rx, ry, 0, 2 * pi + .1);

List<int> _ray(int c, int w, int x, int y, int r1, int r2, double a) => [
  c,
  w,
  (x + r1 * cos(a)).round(),
  (y + r1 * sin(a)).round(),
  (x + r2 * cos(a)).round(),
  (y + r2 * sin(a)).round(),
];

List<int> _wave(int c, int w, int x0, int y0, int x1, int y1, int amp) => [
  c,
  w,
  for (var i = 0; i <= 24; i++) ...[
    (x0 + (x1 - x0) * i / 24 + ((y1 - y0).abs() > (x1 - x0).abs() ? amp * sin(i * .8) : 0)).round(),
    (y0 + (y1 - y0) * i / 24 + ((y1 - y0).abs() > (x1 - x0).abs() ? 0 : amp * sin(i * .8))).round(),
  ],
];

/// Straight segments, split so the hand-drawn wobble shows.
List<int> _poly(int c, int w, List<int> p) => [
  c,
  w,
  p[0],
  p[1],
  for (var i = 2; i < p.length; i += 2)
    for (var k = 1; k <= 5; k++) ...[p[i - 2] + (p[i] - p[i - 2]) * k ~/ 5, p[i - 1] + (p[i + 1] - p[i - 1]) * k ~/ 5],
];
