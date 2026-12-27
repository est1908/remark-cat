# 🐾 RemarkCat

**Record your screen. Talk through what needs fixing. Hand an AI agent the brief, not a video to scrub through.**

RemarkCat is a local-first macOS screen recorder for product feedback, design review, and QA. The cat lives in your menu bar. It walks while you record.

![RemarkCat’s native macOS review editor with two example remarks, annotated screenshots, and PDF and prompt exports](docs/review-editor.png)

*The review editor, shown with a fictional checkout review.*

## How it works

1. **Record.** Open the cat and click **Start recording**. When you find something worth calling out, use **Start remark** and **End remark**. Only that part of your narration goes into the remark.
2. **Show it.** Each remark gets a start and end frame. Add another with **Screenshot**, or use the pencil to draw on a frozen frame.
3. **Hand it off.** Edit the text, choose what to include, and export a **PDF** or a **ZIP with `PROMPT.md` and screenshots**. Give the ZIP to your coding agent.

Your recordings stay on your Mac. Nothing is uploaded automatically, and the prompt ZIP leaves out the raw recording.

## Build and run

Requires **macOS 15+**, **Xcode command-line tools**, and [Homebrew](https://brew.sh/) for local transcription.

```sh
bash setup.sh
open "$HOME/Applications/RemarkCat.app"
```

Quit any running copy before installing. Launch the app normally rather than running its executable from a terminal multiplexer; macOS needs to attribute microphone and screen permissions to RemarkCat. With one screen and permission already in place, it can record immediately. Otherwise macOS asks which screen to share.

Setup installs [whisper.cpp](https://github.com/ggml-org/whisper.cpp) and downloads the multilingual **Whisper Large v3 Turbo** model once (about 550 MiB). After that, transcription runs offline. No MacWhisper app or API key needed.

Run `bash setup.sh --without-transcription` if you only want to record, edit notes manually, and export. Add transcription later with `bash setup-transcription.sh`. Local reviews live in `~/Movies/RemarkCat`. If you upgraded from Product Reviewer, your existing `~/Movies/Product Reviewer` folder stays in use.

**Developing?** Run `bash tests/smoke.sh` to check remark boundaries and export using synthetic speech, without screen or microphone capture.
