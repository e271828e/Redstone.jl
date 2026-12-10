# The inspector's page inside the docs build, probed, 2026-12-10

The tutorial's second review pass brought the inspector forward to chapter
1. On the way three ways of putting a chapter's diagram on its page were
weighed. The user took the hosted image and link, R41 of
`../../increments/roadmap_tutorial.md`. This report keeps what a spike
found about the way that was rejected, the inspector's page copied into the
docs site, in case a frame or a link to such a copy returns.

Pinned: Redstone at `d53fb02d`. RedstoneInspector v0.1.6, whose bundle
has the SHA-256 `ca9b0074…965be` that its `Artifacts.toml` records. Julia
1.13.4, Documenter 1.20.0, LiveServer 1.6.0, Google Chrome 159 and
Playwright 1.64.1 with its own Chromium, on one macOS machine. Nothing ran
on GitHub. The spike lived in a scratch folder and touched neither repo.

## Summary

- The inspector's released page works when it is copied into a static site
  and opens a descriptor that the site wrote. It works in a tab of its own
  and inside a frame.
- One plain command of headless Chrome draws the page to an image, in
  1.6 s, with no server and no Node.
- Documenter refuses a relative link that carries a query string, so a
  page cannot link `../inspector/?example=aircraft` in Markdown.
- The Introduction's install lines work in a fresh environment, with the
  inspector's line added.
- The way was rejected for what it ties together, not for a defect: a
  pinned bundle, a JSON writer and Chrome in the docs build, and two repos
  that pin each other.

## 1. The three ways

| Way | The docs build needs | Freshness of the diagram |
|---|---|---|
| The inspector hosts each model and its image, and the page cites both | nothing | lags until the inspector's next pin bump |
| The docs build writes each descriptor, and the hosted page reads it | a JSON writer | the published file's, never the local build's |
| The docs build copies the inspector's page and writes each descriptor beside it | the pinned bundle, a JSON writer, and Chrome for an image | the build's own |

The second way needs the hosted page to load a file by address. The
inspector refused that on 2026-11-30, so that a link cannot show another
site's file under the page's name
(`RedstoneInspector.jl/design/workspace.md` answer 10). The hosted page and
the core's docs share the origin `https://e271828e.github.io`, so a
parameter naming a file under the docs' folder would keep that rule. It
was not pursued: a page built locally would still show the published file.

## 2. The spike

A static folder held three things:

- `inspector/`, the v0.1.6 bundle unpacked, 520 kB as a tarball and 1.7 MB
  of JavaScript unpacked;
- `inspector/examples/aircraft.json`, the bare `Longitudinal` deployed at
  `Δt_frame = 1//100`, written by `write.jl`;
- `tutorial/aircraft/index.html`, a stand-in page 800 px wide with a frame
  and a link, kept here as `page.html`.

`python3 -m http.server` served it, and LiveServer served it a second time,
as the review pass's watcher does. `probe.cjs` drove both with Playwright.

## 3. Findings

### 3.1 The descriptor

`JSON.json(io, descriptor(deployment))` writes the file, 3625 bytes. The
inspector's own writer is the same call with `pretty = 2`. The docs
environment holds no JSON package, and the test project does. The v0.1.6
page read the tip's file with no refusal. Both sides are at format 4.0.

### 3.2 The page beside a static site

The page answers `?example=aircraft` by fetching `examples/aircraft.json`
beside itself, as on its hosted copy, with no change. On the plain server
its request for `/ws` gets a 404, the page takes its hosted mode, and the
console shows one error. On LiveServer the socket connects, since
LiveServer accepts any socket, and the status bar reads "connected,
waiting for inspect". Nothing else changed there, and a reload on save
brought the page back intact. The page was not opened from disk in an
ordinary browser, which normally blocks that fetch; 3.4's flag lifts the
block in headless Chrome.

### 3.3 The page in a frame

- It loads and draws. After a click inside the frame, `c` set the rate
  colors, `?` opened the help and Escape came back. No key reached the
  outer page.
- At 800 px the default layout is unusable. The tree keeps 280 px and the
  detail pane 360, which leaves the diagram 160. With both panes collapsed
  it reads well.
- The collapsed state is a stored preference, under the key
  `redstone-inspector/prefs`, per origin. A first-time reader gets the
  cramped view, so a frame needs a way to start collapsed, which the page
  does not have. On GitHub the docs and the hosted inspector share an
  origin and would share the preference.
- The frame's moves enter the tab's history. The outer page's history went
  from 2 entries to 3 when the help opened.

### 3.4 An image from headless Chrome

```sh
chrome --headless=new --window-size=1280,720 --virtual-time-budget=5000 \
       --allow-file-access-from-files --hide-scrollbars \
       --screenshot=aircraft.png "file://…/inspector/index.html?example=aircraft"
```

It took 1.6 s and wrote 67 729 bytes. The flag
`--allow-file-access-from-files` lets the page fetch its descriptor from
disk. The same command over HTTP gave the same bytes. At 1280 px the
default layout reads well, with the tree, the diagram and the detail pane.
The command presses no key. The address can open a level, as in
`#level=cascade`, and cannot set the color mode, which is a stored
preference.

GitHub's `ubuntu-24.04` image lists Google Chrome 158 and Chromium. Its
page announced that `ubuntu-latest` moves to 26.04 in November 2026, and
that image's list was not read.

### 3.5 Documenter and the link

Read in Documenter's source, not run. `local_links!` in
`cross_references.jl` splits a relative link at `#` alone. A query string
stays in the path, the path names no file, and the link is an error, which
fails the whole-site build. A link to a file that exists in the build is
rewritten from the page's own address, so it is right with and without
pretty URLs. A small page per chapter that forwards to
`./?example=<name>` would therefore serve as the link's target. Raw HTML
gets no such rewrite, and `make.jl` uses pretty URLs on CI alone, so a
hand-written relative address is wrong in one of the two builds.

### 3.6 The installs

- A fresh environment took the Introduction's lines for the core and the
  examples, and one more for the inspector at its `release` branch. The
  core it got has the tree of `d53fb02d`. The inspector is v0.1.6, its
  bundle arrived as an artifact, and `write_descriptor` wrote the
  aircraft's deployment. `inspect` was not called.
- Julia under `--project=docs` in the checkout, with the inspector found
  in a second environment on the load path, loaded the core from the
  checkout and the inspector from its installed copy, and the two worked
  together.
- Not tested: the inspector added alone to an environment that holds no
  Redstone.

## 4. Why the copied page was not taken

Each cost followed from the one before it:

1. The docs build would pin an inspector release, add a JSON package and
   need Chrome.
2. A core commit that moves the format's major would leave the pinned
   page refusing the new files. The build would have to fail on the
   mismatch, or publish an image of a refusal.
3. The docs build on master would then stay red from the core's format
   commit until the inspector released a bundle and the core pinned it.
4. The inspector pins the core, so the two repos would pin each other, and
   the core could not be tagged while its docs were red.

The hosted way has none of these. Its price is that a hosted model can lag
a chapter until the inspector's next pin bump, which the release rule in
`RedstoneInspector.jl/CONTRIBUTING.md`, "The pin", bounds.

## 5. What a frame or a link would need, if one returns

- For a frame, a parameter in the inspector that starts the page with its
  side panes collapsed and writes no preference.
- For a link, the forwarding page of 3.5.
- For either, a Vimium exclusion for the docs' copy beside the two the
  help page names, and a check of the format's major in the build.
- For an image that shows rate colors or a selection, a parameter in the
  inspector, or a driver in place of the plain command.

## 6. Files

- `write.jl` writes the descriptor. Run it as
  `julia --project=docs write.jl <repo root> <output file>`.
- `probe.cjs` loads the stand-in page, checks the keyboard, collapses the
  panes and saves screenshots. Run it with `NODE_PATH` set to the
  inspector's `frontend/node_modules`, as
  `node probe.cjs <server address> <label> <output folder> [file to touch]`.
- `page.html` is the stand-in page, served as `tutorial/aircraft/index.html`
  beside `inspector/`.

The screenshots were not kept.
