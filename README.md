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
| **Snakes & Ladders** | 2 to 6 | The snakes and ladders lie somewhere else every time. A snake swallows you and lets you out at its tail |
| **Doodle** | 2 to 8 | One player picks a word, everybody draws it with brush, fill and shapes, the room votes |
| **Sharbat** | 1 to 8 | Pour until every glass holds one colour. Alone it never ends, with more colours each time. With friends the least time wins |
| **Tower** | 1 to 8 | Drop floor on floor, all at once. 3, 5 or 7 lives, one for each miss, or no limit, and the last one builds on. Alone you play for your own best |
| **Bingo** | 2 to 8 | Fill your own card, take turns calling, five lines win |
| **Tic Tac Toe** | 2 | Three in a row |
| **Stone Paper Scissors** | 2 | Both hands at once |

Tower is built on an open-source game by others, see [assets/arcade](assets/arcade/README.md).

Every game except Tower has a CPU. All have short rules, and ask only what they need before they start.

<div align="center">
<img src="docs/media/ludo.webp" width="16%" alt="A Ludo match"> <img src="docs/media/profile.webp" width="16%" alt="Picking a player"> <img src="docs/media/doodle-pick.webp" width="16%" alt="Picking a word to draw"> <img src="docs/media/doodle-vote-2.webp" width="16%" alt="Voting on drawings"> <img src="docs/media/ttt.webp" width="16%" alt="Tic Tac Toe"> <img src="docs/media/sharbat.webp" width="16%" alt="Sharbat: glasses of colour being sorted">
<br>
<img src="docs/media/snakes.webp" width="16%" alt="Snakes and Ladders with colourful snakes"> <img src="docs/media/lobby.webp" width="16%" alt="A room with its code"> <img src="docs/media/chat.webp" width="16%" alt="Chat with stickers, a drawing and a file"> <img src="docs/media/setup.webp" width="16%" alt="Match settings"> <img src="docs/media/stats.webp" width="16%" alt="Stats and level"> <img src="docs/media/home.webp" width="16%" alt="Home">
</div>

## More than games

- **Chat** with 24 stickers your own character acts out, drawings, photos and files, saved on your phone. The **Chat** button on the home screen opens a room just for talking
- **Live voice** that starts only after the other side says yes
- **Listen together**: pick songs from your phone, and they play on every phone at the same moment, also during a game. One list for the room. The songs are sent first, so a slow line does not make them stutter. Or share a song or a playlist from YouTube to Toli, and every phone plays it from there
- **Adda**: everyone who has Toli open right now, and one tap to play with them
- **Invites** by link, QR code or an 8 letter code
- **22 characters** with their own eyes, mouths, colours and headwear
- **Levels and stats** that grow with every match. The latest 20 games stay in the list, all of them in the totals
- **Reconnect** after a lost signal. A room stays open while you use other apps, for up to three hours, and closes when you swipe Toli away
- **Ping a friend**, also while their Toli is behind another app: every phone has a Toli tag. Send yours as a link, or as a picture with a QR code for your story: one tap, and both phones have each other. Then ring at their phone, and they are in with one tap
- **One room for each phone**, always with the same code and chat. The host can take anyone out with the cross on their picture
- **Meme clips** for winners and losers after every round, none twice until all have played, and a board to send them mid-game
- **Your own sounds**: record up to 3 seconds, name it, send it. It stays on your phone; a friend's phone fetches it once
- **Updates** from GitHub inside the app. Android asks before it installs, and only accepts files signed with the same key
- **Lighter motion** when the battery is low and on phones with little memory

<div align="center"><img src="docs/media/crew.png" alt="Seven of the characters" width="80%"></div>

## Install

Download the latest [`toli.apk`](https://github.com/KumarDeepak16/toli/releases/latest/download/toli.apk) and open it on the phone. It needs Android 8 or newer. If Android says the app does not fit the phone, it is an older 32-bit one: use [`toli-32bit.apk`](https://github.com/KumarDeepak16/toli/releases/latest/download/toli-32bit.apk).

## How it works

```mermaid
flowchart LR
  A[Host phone<br>rules, timers, scores] <-->|same Wi-Fi or hotspot<br>WebSocket| B[Friend]
  A <-->|internet<br>WebRTC| C[Friend]
  A <-.->|no direct line<br>sealed, through a public broker| D[Friend]
```

Only one phone is the server: the one that opened the room. Everyone else just connects to it.

The host decides everything. Other phones send moves and draw what they are allowed to see, so a changed app cannot peek at your Bingo card. The host also rolls the Ludo die.

On the same Wi-Fi or hotspot, phones find each other directly. Over the internet, they first swap a sealed note through public [ntfy](https://ntfy.sh) relays and MQTT brokers, then talk phone to phone. Some mobile networks allow no direct line at all. Then the sealed game goes through one of the brokers (HiveMQ, EMQX, Mosquitto): a little slower, no files over 3 MB, and live voice may not connect. They are free public servers without any promise, so a hotspot is still the best line.

## Privacy

- Names, chats, drawings and history stay on the phones in the room. Each start clears what the latest 20 games and your own room no longer show
- A song you play for everyone is sent to the phones in the room as a file, like one in the chat, and cleared on the next start. One from YouTube is played by each phone from YouTube, which then sees its IP address and what it plays
- The microphone is used only while you record or talk. Friends' sounds are cleared when the next room opens
- Everything between phones is encrypted (X25519, HKDF, ChaCha20-Poly1305) with keys made from the room code. Anyone who has the code can join, so share it only with friends
- No account, no ads
- A new phone is counted once: a random number, the country, the phone model, Android and app version. No name. Only if you allow it, the app also reports the player name, and minutes and matches for each day. It asks first, and Settings turns it off. The script that receives it is in [tool/usage](tool/usage/Code.gs)
- On start, the app asks GitHub whether there is a newer version. GitHub sees your IP address, nothing about you
- The relays, the brokers and the public STUN servers see your IP address when you play over the internet, but not what you send
- Anyone who knows your Toli tag can add you, see your name and player, ping you, and could read which room a friend pings you into. Share it only with friends
- While Toli is open, your player name and face show on the Adda page to everyone who has Toli open, over the public brokers, and anyone who reads the source could read that list. They can ask you to play, and you say yes or no. A room made that way gets a new code, keeps no chat and shares no tag. The call is sealed for the phone it goes to, so nobody else reads the code. The list itself is not checked, so a name in it proves nothing. One switch on that page hides you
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
