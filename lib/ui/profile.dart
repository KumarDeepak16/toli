import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../main.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'home.dart';
import 'kit.dart';
import 'theme.dart';

/// Build your character and name it. Also used to edit later.
class ProfileEdit extends StatefulWidget {
  const ProfileEdit({super.key, this.first = false});
  final bool first;
  @override
  State<ProfileEdit> createState() => _ProfileEditState();
}

class _ProfileEditState extends State<ProfileEdit> {
  late final _name = TextEditingController(text: store.profile?.name ?? '');
  late List<int> _look = [...(store.profile?.look ?? randomLook())];
  int _tab = 0;
  Mood _mood = Mood.idle;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _pick(int i) => setState(() {
    _look = [..._look]..[_tab] = i;
    _mood = _mood == Mood.happy ? Mood.wink : Mood.happy;
  });

  void _save() {
    final name = cleanName(_name.text);
    if (name == null) {
      Buzz.bad();
      Sound.play('error');
      setState(() => _mood = Mood.shock);
      return toast('Your character needs a name first', icon: SolarIconsBold.dangerCircle, color: C.mirch);
    }
    store.saveProfile(name, _look);
    if (!widget.first) return Navigator.pop(context);
    Sound.play('join');
    Sound.say('welcome', after: 250);
    Navigator.of(context).pushReplacement(screen<void>(const Home()));
    WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
  }

  @override
  Widget build(BuildContext context) {
    final color = C.looks[_look[1] % 8];
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: AnimatedContainer(
        duration: Ease.slow,
        color: C.tint(color, .78),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    if (!widget.first)
                      Dot(SolarIconsOutline.altArrowLeft, 'Back', bg: C.paper, onTap: () => Navigator.pop(context))
                    else
                      const SizedBox(height: 48),
                    const Spacer(),
                    Dot(
                      SolarIconsBold.shuffle,
                      'Surprise me',
                      bg: C.paper,
                      onTap: () => setState(() {
                        _look = randomLook();
                        _mood = _mood == Mood.cheer ? Mood.happy : Mood.cheer;
                      }),
                    ),
                  ],
                ),
              ),
              if (!typing) ...[
                Text(widget.first ? 'Who are you?' : 'New look?', style: T.display(34)),
                const SizedBox(height: 4),
                Text('Stays on this phone.', style: T.body(16, color: C.dim)),
              ],
              Expanded(
                child: LayoutBuilder(
                  builder: (_, box) => Center(
                    child: Buddy(_look, size: min(box.maxHeight * .92, box.maxWidth * .72), mood: _mood),
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.paddingOf(context).bottom),
                decoration: const BoxDecoration(
                  color: C.paper,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
                ),
                child: Fit(
                  pad: EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _name,
                        maxLength: 14,
                        textAlign: TextAlign.center,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\n\t]'))],
                        style: T.display(26),
                        decoration: InputDecoration(
                          hintText: 'Your name',
                          hintStyle: T.display(26, color: const Color(0xFF8F8E9B)),
                          counterText: '',
                          filled: true,
                          fillColor: C.mist,
                          contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                        ),
                      ),
                      if (!typing) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 40,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: 6,
                            separatorBuilder: (_, _) => const SizedBox(width: 6),
                            itemBuilder: (_, i) => Tap(
                              onTap: () => setState(() => _tab = i),
                              child: AnimatedContainer(
                                duration: Ease.fast,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                decoration: BoxDecoration(color: i == _tab ? C.ink : C.mist, borderRadius: BorderRadius.circular(20)),
                                child: Text(lookNames[i], style: T.body(15, weight: 650, color: i == _tab ? C.paper : C.ink, height: 1)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            key: ValueKey(_tab),
                            scrollDirection: Axis.horizontal,
                            itemCount: lookCounts[_tab],
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (_, i) {
                              final on = _look[_tab] == i;
                              return Tap(
                                onTap: () => _pick(i),
                                sound: 'pop',
                                label: '${lookNames[_tab]} ${i + 1}',
                                child: AnimatedContainer(
                                  duration: Ease.fast,
                                  width: 76,
                                  decoration: BoxDecoration(
                                    color: on ? C.tint(color, .7) : C.mist,
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(color: on ? C.ink : Colors.transparent, width: 2.5),
                                  ),
                                  child: Center(child: Buddy([..._look]..[_tab] = i, size: 56, alive: false)),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Pill(widget.first ? "Let's play" : 'Save', onTap: _save),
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
}
