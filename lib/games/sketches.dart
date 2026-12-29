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
  'Moon': () => [
    _arc(2, 50, 500, 500, 260, 260, .9, 5.4),
    _arc(2, 40, 600, 460, 190, 200, 1.2, 5.0),
    for (final (x, y) in [(780, 260), (840, 520), (700, 700)]) _oval(2, 20, x, y, 10, 10),
  ],
  'Cloud': () => [
    for (final (x, y, r) in [(340, 540, 120), (500, 440, 150), (660, 540, 120)]) _oval(8, 34, x, y, r, r - 20),
    _poly(8, 34, [260, 640, 740, 640]),
  ],
  'Rain': () => [
    _oval(14, 36, 420, 330, 150, 90),
    _oval(14, 36, 600, 320, 140, 90),
    for (var i = 0; i < 9; i++) _poly(4, 14, [300 + i * 50, 480 + i % 3 * 90, 280 + i * 50, 560 + i % 3 * 90]),
  ],
  'Rainbow': () => [
    for (final (i, c) in [1, 2, 3, 4, 6].indexed) _arc(c, 34, 500, 720, 380 - i * 45, 380 - i * 45, pi, 2 * pi),
    _oval(8, 40, 160, 740, 80, 40),
    _oval(8, 40, 840, 740, 80, 40),
  ],
  'Apple': () => [
    _oval(1, 60, 500, 560, 210, 200),
    for (final r in [130, 60]) _oval(1, 90, 500, 560, r, r),
    _poly(7, 26, [500, 360, 530, 240]),
    _oval(3, 40, 610, 270, 60, 26),
  ],
  'Banana': () => [
    _arc(2, 80, 500, 300, 330, 340, .4, 2.6),
    _arc(11, 40, 500, 260, 310, 330, .5, 2.5),
    _poly(7, 40, [800, 430, 830, 370]),
  ],
  'Grapes': () => [
    for (var r = 0; r < 5; r++)
      for (var i = 0; i < 5 - r; i++) _oval(6, 46, 320 + r * 45 + i * 90, 380 + r * 90, 24, 24),
    _poly(7, 20, [500, 330, 510, 210]),
    _oval(3, 36, 600, 240, 60, 30),
  ],
  'Watermelon': () => [
    _arc(3, 50, 500, 380, 340, 340, 0, pi),
    _arc(1, 90, 500, 390, 240, 240, 0, pi),
    _oval(1, 110, 500, 470, 130, 50),
    _poly(3, 26, [150, 370, 850, 370]),
    for (final (x, y) in [(400, 480), (500, 540), (600, 480)]) _oval(0, 16, x, y, 6, 12),
  ],
  'Orange': () => [
    _oval(18, 60, 500, 520, 220, 220),
    for (final r in [140, 60]) _oval(2, 90, 500, 520, r, r),
    _oval(3, 34, 570, 270, 60, 24),
  ],
  'Carrot': () => [
    _poly(18, 60, [380, 400, 500, 860, 620, 400, 380, 400]),
    _poly(18, 80, [500, 440, 500, 720]),
    for (final x in [400, 500, 600]) _poly(3, 30, [500, 380, x, 170]),
  ],
  'Egg': () => [_oval(9, 60, 500, 540, 250, 200), _oval(14, 14, 500, 540, 290, 240), _oval(2, 80, 500, 540, 60, 60)],
  'Pizza': () => [
    _poly(2, 40, [240, 300, 760, 300, 500, 860, 240, 300]),
    _poly(7, 60, [220, 270, 780, 270]),
    for (final (x, y) in [(400, 400), (580, 420), (490, 580), (500, 720)]) _oval(1, 34, x, y, 22, 22),
  ],
  'Burger': () => [
    _arc(2, 70, 500, 460, 270, 220, pi, 2 * pi),
    _poly(2, 60, [230, 450, 770, 450]),
    _wave(3, 34, 220, 530, 780, 530, 24),
    _poly(7, 60, [240, 610, 760, 610]),
    _poly(2, 70, [250, 710, 750, 710]),
  ],
  'Samosa': () => [
    _poly(2, 40, [500, 230, 210, 760, 790, 760, 500, 230]),
    for (var i = 0; i < 4; i++) _poly(18, 40, [470 - i * 55, 400 + i * 100, 530 + i * 55, 400 + i * 100]),
  ],
  'Birthday cake': () => [
    _poly(5, 50, [240, 520, 240, 800, 760, 800, 760, 520, 240, 520]),
    _wave(9, 40, 240, 540, 760, 540, 30),
    for (final x in [360, 500, 640]) ...[
      _poly(4, 24, [x, 500, x, 360]),
      _oval(2, 24, x, 320, 8, 18),
    ],
  ],
  'Popcorn': () => [
    _poly(1, 30, [300, 480, 360, 860, 640, 860, 700, 480, 300, 480]),
    for (final x in [400, 500, 600]) _poly(1, 24, [x, 490, 500 + (x - 500) * 7 ~/ 10, 850]),
    for (final (x, y) in [(330, 420), (430, 370), (540, 380), (650, 420), (490, 300)]) _oval(2, 30, x, y, 40, 34),
  ],
  'Bulb': () => [
    _oval(2, 40, 500, 400, 190, 190),
    _poly(14, 40, [430, 620, 570, 620]),
    _poly(14, 40, [440, 690, 560, 690]),
    _wave(0, 12, 430, 420, 570, 420, 40),
    for (var i = 0; i < 5; i++) _ray(2, 18, 500, 400, 250, 320, pi + i * pi / 4),
  ],
  'Clock': () => [
    _oval(0, 26, 500, 500, 300, 300),
    for (var i = 0; i < 12; i++) _ray(0, 14, 500, 500, 240, 270, i * pi / 6),
    _poly(1, 22, [500, 500, 500, 320]),
    _poly(0, 22, [500, 500, 630, 560]),
  ],
  'Key': () => [
    _oval(2, 40, 320, 420, 130, 130),
    _poly(2, 40, [450, 420, 860, 420]),
    _poly(2, 34, [740, 430, 740, 540]),
    _poly(2, 34, [840, 430, 840, 520]),
  ],
  'Lock': () => [
    _poly(2, 50, [300, 480, 300, 820, 700, 820, 700, 480, 300, 480]),
    _arc(14, 40, 500, 470, 140, 200, pi, 2 * pi),
    _oval(0, 40, 500, 620, 20, 20),
    _poly(0, 26, [500, 640, 500, 740]),
  ],
  'Door': () => [
    _poly(7, 40, [320, 180, 320, 860, 680, 860, 680, 180, 320, 180]),
    _poly(7, 18, [390, 260, 610, 260, 610, 470, 390, 470, 390, 260]),
    _poly(7, 18, [390, 560, 610, 560, 610, 790, 390, 790, 390, 560]),
    _oval(2, 30, 630, 530, 10, 10),
  ],
  'Chair': () => [
    _poly(7, 36, [330, 180, 330, 860]),
    _poly(7, 36, [330, 540, 680, 540, 680, 860]),
    _poly(7, 30, [330, 200, 400, 200, 400, 520]),
  ],
  'Bed': () => [
    _poly(7, 40, [140, 340, 140, 780]),
    _poly(7, 40, [860, 520, 860, 780]),
    _poly(4, 80, [180, 620, 830, 620]),
    _oval(8, 50, 270, 530, 80, 30),
  ],
  'Candle': () => [
    _poly(5, 90, [500, 480, 500, 820]),
    _oval(2, 40, 500, 300, 30, 70),
    _poly(0, 12, [500, 430, 500, 380]),
    _poly(7, 40, [360, 860, 640, 860]),
  ],
  'Mobile phone': () => [
    _poly(0, 34, [340, 150, 340, 860, 660, 860, 660, 150, 340, 150]),
    _poly(8, 20, [385, 230, 385, 760, 615, 760, 615, 230, 385, 230]),
    _oval(0, 20, 500, 810, 14, 14),
  ],
  'Television': () => [
    _poly(0, 34, [180, 260, 820, 260, 820, 680, 180, 680, 180, 260]),
    _poly(0, 26, [400, 700, 340, 820]),
    _poly(0, 26, [600, 700, 660, 820]),
    ..._face(500, 470, 1),
  ],
  'Mouse': () => [
    _oval(14, 40, 500, 580, 240, 160),
    _oval(14, 34, 330, 400, 80, 80),
    _oval(14, 34, 520, 390, 80, 80),
    _oval(0, 20, 330, 560, 10, 10),
    _oval(5, 24, 255, 600, 14, 14),
    _wave(5, 18, 740, 620, 930, 480, 40),
  ],
  'Book': () => [
    _poly(4, 34, [500, 300, 180, 250, 180, 740, 500, 800, 820, 740, 820, 250, 500, 300, 500, 800]),
    for (var y = 380; y < 680; y += 90) ...[
      _poly(0, 10, [240, y, 440, y + 30]),
      _poly(0, 10, [560, y + 30, 760, y]),
    ],
  ],
  'Pencil': () => [
    _poly(2, 90, [300, 700, 640, 360]),
    _poly(0, 30, [250, 750, 210, 790]),
    _poly(5, 90, [690, 310, 720, 280]),
  ],
  'Scissors': () => [
    _oval(1, 34, 370, 750, 90, 90),
    _oval(1, 34, 630, 750, 90, 90),
    _poly(14, 34, [420, 670, 620, 200]),
    _poly(14, 34, [580, 670, 380, 200]),
  ],
  'Specs': () => [
    _oval(0, 30, 320, 500, 140, 120),
    _oval(0, 30, 680, 500, 140, 120),
    _arc(0, 24, 500, 490, 50, 40, pi, 2 * pi),
    _poly(0, 24, [180, 480, 90, 420]),
    _poly(0, 24, [820, 480, 910, 420]),
  ],
  'Car': () => [
    _poly(1, 60, [160, 620, 840, 620]),
    _poly(1, 40, [280, 560, 370, 400, 640, 400, 740, 560]),
    for (final x in [310, 690]) _oval(0, 44, x, 710, 50, 50),
    _poly(8, 20, [400, 440, 390, 540, 500, 540, 500, 440, 400, 440]),
    _oval(2, 26, 850, 600, 10, 10),
  ],
  'Bus': () => [
    _poly(2, 50, [140, 280, 860, 280, 860, 680, 140, 680, 140, 280]),
    for (var i = 0; i < 4; i++) _poly(8, 26, [210 + i * 160, 370, 300 + i * 160, 370, 300 + i * 160, 480, 210 + i * 160, 480, 210 + i * 160, 370]),
    for (final x in [290, 710]) _oval(0, 40, x, 730, 46, 46),
  ],
  'Bicycle': () => [
    for (final x in [280, 720]) _oval(0, 22, x, 640, 150, 150),
    _poly(1, 24, [280, 640, 420, 420, 660, 420, 500, 640, 280, 640]),
    _poly(1, 24, [720, 640, 640, 340, 720, 320]),
    _poly(0, 26, [370, 390, 460, 390]),
  ],
  'Traffic light': () => [
    _poly(0, 40, [380, 160, 380, 660, 620, 660, 620, 160, 380, 160]),
    for (final (i, c) in [1, 2, 3].indexed) _oval(c, 60, 500, 260 + i * 150, 30, 30),
    _poly(0, 40, [500, 680, 500, 900]),
  ],
  'Football': () => [
    _oval(0, 24, 500, 500, 270, 270),
    _poly(0, 40, [500, 410, 585, 472, 553, 573, 447, 573, 415, 472, 500, 410]),
    for (var i = 0; i < 5; i++) _ray(0, 18, 500, 500, 110, 260, -pi / 2 + i * 2 * pi / 5),
  ],
  'Cricket bat': () => [
    _poly(7, 110, [560, 300, 380, 700]),
    _poly(0, 34, [600, 210, 680, 60]),
    _oval(1, 60, 700, 740, 34, 34),
  ],
  'Guitar': () => [
    _oval(7, 60, 380, 680, 160, 150),
    _oval(7, 60, 500, 540, 100, 100),
    _oval(0, 26, 430, 620, 40, 40),
    _poly(0, 36, [560, 470, 820, 180]),
    _poly(7, 60, [830, 170, 870, 120]),
  ],
  'Snake': () => [
    _wave(3, 60, 160, 620, 700, 620, 110),
    _oval(3, 60, 780, 540, 60, 44),
    _oval(0, 18, 800, 520, 8, 8),
    _poly(1, 12, [860, 550, 930, 560]),
  ],
  'Owl': () => [
    _oval(7, 50, 500, 540, 220, 270),
    for (final x in [410, 590]) ...[_oval(9, 50, x, 430, 60, 60), _oval(0, 34, x, 430, 14, 14)],
    _poly(2, 26, [470, 510, 530, 510, 500, 570, 470, 510]),
    _poly(2, 24, [430, 830, 430, 880]),
    _poly(2, 24, [570, 830, 570, 880]),
  ],
  'Butterfly': () => [
    for (final x in [330, 670]) ...[_oval(5, 50, x, 390, 130, 130), _oval(6, 46, x, 640, 100, 100)],
    _poly(0, 40, [500, 300, 500, 760]),
    _poly(0, 14, [500, 300, 420, 190]),
    _poly(0, 14, [500, 300, 580, 190]),
  ],
  'Ghost': () => [
    _arc(14, 30, 500, 420, 210, 230, pi, 2 * pi),
    _poly(14, 30, [290, 420, 290, 820]),
    _poly(14, 30, [710, 420, 710, 820]),
    _wave(14, 30, 290, 820, 710, 820, 34),
    ..._face(500, 480, 1),
  ],
  'Robot': () => [
    _poly(14, 40, [300, 280, 700, 280, 700, 580, 300, 580, 300, 280]),
    ..._face(500, 440, 1.2),
    _poly(0, 18, [500, 260, 500, 170]),
    _oval(1, 30, 500, 150, 12, 12),
    _poly(4, 50, [350, 660, 650, 660, 650, 860, 350, 860, 350, 660]),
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
