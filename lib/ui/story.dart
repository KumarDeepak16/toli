import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solar_icons/solar_icons.dart';

import '../net/code.dart';
import 'buddy.dart';
import 'kit.dart';
import 'theme.dart';

/// What a story says: who, what for, the link behind the QR code, and the code to type.
typedef Story = ({List<int> look, String title, String code, String link, String hint, String text});

/// A tall picture with a QR code, as big as a phone screen, for stories and status.
/// The middle holds everything that counts: apps lay their own buttons over the top and the foot.
Future<Uint8List> storyPicture(Story s) async {
  const w = 1080.0, h = 1920.0;
  await Art.forLooks([s.look]);
  final logo = await _image('assets/brand/icon.png'), color = lookColor(s.look), rec = ui.PictureRecorder(), c = Canvas(rec);
  const all = Rect.fromLTWH(0, 0, w, h);
  c.drawRect(all, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(w, h), [C.tint(color, .30), C.deep(color, .12)]));
  final rays = Path();
  for (var i = 0; i < 14; i++) {
    final a = i * pi / 7 + .1;
    rays.addPolygon([Offset.zero, Offset.fromDirection(a, h), Offset.fromDirection(a + pi / 14, h)], true);
  }
  c
    ..save()
    ..translate(w / 2, 660)
    ..drawPath(rays, Paint()..color = const Color(0x24FFFFFF))
    ..drawCircle(Offset.zero, 330, Paint()..color = const Color(0x66FFFFFF))
    ..restore();

  double write(String t, TextStyle style, double top, {double width = 820, int lines = 1}) {
    var p = TextPainter(
      text: TextSpan(text: t, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: lines,
    )..layout(maxWidth: width);
    // Rather smaller than cut off.
    for (var size = style.fontSize!; p.didExceedMaxLines && size > 20; size -= 4) {
      p = TextPainter(
        text: TextSpan(
          text: t,
          style: style.copyWith(fontSize: size),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: lines,
      )..layout(maxWidth: width);
    }
    p.paint(c, Offset((w - p.width) / 2, top));
    return top + p.height;
  }

  // The name of the app, small, over the head.
  final name = TextPainter(
    text: TextSpan(text: 'toli', style: T.display(92)),
    textDirection: TextDirection.ltr,
  )..layout();
  final left = (w - 92 - 20 - name.width) / 2;
  c
    ..save()
    ..clipRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, 196, 92, 92), const Radius.circular(22)));
  paintImage(canvas: c, rect: Rect.fromLTWH(left, 196, 92, 92), image: logo, fit: BoxFit.contain, filterQuality: FilterQuality.high);
  c.restore();
  name.paint(c, Offset(left + 112, 242 - name.height / 2));

  const face = 640.0;
  c
    ..save()
    ..translate((w - face) / 2, 372);
  BuddyPainter(s.look, Mood.cheer, images: [for (final n in Art.namesFor(s.look)) Art.of(n)], disc: false).paint(c, const Size.square(face));
  c.restore();

  // The card stands in front of the character.
  final card = RRect.fromRectAndRadius(const Rect.fromLTRB(90, 970, w - 90, 1660), const Radius.circular(72));
  c
    ..drawRRect(card.shift(const Offset(0, 16)), Paint()..color = C.deep(color, .4).withValues(alpha: .5))
    ..drawRRect(card, Paint()..color = C.paper);
  final under = write(s.title, T.display(66), 1016, lines: 1);
  const qr = 380.0;
  c
    ..save()
    ..translate((w - qr) / 2, under + 30);
  QrPainter(
    data: s.link,
    version: QrVersions.auto,
    errorCorrectionLevel: QrErrorCorrectLevel.M,
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: C.ink),
    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: C.ink),
  ).paint(c, const Size.square(qr));
  c.restore();
  write(s.code, T.display(78), under + qr + 50);
  write('Scan to join on Toli', T.body(36, color: C.dim, weight: 560), 1660 - 60);
  write(site.replaceFirst('https://', ''), T.display(44, color: color.computeLuminance() > .3 ? C.ink : C.paper), 1716);

  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  logo.dispose();
  return png!.buffer.asUint8List();
}

Future<ui.Image> _image(String asset) async {
  final codec = await ui.instantiateImageCodecFromBuffer(await rootBundle.loadBuffer(asset));
  final img = (await codec.getNextFrame()).image;
  codec.dispose();
  return img;
}

/// Shows the picture before it goes out, with the plain link beside it.
Future<void> showStory(BuildContext context, Story s) => sheet<void>(context, (_) => _StorySheet(s));

class _StorySheet extends StatefulWidget {
  const _StorySheet(this.s);
  final Story s;
  @override
  State<_StorySheet> createState() => _StorySheetState();
}

class _StorySheetState extends State<_StorySheet> {
  Uint8List? _png;

  @override
  void initState() {
    super.initState();
    storyPicture(widget.s).then((p) => mounted ? setState(() => _png = p) : null);
  }

  Future<void> _picture() async {
    final f = File('${(await getTemporaryDirectory()).path}/toli-story.png');
    await f.writeAsBytes(_png!, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'image/png')],
        text: widget.s.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = min(430.0, MediaQuery.sizeOf(context).height * .5);
    return Column(
      children: [
        Text('Share', style: T.display(28)),
        const SizedBox(height: 14),
        Container(
          height: h,
          width: h * 9 / 16,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(26)),
          child: AnimatedOpacity(
            opacity: _png == null ? 0 : 1,
            duration: Ease.base,
            child: _png == null
                ? null
                : Image.memory(
                    _png!,
                    fit: BoxFit.cover,
                    cacheHeight: (h * MediaQuery.devicePixelRatioOf(context)).round(),
                    semanticLabel: 'Picture with a QR code',
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          widget.s.hint,
          textAlign: TextAlign.center,
          style: T.body(14, color: C.dim),
        ),
        const SizedBox(height: 16),
        Row(
          spacing: 10,
          children: [
            Expanded(
              flex: 4,
              child: Pill(
                'Link',
                icon: SolarIconsBold.linkMinimalistic,
                color: C.paper,
                onTap: () => SharePlus.instance.share(ShareParams(text: widget.s.text)),
              ),
            ),
            Expanded(
              flex: 5,
              child: Pill('Story', icon: SolarIconsBold.gallery, onTap: _png == null ? null : _picture),
            ),
          ],
        ),
      ],
    );
  }
}
