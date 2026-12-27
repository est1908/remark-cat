# RemarkCat

**Review the product, not the diff.**

RemarkCat is a product review tool for building with coding agents. Record your screen, talk through what needs fixing, and highlight it. Then hand your agent an editable brief with annotated screenshots, not a video it has to scrub through.

![Record, talk and highlight, then hand the brief to your agent](docs/workflow.png)

**Try the build → Record, talk & highlight → Hand off to your agent → Repeat ↻**

When an agent writes the code, try the thing it built. See what feels off, show it exactly where, and test the next version. That's the loop.

<img src="docs/recording-controls.png" width="660" alt="RemarkCat toolbar while recording a remark, with screenshot and drawing controls">

Your recordings stay on your device. Share the brief as a PDF or as a ZIP with a prompt and selected screenshots.

## Install

Install [Homebrew](https://brew.sh/) and the Xcode command-line tools (`xcode-select --install`). Then, from this repo:

```sh
bash scripts/setup.sh
```

Open **RemarkCat**. Setup downloads a speech model once (about 550 MiB). No account or API key required. To skip the model, add `--without-transcription`.

\* Requires macOS 15 or later.
