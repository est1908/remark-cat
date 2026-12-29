# Remark Cat

**Review the product, not the diff.**

Remark Cat is a product review tool for building with coding agents. Record your screen, talk through what needs fixing, and highlight it. Then hand your agent an editable brief with annotated screenshots, not a video it has to scrub through.

![Record, talk and highlight, hand off to your agent, then try the next build](docs/workflow.png)

Recordings stay on your device. Preview a review’s PDF or copy its local link. You can also open the PDF from Recent without sharing the full video.

To hand off a review, choose **PDF → Send Agent Message** in Recent. Set From and To in **RemarkCat → Settings** (⌘,), then edit the recipient, project, and message before clicking **Send**. Remark Cat hands the email and PDF to Apple Mail without opening a separate draft. The From address must be enabled in Mail; macOS may ask for permission to control Mail the first time. Settings also controls the first action in the PDF menu. Click the menu-bar cat to show or hide the recording controls.

<details>
<summary>See Remark Cat in action</summary>

**Start recording, then mark a remark.**

<img src="docs/ready.png" width="660" alt="Remark Cat toolbar before recording">
<img src="docs/recording.png" width="660" alt="Recording controls with Start remark">
<img src="docs/recording-controls.png" width="660" alt="An open remark with screenshot and drawing controls">

**Recent reviews.**

<img src="docs/recent.png" width="300" alt="Recent reviews with file sizes">

</details>

## Install

Install [Homebrew](https://brew.sh/) and the Xcode command-line tools (`xcode-select --install`). Then, from this repo:

```sh
bash scripts/setup.sh
```

Open the installed app. Setup downloads a speech model once (about 550 MiB). No account or API key required. To skip the model, add `--without-transcription`.

\* Requires macOS 15 or later.

[Changelog](docs/CHANGELOG.md)
