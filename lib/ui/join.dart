import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/code.dart';
import 'invite.dart';
import 'kit.dart';
import 'room_screen.dart';
import 'theme.dart';

/// [passing] is for a room of someone met online: they do not get this phone's tag.
Future<void> joinRoom(NavigatorState nav, String code, {String? token, bool passing = false}) {
  Device.call<void>('ask');
  final guest = newGuest(code);
  if (passing) guest.me.no = null;
  final room = enter(guest, passing: passing)..token = token ?? store.seatIn(code);
  room.join();
  return nav.push(screen<void>(const RoomScreen()));
}

Future<void> showJoin(BuildContext context) async {
  final nav = Navigator.of(context);
  final code = await sheet<String>(context, (_) => const _JoinSheet());
  if (code != null && nav.mounted && await showInvited(nav.context, code)) await joinRoom(nav, code);
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet();
  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  final _c = TextEditingController(), _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _c.addListener(_check);
  }

  void _check() {
    setState(() {});
    if (_c.text.length == codeLength && parseCode(_c.text) != null) {
      Sound.play('pop');
      Navigator.pop(context, parseCode(_c.text));
    }
  }

  Future<void> _paste() async {
    final code = parseCode((await Clipboard.getData('text/plain'))?.text ?? '');
    if (!mounted) return;
    if (code == null) {
      Buzz.bad();
      return toast('No room code in what you copied', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    _c.text = code;
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _c.text;
    return Column(
      children: [
        Text('Room code', style: T.display(27)),
        const SizedBox(height: 6),
        Text('Ask the host, or tap the invite link.', style: T.body(17, color: C.dim)),
        const SizedBox(height: 24),
        Stack(
          children: [
            Row(
              children: [
                for (var i = 0; i < codeLength; i++) ...[
                  if (i > 0) SizedBox(width: i == 4 ? 14 : 5),
                  Expanded(
                    child: AnimatedContainer(
                      duration: Ease.fast,
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i < t.length ? C.tint(C.looks[i % 7], .66) : C.mist,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(width: 2.5, color: i == t.length ? C.ink : Colors.transparent),
                      ),
                      child: Text(i < t.length ? t[i] : '', style: T.display(24)),
                    ),
                  ),
                ],
              ],
            ),
            // The real field sits on top, invisible, so keyboards and screen readers just work.
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _c,
                  focusNode: _focus,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    TextInputFormatter.withFunction((old, v) {
                      final code = parseCode(v.text);
                      final s = code ?? v.text.toUpperCase().split('').where(alphabet.contains).take(codeLength).join();
                      return TextEditingValue(
                        text: s,
                        selection: TextSelection.collapsed(offset: s.length),
                      );
                    }),
                  ],
                  decoration: const InputDecoration(border: InputBorder.none, labelText: 'Room code'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Pill('Paste invite', icon: SolarIconsBold.copy, onTap: _paste),
      ],
    );
  }
}
