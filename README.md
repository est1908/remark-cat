# RemarkCat

**Review the product, not the diff.**

RemarkCat is a product review tool for building with coding agents. Record your screen, talk through what needs fixing, and highlight it. Then hand your agent an editable brief with annotated screenshots, not a video it has to scrub through.

![Record, talk and highlight, hand off to your agent, then try the next build](docs/workflow.png)

Recordings stay on your device. Share a PDF or a ZIP with the prompt and selected screenshots, not the full video.

<details>
<summary>See RemarkCat in action</summary>

**Start recording, then mark a remark.**

<img src="docs/ready.png" width="660" alt="RemarkCat toolbar before recording">
<img src="docs/recording.png" width="660" alt="Recording controls with Start remark">
<img src="docs/recording-controls.png" width="660" alt="An open remark with screenshot and drawing controls">

**Highlight what needs fixing.**

<img src="docs/annotation.png" width="550" alt="Drawing a rectangle around a button on the recorded screen">

**Open a recent review, edit its remarks, and export.**

<img src="docs/recent.png" width="300" alt="Recent reviews with file sizes">
<img src="docs/editor.png" width="550" alt="Two editable remarks, with controls to remove a remark or screenshot">
<img src="docs/pdf.png" width="550" alt="An exported PDF with an annotated screenshot and a remark">

</details>

## Install

Install [Homebrew](https://brew.sh/) and the Xcode command-line tools (`xcode-select --install`). Then, from this repo:

```sh
bash scripts/setup.sh
```

Open **RemarkCat**. Setup downloads a speech model once (about 550 MiB). No account or API key required. To skip the model, add `--without-transcription`.

\* Requires macOS 15 or later.
