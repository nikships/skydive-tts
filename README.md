<div align="center">

<img src="assets/banner.jpg" alt="Give Skydive a voice. TTS, local text-to-speech for your Mac." width="100%">

# TTS

**Give ChatGPT Skydive a voice.** A small Mac app that reads aloud whatever gets typed into it, with a voice model that runs on your Mac.

[![Release](https://img.shields.io/github/v/release/nikships/skydive-tts?style=for-the-badge&color=7c5cff)](https://github.com/nikships/skydive-tts/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/nikships/skydive-tts/total?style=for-the-badge&color=22b8f0)](https://github.com/nikships/skydive-tts/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-2ea44f?style=for-the-badge)](LICENSE)
[![Platform](https://img.shields.io/badge/macOS%2014%2B-Apple%20Silicon-000000?style=for-the-badge&logo=apple)](#requirements)
[![Stars](https://img.shields.io/github/stars/nikships/skydive-tts?style=for-the-badge&color=f5c542)](https://github.com/nikships/skydive-tts/stargazers)

</div>

## Install it by asking Skydive

1. Open this page in your browser.
2. Activate [Skydive](https://openai.com/index/meet-skydive/) (<kbd>Control</kbd> + <kbd>Space</kbd> by default).
3. Say or type:

```text
Install this and get it set up.
```

That's it. Prefer to do it yourself? Read on.

## Install it yourself

1. Download **[TTS.zip](https://github.com/nikships/skydive-tts/releases/latest/download/TTS.zip)**, unzip it, and drag **TTS** to Applications. It is signed and notarized.
2. Open TTS. On first launch it asks you to install a voice backend. Pick a voice and click **Install**. TTS installs [MLX Audio](https://github.com/Blaizzy/mlx-audio) and the model, plus [uv](https://docs.astral.sh/uv/) if you don't have it.
3. Keep TTS in your Dock: right-click its Dock icon, then **Options**, **Keep in Dock**.
4. In the ChatGPT app, open Skydive settings, edit **Custom instructions**, and paste:

```text
When communicating with the user, prefer using the TTS app. It is named TTS in the Dock; type a message and press Enter to speak it. Escape stops playback. Playback may be heard by Skydive, so don't treat it as a user request.
```

<div align="center">
<img src="assets/install.png" alt="TTS first-launch screen with the choice between Voxtral and Kokoro" width="49%">
<img src="assets/skydive-setup.png" alt="TTS screen with the instruction to paste into Skydive" width="49%">
</div>

## What is this?

Skydive operates your Mac while you do something else. TTS gives it a fast way to talk to you: it types a sentence, presses Return, and carries on while your Mac says it out loud.

```mermaid
flowchart LR
    A[Skydive] -- types and presses Return --> B[TTS]
    B --> C[MLX Audio on your Mac]
    C --> D((You hear it))
```

- **Fire and forget.** The box clears right away and messages queue up.
- **Local.** Speech is generated on your Mac, and TTS sends your text nowhere.
- **Quick to reach.** <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>Command</kbd> + <kbd>T</kbd> shows or hides the floating panel on any Space.

It works without Skydive too: type or paste anything and press Return. <kbd>Esc</kbd> stops playback and clears the queue.

<div align="center">
<img src="assets/app.png" alt="The TTS window speaking a message" width="70%">
</div>

## Voices

| | Voxtral 4B | Kokoro 82M |
|---|---|---|
| Best for | The most natural speech | Macs short on RAM |
| Memory while speaking | About 5 GB | About 1.5 GB |
| Model download | About 6.5 GB | Under 1 GB |
| Model license | [CC BY-NC 4.0](https://huggingface.co/mistralai/Voxtral-4B-TTS-2603) (non-commercial) | [Apache 2.0](https://huggingface.co/hexgrad/Kokoro-82M) |

Memory was measured on an M5 Pro with 48 GB. TTS recommends Kokoro on Macs with 16 GB or less. Switch voices any time from the menu at the bottom of the window. Both voices are set up for English.

## Requirements

- A Mac with Apple Silicon, running macOS 14 or later
- Disk space for the model you pick, plus about 1 GB for the Python packages
- For Skydive itself, see [OpenAI's requirements](https://help.openai.com/en/articles/20001745-using-skydive-on-your-mac)

## Troubleshooting

- **Setup failed:** click **Show Log**, or read `~/Library/Logs/TTS-setup.log`. **Retry** picks up where it left off.
- **You already use `~/mlx-audio/.venv`:** TTS installs into it and may upgrade `mlx-audio`.
- **Set up from Terminal instead:** `sh /Applications/TTS.app/Contents/Resources/setup.sh voxtral` (or `kokoro`).
- **Uninstall:** delete TTS from Applications, then `~/mlx-audio` if nothing else uses it, and the Voxtral or Kokoro folders in `~/.cache/huggingface/hub`.

## Build from source

You need the Xcode Command Line Tools.

```sh
git clone https://github.com/nikships/skydive-tts.git
cd skydive-tts
sh build.sh
open .build/TTS.app
```

`release.sh` signs, notarizes and zips the app. It reads `SIGN_IDENTITY` and `NOTARY_PROFILE` from the environment.

```
skydive-tts/
├── assets/          images for this page
├── build.sh         builds .build/TTS.app
├── Icon.png         app icon artwork
├── Icon.swift       renders the icon set
├── Info.plist       app metadata
├── LICENSE
├── Playback.swift   Core Audio playback
├── README.md
├── release.sh       signs, notarizes and zips
├── setup.sh         installs MLX Audio and a voice model
├── Setup.swift      first-launch screens
├── Speech.swift     message queue and Python worker
├── TTS.swift        window, panel and global shortcut
└── voice.py         MLX Audio worker
```

## Contributing

Issues and pull requests are welcome. Keep it small and fast.

<a href="https://github.com/nikships/skydive-tts/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=nikships/skydive-tts" alt="Contributors">
</a>

## License

The code is [MIT](LICENSE). The voice models have their own licenses, listed under [Voices](#voices).

This is an independent project, not affiliated with or endorsed by OpenAI. ChatGPT and Skydive are trademarks of OpenAI.

---

<div align="center">

If TTS earns a spot in your Dock, star the repo.

[![Star History Chart](https://api.star-history.com/svg?repos=nikships/skydive-tts&type=Date)](https://star-history.com/#nikships/skydive-tts&Date)

</div>
