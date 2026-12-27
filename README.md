# RemarkCat

**A Mac screen recorder for product feedback.** Record your screen, talk through what needs fixing, and mark the moments that matter. RemarkCat turns those remarks into an editable brief with screenshots you can hand to a coding agent.

Recordings stay on your Mac. Share a PDF or a ZIP with the brief and selected screenshots, not the full video.

## Install

On macOS 15 or later, install [Homebrew](https://brew.sh/) and the Xcode command-line tools (`xcode-select --install`). Then, from this repo:

```sh
bash scripts/setup.sh
```

Open **RemarkCat** from Spotlight. Setup downloads a speech model once (about 550 MiB). No account or API key required. To skip the model, add `--without-transcription`.
