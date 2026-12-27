import 'package:material_ui/material_ui.dart';

import 'buddy.dart';

/// A rendered object from assets/cast.
class Prop extends StatelessWidget {
  const Prop(this.name, {super.key, this.size = 96});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Art.version,
    builder: (_, _) => SizedBox.square(
      dimension: size,
      child: RawImage(image: Art.of(name), fit: BoxFit.contain, filterQuality: FilterQuality.medium),
    ),
  );
}

/// The mascot of a game.
class GameArt extends StatelessWidget {
  const GameArt(this.kind, {super.key, this.size = 96});
  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) => kind == 'rps'
      ? SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -size * .06,
                bottom: -size * .04,
                child: Transform.rotate(angle: -.24, child: Prop('h-stone', size: size * .70)),
              ),
              Positioned(
                right: -size * .08,
                top: -size * .02,
                child: Transform.rotate(angle: .22, child: Prop('h-scissors', size: size * .76)),
              ),
            ],
          ),
        )
      : Prop('g-$kind', size: size);
}
