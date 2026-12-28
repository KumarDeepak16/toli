<div align="center">

<img src="docs/media/banner.png" alt="Toli: your gang, your games" width="100%">

<br>

**Party games between phones. One of your phones is the server.**

[![Download](https://img.shields.io/badge/Android-download-191824?style=for-the-badge&logo=android&logoColor=white)](https://github.com/KumarDeepak16/toli/releases/latest/download/toli.apk)
[![Version](https://img.shields.io/github/v/release/KumarDeepak16/toli?style=for-the-badge&color=f7508f&label=version)](https://github.com/KumarDeepak16/toli/releases/latest)
[![Licence](https://img.shields.io/badge/licence-MIT-ffb92e?style=for-the-badge)](LICENSE)
[![Flutter](https://img.shields.io/badge/made_with-Flutter-4a86ff?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)

<img src="docs/media/demo.webp" alt="The splash and home screen, a Ludo match, and Stone Paper Scissors being played" width="92%">

</div>

Toli is Hindi for your own little gang. Open a room, send the link, and play. There is no account, no ads and no server of ours: the phone that opens the room runs the game, and the others connect to it.

## Games

| | Players | What happens |
|---|---|---|
| **Ludo** | 2 to 4 | Roll, race, send rivals back, bring everyone home. Classic with 4 pieces or quick with 2 |
| **Rewind** | 2 to 8 | Everyone records a song and sends only its reverse. Sing the sound you got, play yours in reverse, and name the song in 2 chances. Its singer says right or wrong. Live players only |
| **Doodle** | 2 to 8 | One player picks a word, everybody draws it, the room votes |
| **Bingo** | 2 to 8 | Fill your own card, take turns calling, five lines win |
| **HexGL** | 2 to 8 | A 3D race, one lap, all at once. Hold left or right to steer. Your friends' ships are on the track |
| **Tower** | 2 to 8 | Drop floor on floor, all at once. Three misses and you are out |
| **Maze** | 2 to 8 | Four patterns, three levels, one maze for all. You see where the others are, but not the way they took. First at the star wins |
| **2048** | 2 to 8 | The same tiles for everyone, against the clock |
| **Tic Tac Toe** | 2 | Three in a row |
| **Stone Paper Scissors** | 2 to 8 | All hands at once, losers drop out |
| **Guess the Number** | 2 to 8 | Everyone hides a number. Crack the next player's before yours is cracked |

HexGL, Tower and 2048 are built on open-source games by others, see [assets/arcade](assets/arcade/README.md).

Every game except Rewind has a CPU at three strengths. All have a turn timer, short rules, and best of 1, 3, 5 or 7.

<div align="center">
<img src="docs/media/ludo.webp" width="16%" alt="A Ludo match"> <img src="docs/media/profile.webp" width="16%" alt="Picking a player"> <img src="docs/media/doodle-pick.webp" width="16%" alt="Picking a word to draw"> <img src="docs/media/doodle-vote-2.webp" width="16%" alt="Voting on drawings"> <img src="docs/media/ttt.webp" width="16%" alt="Tic Tac Toe"> <img src="docs/media/guess.webp" width="16%" alt="Guess the Number">
<br>
<img src="docs/media/rewind.webp" width="16%" alt="Rewind: a friend's tape in reverse, and your own two tools under it"> <img src="docs/media/lobby.webp" width="16%" alt="A room with its code"> <img src="docs/media/chat.webp" width="16%" alt="Chat with stickers, a drawing and a file"> <img src="docs/media/setup.webp" width="16%" alt="Match settings"> <img src="docs/media/stats.webp" width="16%" alt="Stats and level"> <img src="docs/media/home.webp" width="16%" alt="Home">
</div>

## More than games

- **Chat** with 24 stickers your own character acts out, drawings, photos and files, saved on your phone. The **Chat** button on the home screen opens a room just for talking
- **Live voice** that starts only after the other side says yes
- **Invites** by link, QR code or an 8 letter code
- **19 characters** with their own eyes, mouths, colours and headwear
- **Levels and stats** that grow with every match
- **Reconnect** after a lost signal. A room closes about two minutes after its host leaves the app
- **Your rooms** stay in a list. Open one again and its code, friends and chat are still there
- **Meme clips** for winners and losers after every round, none twice until all have played, and a board to send them mid-game
- **Your own sounds**: record up to 3 seconds, name it, send it. It stays on your phone; a friend's phone fetches it once
- **Updates** from GitHub inside the app. Android asks before it installs, and only accepts files signed with the same key
- **Lighter motion** in battery saver and on phones with little memory

<div align="center"><img src="docs/media/crew.png" alt="Seven of the characters" width="80%"></div>

## Install

Download the latest [`toli.apk`](https://github.com/KumarDeepak16/toli/releases/latest/download/toli.apk) and open it on the phone. It needs Android 8 or newer. If Android says the app does not fit the phone, it is an older 32-bit one: use [`toli-32bit.apk`](https://github.com/KumarDeepak16/toli/releases/latest/download/toli-32bit.apk).

## How it works

```mermaid
flowchart LR
  A[Host phone<br>rules, timers, scores] <-->|same Wi-Fi or hotspot<br>WebSocket| B[Friend]
  A <-->|internet<br>WebRTC| C[Friend]
```

Only one phone is the server: the one that opened the room. Everyone else just connects to it.

The host decides everything. Other phones send moves and draw what they are allowed to see, so a changed app cannot peek at your Bingo card, or the secret number. The host also rolls the Ludo die.

On the same Wi-Fi or hotspot, phones find each other directly. Over the internet, they first swap a sealed note through a public [ntfy](https://ntfy.sh) relay, then talk phone to phone. There is no relay for the game itself, so some mobile networks will not connect. A hotspot always helps.

## Privacy

- Names, chats, drawings and history stay on the phones in the room
- The microphone is used only while you record or talk. Songs for Rewind live in temporary files, and friends' sounds are cleared when the next room opens
- Everything between phones is encrypted (X25519, HKDF, ChaCha20-Poly1305) with keys made from the room code. Anyone who has the code can join, so share it only with friends
- No account, no ads
- The app can report how it is used, only if you allow it: a random number for the phone, the player name, the country, Android and app version, and minutes and matches for each day. It asks first, and Settings turns it off. The script that receives it is in [tool/usage](tool/usage/Code.gs)
- On start, the app asks GitHub whether there is a newer version. GitHub sees your IP address, nothing about you
- The relays and the public STUN server see your IP address when you play over the internet, but not what you send
- The encryption uses standard parts but has not been audited

## Build it

You need Flutter (stable) and the Android SDK.

```sh
flutter pub get
flutter run                                   # debug, on a phone or emulator
flutter test                                  # rules, network, every screen on three sizes
flutter build apk --release --split-per-abi   # signs with android/key.properties when it exists
# With usage numbers: put your link into env.json (see env.example.json), then add --dart-define-from-file=env.json
```

| Folder | What lives there |
|---|---|
| [`lib/games`](lib/games) | Rules only. No screens, no network |
| [`lib/net`](lib/net) | Rooms, encryption, Wi-Fi and WebRTC links, files, voice |
| [`lib/ui`](lib/ui) | Screens and boards |
| [`lib/core`](lib/core) | Storage, sound, levels |
| [`tool`](tool) | Makes the characters, sounds, voices, icons and pictures |

## Contribute

New games are the best gift: a game is one Dart class plus one screen. Characters, sounds, translations and bug reports are just as welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Versions are in the [changelog](CHANGELOG.md).

## Made by

**Deepak Kumar** · [1619.in](https://1619.in/) · [LinkedIn](https://www.linkedin.com/in/deepakkumar1916/) · [GitHub](https://github.com/KumarDeepak16)

Dedicated to my Dumbo. [MIT licence](LICENSE), except the meme clips `assets/voice/my-*.mp3`, which belong to their owners.
