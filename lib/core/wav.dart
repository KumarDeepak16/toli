import 'dart:math';
import 'dart:typed_data';

/// A mono, 16 bit recording from the phone's own recorder, ready to be turned around.
class Wav {
  Wav._(this.bytes, this._at, this._samples, this.rate);

  /// Null for anything else than a mono 16 bit PCM file.
  static Wav? parse(Uint8List b) {
    if (b.length < 46) return null;
    final d = ByteData.sublistView(b);
    String tag(int at) => String.fromCharCodes(b.sublist(at, at + 4));
    if (tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;
    var rate = 0;
    for (var at = 12; at + 8 <= b.length;) {
      final size = d.getUint32(at + 4, Endian.little), body = at + 8;
      if (tag(at) == 'fmt ' && body + 16 <= b.length) {
        if (d.getUint16(body, Endian.little) != 1 || d.getUint16(body + 2, Endian.little) != 1 || d.getUint16(body + 14, Endian.little) != 16) return null;
        rate = d.getUint32(body + 4, Endian.little);
      } else if (tag(at) == 'data') {
        final n = min(size, b.length - body) ~/ 2;
        return rate < 4000 || n == 0 ? null : Wav._(b, body, n, rate);
      }
      at = body + size + (size & 1);
    }
    return null;
  }

  /// The whole file.
  final Uint8List bytes;
  final int _at, _samples, rate;
  late final _data = ByteData.sublistView(bytes, _at, _at + _samples * 2);
  int _s(int i) => _data.getInt16(i * 2, Endian.little);

  /// Nothing was heard, not even a room.
  bool get silent {
    for (var i = 0; i < _samples; i++) {
      if (_s(i).abs() > 90) return false;
    }
    return true;
  }

  Duration get length => Duration(milliseconds: _samples * 1000 ~/ rate);

  /// The same sound from its end to its start.
  Uint8List reversed() => _build((i) => _s(_samples - 1 - i).toDouble());

  /// Quiet voices brought up, so a tape is easy to hear. Never more than eight times.
  Uint8List louder() {
    var top = 1;
    for (var i = 0; i < _samples; i++) {
      top = max(top, _s(i).abs());
    }
    final k = min(8.0, 29000 / top);
    return _build((i) => _s(i) * k);
  }

  /// Quicker and higher, like a cartoon: how a CPU sings.
  Uint8List squeaky() {
    final out = Uint8List.fromList(bytes), d = ByteData.sublistView(out), fast = (rate * 1.35).round();
    // The phone's recorder always writes the format right after the 12 byte head.
    d
      ..setUint32(24, fast, Endian.little)
      ..setUint32(28, fast * 2, Endian.little);
    return out;
  }

  Uint8List _build(double Function(int i) at) {
    final out = Uint8List.fromList(bytes), d = ByteData.sublistView(out, _at);
    for (var i = 0; i < _samples; i++) {
      d.setInt16(i * 2, at(i).round().clamp(-32768, 32767), Endian.little);
    }
    return out;
  }

  /// [n] bars from 0 to 1, for drawing.
  List<double> bars(int n) {
    final all = [
      for (var b = 0; b < n; b++)
        () {
          final from = b * _samples ~/ n, to = max(from + 1, (b + 1) * _samples ~/ n);
          var sum = 0.0;
          for (var i = from; i < min(to, _samples); i += 4) {
            sum += _s(i).abs();
          }
          return sum / ((to - from) / 4);
        }(),
    ];
    final top = all.reduce(max);
    return [for (final v in all) top < 40 ? 0 : v / top];
  }
}
