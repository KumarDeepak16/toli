import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app.dart';
import '../net/code.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'kit.dart';
import 'settings.dart';
import 'story.dart';
import 'theme.dart';

String inviteText(Room r) => '${r.me.name} wants to play on Toli.\nTap to join the room:\n${inviteLink(r.code)}\n\nCode: ${prettyCode(r.code)}';

/// For friends who do not have the app yet.
const shareText = 'Come play Toli with me. Ludo, Snakes & Ladders, Doodle, Bingo and more for the gang. Free, no account.\nGet the app: $site';

Future<void> shareApp() => SharePlus.instance.share(ShareParams(text: shareText));

Future<void> shareWhatsApp(Room r) async {
  final text = Uri.encodeComponent(inviteText(r));
  // The app first, its web page when it is not installed.
  for (final url in ['whatsapp://send?text=$text', 'https://wa.me/?text=$text']) {
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false)) return;
  }
  copyText(inviteText(r), 'WhatsApp is not here, so the invite is copied');
}

/// The ticket: code, QR and every way to send it.
Future<void> showInvite(BuildContext context, Room r) => sheet<void>(
  context,
  (c) => Column(
    children: [
      _Ticket(r),
      const SizedBox(height: 18),
      Row(
        children: [
          Expanded(
            child: _Way('WhatsApp', const Color(0xFF25D366), Image.asset('assets/brand/whatsapp.png', width: 30), () {
              Navigator.pop(c);
              shareWhatsApp(r);
            }),
          ),
          Expanded(
            child: _Way(
              'Copy link',
              C.blue,
              const Icon(SolarIconsBold.linkMinimalistic, color: C.paper, size: 28),
              () => copyText(inviteLink(r.code), 'Link copied'),
            ),
          ),
          Expanded(
            child: _Way('Copy code', C.violet, const Icon(SolarIconsBold.copy, color: C.paper, size: 26), () => copyText(prettyCode(r.code), 'Code copied')),
          ),
          Expanded(
            child: _Way('Story', C.pink, const Icon(SolarIconsBold.gallery, color: C.paper, size: 26), () {
              Navigator.pop(c);
              showStory(context, (
                look: r.me.look,
                title: '${r.isHost ? r.me.name : 'The gang'} wants you in',
                code: prettyCode(r.code),
                link: inviteLink(r.code),
                hint: 'Whoever scans it can come into the room.',
                text: inviteText(r),
              ));
            }),
          ),
        ],
      ),
    ],
  ),
);

class _Way extends StatelessWidget {
  const _Way(this.label, this.color, this.icon, this.onTap);
  final String label;
  final Color color;
  final Widget icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: label,
    child: Column(
      children: [
        Tile(color, size: 60, child: icon),
        const SizedBox(height: 7),
        Text(label, maxLines: 1, style: T.body(13.5, weight: 600)),
      ],
    ),
  );
}

class _Ticket extends StatelessWidget {
  const _Ticket(this.r);
  final Room r;
  @override
  Widget build(BuildContext context) {
    final color = lookColor(r.me.look);
    return ClipPath(
      clipper: _Notch(),
      child: ColoredBox(
        color: C.tint(color, .45),
        child: Column(
          children: [
            SizedBox(
              height: 132,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [Positioned(bottom: -18, child: Buddy(r.me.look, size: 150, disc: false, mood: Mood.happy))],
              ),
            ),
            Container(
              width: double.infinity,
              color: const Color(0xB3FFFFFF),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
              child: Column(
                children: [
                  Text('${r.isHost ? r.me.name : 'The gang'} wants you in', textAlign: TextAlign.center, style: T.display(24)),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(24)),
                    child: QrImageView(
                      data: inviteLink(r.code),
                      size: 148,
                      padding: EdgeInsets.zero,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: C.ink),
                      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: C.ink),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(prettyCode(r.code), style: T.display(34)),
                  Text('Opens the app, or the download page', style: T.body(14, color: C.dim)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded card with a bite out of each side, like a ticket stub.
class _Notch extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path.combine(
    PathOperation.difference,
    Path()..addRSuperellipse(RSuperellipse.fromRectAndRadius(Offset.zero & s, const Radius.circular(36))),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, 132), radius: 12))
      ..addOval(Rect.fromCircle(center: Offset(s.width, 132), radius: 12)),
  );
  @override
  bool shouldReclip(_Notch old) => false;
}

/// What an opened or pasted invite looks like before joining. True to join.
Future<bool> showInvited(BuildContext context, String code) async {
  // Worked out while the player reads, so the join starts at once.
  unawaited(RoomKeys.derive(code));
  return await sheet<bool>(
        context,
        (c) => Column(
          children: [
            SizedBox(
              height: 150,
              child: Stack(
                alignment: Alignment.bottomCenter,
                clipBehavior: Clip.none,
                children: [
                  const Positioned(left: 20, bottom: 0, child: Buddy([shapeCount + 1, 1, 0, 1, 0], size: 104, mood: Mood.happy)),
                  const Positioned(right: 20, bottom: 0, child: Buddy([2, 2, 0, 4, 0], size: 104, mood: Mood.wink)),
                  Buddy(store.profile?.look ?? const [dumbo, 3, 0, 1, 0], size: 140, mood: Mood.cheer),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text('You are invited', style: T.display(29)),
            const SizedBox(height: 4),
            Text('A room is waiting for you.', style: T.body(16, color: C.dim)),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(24)),
              child: Text(prettyCode(code), style: T.display(32)),
            ),
            const SizedBox(height: 16),
            Pill('Join the room', onTap: () => Navigator.pop(c, true)),
            const SizedBox(height: 8),
            Pill('Not now', color: C.paper, onTap: () => Navigator.pop(c, false)),
          ],
        ),
      ) ??
      false;
}
