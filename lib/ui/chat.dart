import 'dart:math';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/code.dart';
import '../net/files.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'invite.dart';
import 'ink.dart';
import 'kit.dart';
import 'people.dart';
import 'settings.dart';
import 'theme.dart';

/// Your own character says it, some with a thing in hand. The number is what
/// travels, so new ones go at the end.
const stickers = [
  (Mood.cheer, 'Shabash!', null),
  (Mood.sad, 'Arre yaar', null),
  (Mood.shock, 'Oh no!', null),
  (Mood.think, 'Hmm', null),
  (Mood.love, 'Love it', null),
  (Mood.angry, 'Cheating!', null),
  (Mood.sleep, 'So slow', null),
  (Mood.wink, 'Easy game', null),
  (Mood.happy, 'Namaste', 'h-paper'),
  (Mood.cheer, 'Six aaya!', 'g-ludo'),
  (Mood.wink, 'Kaat diya', 'l-0'),
  (Mood.sad, 'Kat gaya', 'l-3'),
  (Mood.angry, 'Badla lunga', 'h-stone'),
  (Mood.cheer, 'Star hoon', 'l-star'),
  (Mood.happy, 'Good game', 'h-scissors'),
  (Mood.shock, 'Baap re!', 'g-guess'),
  (Mood.cheer, 'Bingo!', 'g-bingo'),
  (Mood.happy, 'Dekho art', 'g-doodle'),
  (Mood.think, 'Ruko zara', null),
  (Mood.love, 'Thank you', null),
  (Mood.sad, 'Sorry na', null),
  (Mood.cheer, 'Ek aur!', null),
  (Mood.shock, 'Kya tha ye?', null),
  (Mood.sleep, 'Good night', null),
];

class StickerArt extends StatelessWidget {
  const StickerArt(this.look, this.n, {super.key, required this.size, this.alive = true});
  final List<int> look;
  final int n;
  final double size;
  final bool alive;
  @override
  Widget build(BuildContext context) {
    final (mood, _, prop) = stickers[n % stickers.length];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Buddy(look, size: size, mood: mood, alive: alive),
        if (prop != null)
          Positioned(
            right: -size * .10,
            bottom: -size * .04,
            child: Transform.rotate(angle: .16, child: Prop(prop, size: size * .46)),
          ),
      ],
    );
  }
}

/// All stickers, said by your own character.
Future<void> showStickers(BuildContext context, Room room, ValueChanged<int> pick) => sheet<void>(
  context,
  (c) => GridView.count(
    crossAxisCount: 4,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    childAspectRatio: .78,
    children: [
      for (final (i, (_, text, _)) in stickers.indexed)
        Tap(
          label: text,
          onTap: () {
            Navigator.pop(c);
            pick(i);
          },
          child: Column(
            children: [
              Expanded(child: FittedBox(child: StickerArt(room.me.look, i, size: 80, alive: false))),
              Text(text, maxLines: 1, style: T.body(14, weight: 650)),
            ],
          ),
        ),
    ],
  ),
);

/// The newest sticker, big for a moment above the game, whoever sent it, with small copies of it
/// flying up around it like confetti.
class StickerPop extends StatefulWidget {
  const StickerPop(this.room, {super.key});
  final Room room;
  @override
  State<StickerPop> createState() => _StickerPopState();
}

class _StickerPopState extends State<StickerPop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  String? _seen;
  ChatMsg? _m;

  @override
  void initState() {
    super.initState();
    _seen = widget.room.chat.items.lastOrNull?.id;
    widget.room.chat.addListener(_look);
  }

  void _look() {
    final m = widget.room.chat.items.lastOrNull;
    if (m == null || m.id == _seen) return;
    _seen = m.id;
    if (m.kind != 'sticker' || chatOpen || !mounted) return;
    // Seen here, so it is not news in the chat.
    if (m.from != widget.room.me.id && widget.room.chat.unread > 0) widget.room.chat.unread--;
    setState(() => _m = m);
    _c.forward(from: 0).then((_) => mounted && _m == m ? setState(() => _m = null) : null);
  }

  @override
  void dispose() {
    widget.room.chat.removeListener(_look);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _m, p = m == null ? null : widget.room.player(m.from);
    if (m == null || p == null) return const SizedBox();
    final big = Align(
      alignment: const Alignment(0, .42),
      child: AnimatedBuilder(
        animation: _c,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StickerArt(p.look, m.body as int, size: 150),
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
              decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(20)),
              child: Text(preview(m), style: T.body(17, weight: 700, color: C.paper)),
            ),
          ],
        ),
        builder: (_, child) {
          final t = _c.value, up = Ease.pop.transform((t / .16).clamp(0, 1)), gone = ((t - .84) / .16).clamp(0.0, 1.0);
          return Opacity(
            opacity: (t / .06).clamp(0, 1) * (1 - gone),
            child: Transform.translate(
              offset: Offset(0, Calm.on.value ? 0 : -24 * gone),
              child: Transform.scale(scale: Calm.on.value ? 1 : .6 + .4 * up, child: child),
            ),
          );
        },
      ),
    );
    return IgnorePointer(
      child: Stack(
        children: [
          if (!Calm.on.value)
            Positioned.fill(
              child: Flow(
                delegate: _Fly(_c),
                children: [for (var i = 0; i < 12; i++) StickerArt(p.look, m.body as int, size: 46.0 + i * 7 % 30, alive: false)],
              ),
            ),
          Positioned.fill(child: big),
        ],
      ),
    );
  }
}

/// Moves its children from the bottom to the top, swaying, each at its own pace. Nothing is built again.
class _Fly extends FlowDelegate {
  _Fly(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => constraints.loosen();

  @override
  void paintChildren(FlowPaintingContext context) {
    final area = context.size, n = context.childCount;
    for (var i = 0; i < n; i++) {
      final s = context.getChildSize(i)!, late = (i * 5 % n) / n * .34;
      final k = ((t.value - late) / .66).clamp(0.0, 1.0);
      if (k == 0 || k == 1) continue;
      // 7 and 12 share no factor, so neighbours in time are apart on the screen.
      final x = (i * 7 % n + .5) / n * area.width + sin(k * 5 + i) * 16, y = area.height * (1.05 - k * (.75 + i % 4 * .1));
      context.paintChild(
        i,
        opacity: ((1 - k) * 3).clamp(0, 1),
        transform: Matrix4.translationValues(x, y, 0)
          ..rotateZ(sin(k * 4 + i * 2) * .3)
          ..translateByDouble(-s.width / 2, -s.height / 2, 0, 1),
      );
    }
  }

  @override
  bool shouldRepaint(_Fly old) => old.t != t;
}

String preview(ChatMsg m) => switch (m.kind) {
  'text' => m.body as String,
  'sticker' => stickers[(m.body as int) % stickers.length].$2,
  'doodle' => 'Sent a doodle',
  _ => m.file!.isImage ? 'Sent a photo' : 'Sent ${m.file!.name}',
};

bool chatOpen = false;

Future<void> openChat(BuildContext context, Room room) async {
  if (chatOpen) return;
  chatOpen = true;
  room.chat.read();
  await Navigator.push(context, screen<void>(ChatScreen(room)));
  chatOpen = false;
  room.chat.read();
}

bool alone(Room r) => !r.players.value.any((p) => p.id != r.me.id && !p.isBot);

/// Chat and voice need people. Offers to bring some in.
Future<void> needPeople(BuildContext context, Room r) => sheet<void>(
  context,
  (c) => Column(
    children: [
      Buddy(r.me.look, size: 150, disc: false, mood: Mood.think),
      const SizedBox(height: 10),
      Text('Just you and the CPU', style: T.display(26)),
      const SizedBox(height: 4),
      Text(
        'Invite friends to chat and talk while you play.',
        textAlign: TextAlign.center,
        style: T.body(16, color: C.dim),
      ),
      const SizedBox(height: 18),
      Pill(
        'Invite friends',
        icon: SolarIconsBold.plain2,
        onTap: () async {
          Navigator.pop(c);
          if (r is HostRoom && !await openServer(r)) return toast('No Wi-Fi or internet found', icon: SolarIconsOutline.dangerCircle, color: C.coral);
          if (context.mounted) await showInvite(context, r);
        },
      ),
    ],
  ),
);

class ChatDot extends StatelessWidget {
  const ChatDot(this.room, {super.key, this.size = 46, this.bg = const Color(0xB3FFFFFF)});
  final Room room;
  final double size;
  final Color bg;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: room.chat,
    builder: (_, _) => Dot(
      SolarIconsBold.chatRoundLine,
      'Chat',
      size: size,
      bg: bg,
      badge: room.chat.unread,
      onTap: () => alone(room) && room.chat.items.isEmpty ? needPeople(context, room) : openChat(context, room),
    ),
  );
}

class ChatScreen extends StatefulWidget {
  const ChatScreen(this.room, {super.key});
  final Room room;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  Room get room => widget.room;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _canSend = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _text.addListener(() => _canSend.value = _text.text.trim().isNotEmpty);
    room.net.addListener(_closed);
  }

  void _closed() {
    if (room.net.value == Net.closed && mounted) Navigator.maybePop(context);
  }

  @override
  void dispose() {
    room.net.removeListener(_closed);
    _text.dispose();
    _scroll.dispose();
    _canSend.dispose();
    super.dispose();
  }

  void _say(String kind, Object body) {
    Sound.play('send', .6);
    room.say(kind, body);
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.animateTo(0, duration: Ease.base, curve: Ease.out);
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    _say('text', t);
  }

  Future<void> _photo(ImageSource from) async {
    try {
      final x = await ImagePicker().pickImage(source: from, maxWidth: 1800, maxHeight: 1800, imageQuality: 84);
      if (x != null) await _attach(File(x.path), x.name, image: true);
    } on PlatformException {
      toast('That photo could not be opened', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
  }

  Future<void> _file() async {
    try {
      final f = await FilePicker.pickFiles();
      if (f.isNotEmpty && f.first.path != null) await _attach(File(f.first.path!), f.first.name);
    } on PlatformException {
      toast('That file could not be opened', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
  }

  Future<void> _attach(File f, String name, {bool image = false}) async {
    final size = await f.length();
    if (size == 0 || size > maxFile) {
      return toast(size == 0 ? 'That file is empty' : 'Files can be up to 1 GB', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    final ext = name.split('.').last.toLowerCase();
    var w = 0, h = 0;
    final isImage = image || const ['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(ext);
    if (isImage) {
      try {
        final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromFilePath(f.path));
        w = d.width;
        h = d.height;
        d.dispose();
      } catch (_) {
        // Not really an image: goes as a plain file.
      }
    }
    final meta = FileMeta(randomId(), name, size, w > 0 ? 'image/$ext' : 'application/octet-stream', w, h);
    await room.files.add(f, meta);
    if (mounted) _say('file', meta.toJson());
  }

  Future<void> _doodle() async {
    final ink = Drawing();
    final s = await sheet<Strokes>(
      context,
      color: C.tint(C.sun, .5),
      (c) => Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: AspectRatio(aspectRatio: .92, child: Pad(ink)),
          ),
          const SizedBox(height: 14),
          InkTools(ink),
          const SizedBox(height: 14),
          ValueListenableBuilder(
            valueListenable: ink.done,
            builder: (_, _, _) =>
                Pill('Send doodle', icon: SolarIconsBold.plain2, onTap: ink.strokes.isEmpty ? null : () => Navigator.pop(c, [...ink.strokes])),
          ),
        ],
      ),
    );
    if (s != null) _say('doodle', s);
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 400), ink.dispose));
  }

  void _more() {
    FocusScope.of(context).unfocus();
    sheet<void>(
      context,
      (c) => Row(
        children: [
          for (final (icon, color, label, go) in [
            (SolarIconsBold.gallery, C.pink, 'Photo', () => _photo(ImageSource.gallery)),
            (SolarIconsBold.camera, C.blue, 'Camera', () => _photo(ImageSource.camera)),
            (SolarIconsBold.pen2, C.sun, 'Doodle', _doodle),
            (SolarIconsBold.file, C.green, 'File', _file),
          ])
            Expanded(
              child: Tap(
                onTap: () {
                  Navigator.pop(c);
                  go();
                },
                label: label,
                child: Column(
                  children: [
                    Tile(color, size: 62, child: Icon(icon, size: 29, color: C.paper)),
                    const SizedBox(height: 8),
                    Text(label, style: T.body(14, weight: 600)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _stickers() {
    FocusScope.of(context).unfocus();
    showStickers(context, room, (n) => _say('sticker', n));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Backdrop(
      lookColor(room.me.look),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Bar(
              'Chat',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder(
                    valueListenable: room.players,
                    builder: (_, ps, _) => _Stack([
                      for (final p in ps)
                        if (!p.isBot) p,
                    ]),
                  ),
                  const SizedBox(width: 8),
                  NetDot(room, size: 46),
                  if (room.chatFirst) ...[const SizedBox(width: 8), Dot(SolarIconsBold.userPlus, 'Invite', onTap: () => showInvite(context, room))],
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: room.chat,
                builder: (_, _) {
                  final items = room.chat.items;
                  if (items.isEmpty) return ListenableBuilder(listenable: Listenable.merge([room.players, room.net]), builder: (_, _) => _Empty(room));
                  return ChatList(
                    items: items,
                    me: room.me.id,
                    who: room.player,
                    files: room.files,
                    scroll: _scroll,
                    onFetch: (m) => room is HostRoom ? (room as HostRoom).fetch(m) : (room as GuestRoom).fetch(m),
                  );
                },
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 10 + MediaQuery.paddingOf(context).bottom),
              child: Fit(
                pad: EdgeInsets.zero,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Dot(SolarIconsOutline.addCircle, 'Send something', onTap: _more),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        style: T.body(17),
                        decoration: InputDecoration(
                          hintText: 'Say something',
                          hintStyle: T.body(17, color: C.dim),
                          counterText: '',
                          filled: true,
                          fillColor: const Color(0xD9FFFFFF),
                          isDense: true,
                          contentPadding: const EdgeInsets.fromLTRB(18, 14, 6, 13),
                          suffixIcon: Tap(
                            onTap: _stickers,
                            label: 'Stickers',
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: Icon(SolarIconsBold.stickerSmileCircle2, size: 24, color: C.ink),
                            ),
                          ),
                          suffixIconConstraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder(
                      valueListenable: _canSend,
                      builder: (_, can, _) => AnimatedOpacity(
                        duration: Ease.fast,
                        opacity: can ? 1 : .35,
                        child: Dot(SolarIconsBold.plain2, 'Send', bg: C.ink, fg: C.paper, onTap: can ? _send : null),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Stack extends StatelessWidget {
  const _Stack(this.people);
  final List<Player> people;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    width: 40 + (people.take(4).length - 1).clamp(0, 3) * 26,
    child: Stack(
      children: [
        for (final (i, p) in people.take(4).indexed)
          Positioned(
            left: i * 26,
            child: Opacity(opacity: p.online ? 1 : .4, child: Buddy(p.look, size: 40, alive: false)),
          ),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.room);
  final Room room;
  @override
  Widget build(BuildContext context) {
    final alone = !room.players.value.any((p) => p.id != room.me.id && !p.isBot);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Buddy(store.profile!.look, size: 150, mood: Mood.wink, disc: false),
            const SizedBox(height: 18),
            if (room.chatFirst && alone) ...[
              Text('Share this code', style: T.display(25)),
              const SizedBox(height: 4),
              FittedBox(child: Text(room.net.value == Net.live ? prettyCode(room.code) : '···· ····', style: T.display(52))),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Pill('Invite', icon: SolarIconsBold.plain2, onTap: room.net.value == Net.live ? () => showInvite(context, room) : null),
              ),
              const SizedBox(height: 16),
            ] else ...[
              Text(room.chatFirst ? 'Say hello' : 'Start the trash talk', style: T.display(25)),
              const SizedBox(height: 6),
            ],
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(SolarIconsBold.lockKeyhole, size: 16, color: C.dim),
                const SizedBox(width: 6),
                Text('Sealed between your phones', style: T.body(16, color: C.dim)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The message list, newest at the bottom. Builds only what is on screen.
class ChatList extends StatelessWidget {
  const ChatList({super.key, required this.items, required this.me, required this.who, required this.files, this.scroll, this.onFetch});
  final List<ChatMsg> items;
  final String me;
  final Player? Function(String id) who;
  final FileHub files;
  final ScrollController? scroll;
  final void Function(ChatMsg m)? onFetch;

  @override
  Widget build(BuildContext context) => ListView.builder(
    controller: scroll,
    reverse: true,
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
    itemCount: items.length,
    findChildIndexCallback: (k) {
      final i = items.lastIndexWhere((m) => m.id == (k as ValueKey<String>).value);
      return i < 0 ? null : items.length - 1 - i;
    },
    itemBuilder: (_, r) {
      final i = items.length - 1 - r, m = items[i];
      final first = i == 0 || items[i - 1].from != m.from, last = i == items.length - 1 || items[i + 1].from != m.from;
      return Fit(
        key: ValueKey(m.id),
        pad: EdgeInsets.zero,
        child: _Bubble(m, mine: m.from == me, who: who(m.from), first: first, last: last, files: files, onFetch: onFetch),
      );
    },
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m, {required this.mine, required this.who, required this.first, required this.last, required this.files, this.onFetch});
  final ChatMsg m;
  final bool mine, first, last;
  final Player? who;
  final FileHub files;
  final void Function(ChatMsg m)? onFetch;

  @override
  Widget build(BuildContext context) {
    final color = C.looks[(who?.look[1] ?? 0) % 8];
    final max = MediaQuery.sizeOf(context).width.clamp(0, 560) * .72;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(!mine && !first ? 8 : 22),
      topRight: Radius.circular(mine && !first ? 8 : 22),
      bottomLeft: Radius.circular(!mine && !last ? 8 : 22),
      bottomRight: Radius.circular(mine && !last ? 8 : 22),
    );
    final Widget body = switch (m.kind) {
      'text' => Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
        decoration: BoxDecoration(color: mine ? C.ink : const Color(0xE6FFFFFF), borderRadius: radius),
        child: Text(m.body as String, style: T.body(17, color: mine ? C.paper : C.ink, height: 1.32)),
      ),
      'sticker' => Column(
        children: [
          StickerArt(who?.look ?? const [0, 0, 0, 0, 0], m.body as int, size: 118),
          Text(stickers[(m.body as int) % stickers.length].$2, style: T.display(20)),
        ],
      ),
      'doodle' => Container(
        width: max * .86,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: C.tint(color, .5), borderRadius: BorderRadius.circular(26)),
        child: Sketch((m.body as List).cast<List<int>>(), radius: 21),
      ),
      _ => m.file!.isImage ? _Photo(m, files, max, onFetch) : _FileRow(m, files, max, onFetch, tint: const Color(0xE6FFFFFF)),
    };
    return Semantics(
      label: '${mine ? 'You' : who?.name ?? 'Someone'}: ${preview(m)}',
      child: Padding(
        padding: EdgeInsets.only(top: first ? 12 : 3),
        child: Row(
          mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!mine)
              SizedBox(
                width: 42,
                child: last && who != null ? Align(alignment: Alignment.bottomLeft, child: Buddy(who!.look, size: 36, alive: false)) : null,
              ),
            Column(
              crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!mine && first)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 4),
                    child: Text(who?.name ?? 'Someone', style: T.body(14, weight: 700, color: C.deep(color, .5))),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: max),
                  child: GestureDetector(
                    onLongPress: m.kind == 'text' ? () => _copy(m.body as String) : null,
                    child: AnimatedOpacity(duration: Ease.base, opacity: m.pending ? .55 : 1, child: body),
                  ),
                ),
                if (last && mine)
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 4),
                    child: Text(m.pending ? 'Waiting to send' : _clock(m.at), style: T.body(13, color: C.dim)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static void _copy(String s) {
    Clipboard.setData(ClipboardData(text: s));
    Buzz.solid();
    toast('Copied', icon: SolarIconsBold.checkCircle);
  }

  static String _clock(int at) {
    final t = DateTime.fromMillisecondsSinceEpoch(at);
    return '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
  }
}

String sizeText(int b) => b < 1024
    ? '$b B'
    : b < 1048576
    ? '${(b / 1024).round()} KB'
    : '${(b / 1048576).toStringAsFixed(b < 10485760 ? 1 : 0)} MB';

class _Progress extends StatelessWidget {
  const _Progress(this.v, this.onTap);
  final double v;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: v < 0 ? onTap : null,
    label: v < 0 ? 'Download' : '${(v * 100).round()} percent',
    child: Container(
      width: 46,
      height: 46,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: C.paper, shape: BoxShape.circle),
      child: v < 0
          ? Icon(SolarIconsBold.downloadMinimalistic, size: 20, color: C.ink)
          : CircularProgressIndicator(
              value: v == 0 ? null : v,
              strokeWidth: 3.4,
              strokeCap: StrokeCap.round,
              color: C.tint(C.sun, .5),
              backgroundColor: const Color(0x22888888),
            ),
    ),
  );
}

class _Photo extends StatelessWidget {
  const _Photo(this.m, this.files, this.max, this.onFetch);
  final ChatMsg m;
  final FileHub files;
  final double max;
  final void Function(ChatMsg m)? onFetch;

  @override
  Widget build(BuildContext context) {
    final f = m.file!, ratio = (f.w / f.h).clamp(.56, 1.9);
    final w = ratio < 1 ? max * .78 : max;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: w,
        height: w / ratio,
        child: ColoredBox(
          color: C.mist,
          child: ValueListenableBuilder(
            valueListenable: files.progress(f.id),
            builder: (_, v, _) => v >= 1
                ? Tap(
                    label: 'Open photo',
                    onTap: () => Navigator.push(context, screen<void>(_PhotoScreen(files.file(f.id), f))),
                    // Decoded at bubble size, so long chats stay light.
                    child: Hero(
                      tag: f.id,
                      child: Image.file(
                        files.file(f.id),
                        fit: BoxFit.cover,
                        cacheWidth: (w * MediaQuery.devicePixelRatioOf(context)).round(),
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const Center(child: Icon(SolarIconsOutline.galleryRemove, size: 32, color: C.dim)),
                      ),
                    ),
                  )
                : Center(child: _Progress(v, () => onFetch?.call(m))),
          ),
        ),
      ),
    );
  }
}

/// Files are stored by id, so they get their real name back before leaving the app.
Future<File> _named(File f, FileMeta meta) async {
  final out = File('${Directory.systemTemp.path}/toli_out/${meta.id}/${meta.name}');
  if (!await out.exists()) {
    await out.parent.create(recursive: true);
    await f.copy(out.path);
  }
  return out;
}

class _PhotoScreen extends StatelessWidget {
  const _PhotoScreen(this.file, this.meta);
  final File file;
  final FileMeta meta;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.ink,
    body: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: Hero(
                tag: meta.id,
                child: Image.file(file, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Dot(SolarIconsOutline.altArrowLeft, 'Back', bg: C.paper, onTap: () => Navigator.pop(context)),
                const Spacer(),
                Dot(
                  SolarIconsBold.share,
                  'Share or save',
                  bg: C.paper,
                  onTap: () async => SharePlus.instance.share(ShareParams(files: [XFile((await _named(file, meta)).path)])),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _FileRow extends StatelessWidget {
  const _FileRow(this.m, this.files, this.max, this.onFetch, {required this.tint});
  final ChatMsg m;
  final FileHub files;
  final double max;
  final Color tint;
  final void Function(ChatMsg m)? onFetch;

  Future<void> _open() async {
    final f = await _named(files.file(m.file!.id), m.file!);
    final r = await OpenFilex.open(f.path);
    if (r.type != ResultType.done) await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  }

  @override
  Widget build(BuildContext context) {
    final f = m.file!;
    return ValueListenableBuilder(
      valueListenable: files.progress(f.id),
      builder: (_, v, _) => Tap(
        onTap: v >= 1 ? _open : null,
        onLong: v >= 1 ? () async => SharePlus.instance.share(ShareParams(files: [XFile((await _named(files.file(f.id), f)).path)])) : null,
        child: Container(
          width: max,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(24)),
          child: Row(
            children: [
              if (v >= 1)
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(color: C.paper, shape: BoxShape.circle),
                  child: const Icon(SolarIconsBold.file, size: 22),
                )
              else
                _Progress(v, () => onFetch?.call(m)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.body(16, weight: 650, height: 1.15)),
                    const SizedBox(height: 2),
                    Text(v >= 0 && v < 1 ? '${sizeText((f.size * v).round())} of ${sizeText(f.size)}' : sizeText(f.size), style: T.body(14, color: C.dim)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A saved chat from an earlier room, read only.
class OldChat extends StatelessWidget {
  const OldChat(this.log, {super.key});
  final String log;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const Bar('Saved chat'),
          Expanded(
            child: FutureBuilder(
              future: store.readLog(log),
              builder: (_, s) {
                if (s.hasError) return Center(child: Text('This chat could not be read', style: T.body(17)));
                final d = s.data;
                if (d == null) return const SizedBox();
                final people = {for (final (_, p) in d) p.id: p};
                return ChatList(
                  items: [for (final (m, _) in d) m],
                  me: store.profile!.id,
                  who: (id) => people[id],
                  files: store.files,
                  onFetch: (_) => toast('This file was never downloaded'),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
