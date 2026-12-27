# Contributing

Bug reports, games, sounds, characters and translations are all welcome.

1. For anything bigger than a fix, open an issue first so we agree on the shape.
2. Branch from `main`: `feat/...` or `fix/...`.
3. Run `flutter analyze` and `flutter test`. Both must be clean.
4. Open a pull request. Add a screenshot when something looks different.

## Adding a game

A game is one plain Dart class that extends `Game` in [lib/games/game.dart](lib/games/game.dart). It runs only on the host phone.

- `act` judges a move and returns a reason when it says no
- `view` returns what one player may see. Never put secrets in it
- `timeout` keeps the round moving when someone goes quiet
- `bot` gives the CPU its move

Add it to the `games` list, give it a screen in `lib/ui/games/`, and `test/matches_test.dart` will play it with every mix of people, CPUs and leavers.

## Art and sound

Characters and objects are shapes in [tool/render/scene.glsl](tool/render/scene.glsl), rendered by `node tool/render/render.mjs out`. Sounds come from [tool/make_audio.py](tool/make_audio.py). Icons and banners come from `flutter test tool/make_brand.dart`.

Voices take two steps: [tool/make_voice.py](tool/make_voice.py) speaks every line several times, [tool/pick_voice.py](tool/pick_voice.py) keeps the clearest take.

## Releasing

1. Raise the version in `pubspec.yaml` (also the number after `+`) and in `lib/core/app.dart`, and add a section to `CHANGELOG.md`.
2. Tag it and push the tag: `git tag v1.0.1 && git push origin v1.0.1`.

GitHub tests, builds, signs and publishes the APKs. It needs two repository secrets: `KEYSTORE`, the signing key file as base64, and `KEY_PROPERTIES`, the text of `android/key.properties`.
