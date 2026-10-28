// Shared styles and helpers for the Phocon Cookbook.

#let accent = rgb("#0f766e")
#let muted = rgb("#5b6470")
#let code-bg = rgb("#f5f7f9")
#let code-border = rgb("#d5dbe1")
#let term-bg = rgb("#1e2329")
#let term-fg = rgb("#e6e6e6")

// ---------------------------------------------------------------- listings
// Source listings are exported by build.py from git into _listings/<rev>/,
// so every listing is the real file at a real commit (a milestone tag or HEAD).

#let lang-for(path) = {
  let ext = path.split(".").last()
  (
    "py": "python",
    "dart": "dart",
    "yaml": "yaml",
    "toml": "toml",
    "txt": "text",
    "rules": "text",
    "c": "c",
    "xml": "xml",
    "json": "json",
    "md": "markdown",
  ).at(ext, default: "text")
}

// src("m1", "receiver/phocon_receiver/server.py")
// Optional `lines: (from, to)` shows only that range (1-based, inclusive),
// keeping the original line numbers so walkthroughs can refer to them.
#let src(rev, path, lines: none, title: none) = {
  let text-content = read("_listings/" + rev + "/" + path)
  let all = text-content.trim("\n", at: end).split("\n")
  let (first, last) = if lines == none { (1, all.len()) } else { lines }
  let shown = all.slice(first - 1, last).join("\n")
  let label-text = if title != none { title } else { path }
  let rev-text = if rev == "HEAD" { "final" } else { "tag " + rev }
  let range-text = if lines == none { "" } else { " · lines " + str(first) + "–" + str(last) }
  block(width: 100%, breakable: true, stroke: 0.6pt + code-border, radius: 3pt, clip: true, {
    block(width: 100%, fill: accent.lighten(85%), inset: (x: 8pt, y: 5pt), below: 0pt, sticky: true,
      text(size: 8pt, font: "DejaVu Sans Mono", fill: accent.darken(30%))[
        #strong(label-text) #h(1fr) #text(fill: muted)[#rev-text#range-text]
      ])
    block(width: 100%, fill: code-bg, inset: (x: 8pt, y: 6pt), above: 0pt, {
      show raw.line: it => {
        box(width: 2.2em, align(right, text(fill: muted.lighten(30%), str(it.number + first - 1))))
        h(0.8em)
        it.body
      }
      raw(shown, block: true, lang: lang-for(path))
    })
  })
}

// ---------------------------------------------------------------- callouts
#let callout(title, color, body) = block(
  width: 100%, inset: 9pt, radius: 3pt, breakable: true,
  fill: color.lighten(90%), stroke: (left: 3pt + color),
  [#text(weight: "bold", fill: color.darken(20%), title) \ #body],
)
#let note(body) = callout("Note", rgb("#2563eb"), body)
#let warn(body) = callout("Warning", rgb("#c2410c"), body)
#let tip(body) = callout("Why it matters", accent, body)

// ---------------------------------------------------------------- diagrams
#let node(body, fill: accent.lighten(88%), stroke: accent) = box(
  inset: (x: 7pt, y: 6pt), radius: 4pt, fill: fill, stroke: 0.8pt + stroke,
  align(center, text(size: 8.5pt, body)),
)
#let arrow(label: none) = box(width: auto, align(center + horizon, stack(
  dir: ttb, spacing: 2pt,
  if label != none { text(size: 7pt, fill: muted, label) },
  text(size: 13pt, fill: muted, sym.arrow.r),
)))
// A left-to-right chain of nodes: flow(node[A], node[B], ...), optional labels.
#let flow(..items, labels: ()) = {
  let nodes = items.pos()
  let cells = ()
  for (i, n) in nodes.enumerate() {
    cells.push(n)
    if i < nodes.len() - 1 { cells.push(arrow(label: labels.at(i, default: none))) }
  }
  align(center, grid(columns: cells.len(), align: horizon, column-gutter: 3pt, ..cells))
}

// ---------------------------------------------------------------- structure
#let part-counter = counter("part")
#let part(title) = {
  pagebreak(weak: true, to: "odd")
  part-counter.step()
  context {
    let n = numbering("I", part-counter.get().first())
    v(30%)
    align(center)[
      #text(size: 13pt, fill: muted, tracking: 2pt)[PART #n]
      #v(6pt)
      #text(size: 26pt, weight: "bold", fill: accent.darken(20%), title)
      #v(6pt)
      #line(length: 30%, stroke: 1pt + accent)
    ]
    // Outline entry without stepping the chapter counter.
    [#metadata((part: n, title: title)) <part-marker>]
  }
  pagebreak()
}

// The ten-step chapter format used by every implementation chapter.
#let step(title) = heading(level: 2, title)

// Diagram figure: numbered "Figure n", not "Listing n".
#let diagram(body, caption: none) = figure(body, kind: "diagram", supplement: [Figure], caption: caption)
