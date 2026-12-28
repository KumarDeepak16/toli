import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/wav.dart';
import '../net/code.dart';
import 'kit.dart';
import 'theme.dart';

/// Tap to record, tap to stop. The ring shows how much time is left.
/// [onTake] gets a mono WAV, already brought up to a good volume.
class MicButton extends StatefulWidget {
  const MicButton({super.key, required this.longest, required this.onTake, this.size = 104, this.idle = 'Tap and speak'});
  final Duration longest;
  final ValueChanged<Wav> onTake;
  final double size;
  final String idle;
  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: widget.longest)..addStatusListener((s) => s == AnimationStatus.completed ? _stop() : null);
  File? _file;

  /// How loud the last moments were, newest at the end.
  final _levels = ValueNotifier(List.filled(21, 0.0));
  Timer? _meter;
  bool _on = false, _busy = false;

  @override
  void dispose() {
    if (_on) Device.call<bool>('recorded').whenComplete(_forget);
    _meter?.cancel();
    _levels.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _forget() {
    if (_file?.existsSync() ?? false) _file!.deleteSync();
  }

  Future<void> _start() async {
    if (_busy) return;
    _busy = true;
    _file = File('${Directory.systemTemp.path}/take_${randomId(4)}.wav');
    // A little longer than the ring, only as a safety net.
    final got = await Device.call<String>('record', {'path': _file!.path, 'ms': widget.longest.inMilliseconds + 700});
    _busy = false;
    if (!mounted) return;
    if (got == 'ready') return toast('Ready. Tap again to record', icon: SolarIconsBold.microphone, color: C.green);
    if (got != 'on') return toast('Toli needs the microphone for this', icon: SolarIconsBold.microphone, color: C.coral);
    Buzz.solid();
    setState(() => _on = true);
    _ring.forward(from: 0);
    _meter = Timer.periodic(const Duration(milliseconds: 70), (_) async {
      final v = await Device.call<double>('level') ?? 0;
      if (mounted && _on) _levels.value = [..._levels.value.skip(1), sqrt(v).clamp(0, 1)];
    });
  }

  Future<void> _stop() async {
    if (!_on || _busy) return;
    _busy = true;
    _ring.stop();
    _meter?.cancel();
    _levels.value = List.filled(21, 0);
    final kept = await Device.call<bool>('recorded') ?? false;
    final wav = kept && _file!.existsSync() ? Wav.parse(_file!.readAsBytesSync()) : null;
    _forget();
    _busy = false;
    if (!mounted) return;
    Buzz.light();
    setState(() => _on = false);
    _ring.value = 0;
    if (wav == null) return toast('Too short. Try once more', icon: SolarIconsBold.microphone);
    if (wav.silent) return toast('Only silence came in. Check the microphone', icon: SolarIconsBold.muted, color: C.coral);
    widget.onTake(Wav.parse(wav.louder())!);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tap(
          sound: null,
          label: _on ? 'Stop' : 'Record',
          onTap: _on ? _stop : _start,
          child: SizedBox.square(
            dimension: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _ring,
                    builder: (_, _) => CircularProgressIndicator(
                      value: _ring.value,
                      strokeWidth: s * .05,
                      strokeCap: StrokeCap.round,
                      color: C.coral,
                      backgroundColor: const Color(0x1415141B),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: Ease.base,
                  curve: Ease.out,
                  width: s * (_on ? .40 : .78),
                  height: s * (_on ? .40 : .78),
                  decoration: BoxDecoration(color: C.coral, borderRadius: BorderRadius.circular(s * (_on ? .12 : .39))),
                  child: _on ? null : Icon(SolarIconsBold.microphone, size: s * .34, color: C.paper),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        // While recording, the voice itself: proof that something comes in.
        SizedBox(
          height: 26,
          child: _on ? _meters() : Text(widget.idle, textAlign: TextAlign.center, style: T.body(15, weight: 600)),
        ),
        // No need to fill the ring.
        if (_on) Text('Tap to stop', style: T.body(15, weight: 600)),
      ],
    );
  }

  Widget _meters() => ValueListenableBuilder(
    valueListenable: _levels,
    builder: (_, l, _) => Semantics(
      label: 'Listening',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          for (final v in l)
            Container(
              width: 3.5,
              height: 4 + 21 * v,
              decoration: BoxDecoration(color: C.coral, borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    ),
  );
}
