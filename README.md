# RemarkCat

**Turn screen recordings into feedback your coding agent can act on.** Record your screen, talk through what needs fixing, and mark the moments that matter. RemarkCat turns those remarks into an editable brief with screenshots you can hand to a coding agent.

![Record your screen and talk, review the remarks with screenshots, then hand the brief to an agent](docs/workflow.png)

Recordings stay on your device. Share a PDF or a ZIP with the brief and selected screenshots, not the full video.

<img src="docs/recording-controls.png" width="660" alt="RemarkCat recording controls before and during a remark, with screenshot and drawing tools">

## Install

Install [Homebrew](https://brew.sh/) and the Xcode command-line tools (`xcode-select --install`). Then, from this repo:

```sh
bash scripts/setup.sh
```

Open **RemarkCat**. Setup downloads a speech model once (about 550 MiB). No account or API key required. To skip the model, add `--without-transcription`.

\* Requires macOS 15 or later.
