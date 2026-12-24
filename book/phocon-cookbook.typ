#import "lib.typ": *

#let book-title = "The Phocon Cookbook"
#let book-subtitle = "Build an Android-to-Linux Wi-Fi Gamepad by Hand"

#set document(title: book-title, author: "Phocon project")
#set text(font: "Libertinus Serif", size: 10.5pt, lang: "en")
#set par(justify: true, leading: 0.62em, spacing: 0.95em)
#show raw: set text(font: "DejaVu Sans Mono", size: 8.2pt)
// Block code is smaller: 7.5pt fits 92 characters (build.py's MAX_LINE) without wrapping.
#show raw.where(block: true): set text(size: 7.5pt)
#show raw.where(block: false): box.with(fill: code-bg, inset: (x: 2pt), outset: (y: 2pt), radius: 2pt)

// Terminal commands: dark blocks, visually distinct from source listings.
#show raw.where(block: true, lang: "sh"): it => block(
  width: 100%, fill: term-bg, inset: 8pt, radius: 3pt, breakable: true,
  for line in it.text.split("\n") {
    let color = if line.trim().starts-with("#") { rgb("#9fb3c8") } else { term-fg }
    text(fill: color, font: "DejaVu Sans Mono", size: 8.2pt, line)
    linebreak()
  },
)
// Program output: plain bordered block, no highlighting.
#show raw.where(block: true, lang: "output"): it => block(
  width: 100%, inset: 8pt, radius: 3pt, stroke: 0.6pt + code-border, breakable: true, it,
)

#show link: it => text(fill: accent.darken(10%), it)
#set table(stroke: 0.5pt + code-border, inset: 5pt)
#show table: set par(justify: false)
// Long identifiers in table cells may break after "_" or "." (zero-width space).
#show table: it => {
  show raw.where(block: false): r => {
    let plain = not (r.text.contains("_") or r.text.contains("."))
    if plain or r.text.contains("\u{200B}") { r } else {
      raw(r.text.replace("_", "_\u{200B}").replace(".", ".\u{200B}"), lang: r.lang)
    }
  }
  it
}
#show table.cell.where(y: 0): set text(weight: "bold")

#set heading(numbering: "1.1", supplement: [Chapter])
#show heading: set text(fill: accent.darken(25%))
#show heading.where(level: 1): it => {
  pagebreak(weak: true)
  v(12%)
  if it.numbering != none {
    text(size: 12pt, fill: muted, tracking: 1.5pt)[CHAPTER #counter(heading).display("1")]
    v(2pt)
  }
  text(size: 22pt, weight: "bold", it.body)
  v(14pt)
}
#show heading.where(level: 2): set text(size: 13pt)
#show heading.where(level: 3): set text(size: 11pt)

// ------------------------------------------------------------------ cover
#page(margin: 0pt, fill: term-bg)[
  #set text(fill: white)
  #v(28%)
  #pad(x: 15%)[
    #text(size: 12pt, fill: accent.lighten(40%), tracking: 3pt)[PHOCON]
    #v(4pt)
    #text(size: 34pt, weight: "bold")[#book-title]
    #v(8pt)
    #text(size: 15pt, fill: rgb("#b8c2cc"))[#book-subtitle]
    #v(26pt)
    #line(length: 40%, stroke: 2pt + accent.lighten(20%))
    #v(16pt)
    #text(size: 10.5pt, fill: rgb("#b8c2cc"))[
      Python · asyncio · WebSockets · Linux evdev & uinput · Flutter & Dart
    ]
  ]
]

// ------------------------------------------------------------------ front matter
#set page(paper: "a4", margin: (x: 2.3cm, top: 2.6cm, bottom: 2.4cm), numbering: "i")
#counter(page).update(1)

#heading(numbering: none, outlined: false)[Contents]
#context {
  let parts = query(<part-marker>)
  let chapters = query(heading.where(level: 1, outlined: true))
  let entries = (
    parts.map(p => (loc: p.location(), kind: "part", value: p.value))
      + chapters.map(h => (loc: h.location(), kind: "chapter", value: h))
  ).sorted(key: e => (e.loc.page(), e.loc.position().y))
  for e in entries {
    let page-label = numbering(e.loc.page-numbering(), ..counter(page).at(e.loc))
    if e.kind == "part" {
      v(8pt)
      link(e.loc, text(weight: "bold", fill: accent.darken(20%))[Part #e.value.part — #e.value.title])
      linebreak()
    } else {
      let hd = e.value
      let num = if hd.numbering != none { numbering("1", ..counter(heading).at(e.loc)) + "  " } else { "" }
      link(e.loc, box(width: 100%)[#h(1em)#num#hd.body #box(width: 1fr, repeat[. ]) #page-label])
      linebreak()
    }
  }
}

#include "chapters/00-preface.typ"

// ------------------------------------------------------------------ main matter
#set page(
  numbering: "1",
  header: context {
    let here-page = here().page()
    let starts = query(heading.where(level: 1)).filter(h => h.location().page() == here-page)
    let parts = query(<part-marker>).filter(m => m.location().page() == here-page)
    if starts.len() == 0 and parts.len() == 0 {
      let before = query(heading.where(level: 1).before(here()))
      if before.len() > 0 {
        set text(size: 8.5pt, fill: muted)
        let hd = before.last()
        [#book-title #h(1fr) #if hd.numbering != none [Chapter #counter(heading).at(hd.location()).first() · ] #hd.body]
        v(-6pt)
        line(length: 100%, stroke: 0.4pt + code-border)
      }
    }
  },
)
#counter(page).update(1)

#part[Understand the System]
#include "chapters/01-overview.typ"
#include "chapters/02-linux-input.typ"
#include "chapters/03-uinput.typ"
#include "chapters/04-gamepad-vs-keyboard.typ"
#include "chapters/05-networking.typ"
#include "chapters/06-protocol.typ"
#include "chapters/07-touch-to-event.typ"

#part[Build the Linux Receiver]
#include "chapters/10-environment.typ"
#include "chapters/11-websocket-server.typ"
#include "chapters/12-virtual-gamepad.typ"
#include "chapters/13-validation.typ"
#include "chapters/14-server-gamepad.typ"
#include "chapters/15-reliability.typ"
#include "chapters/16-receiver-testing.typ"

#part[Build the Android App]
#include "chapters/20-flutter-setup.typ"
#include "chapters/21-flutter-app.typ"
#include "chapters/22-websocket-client.typ"
#include "chapters/23-first-button.typ"
#include "chapters/24-full-controller.typ"
#include "chapters/25-app-reliability.typ"

#part[Integrate and Test]
#include "chapters/30-end-to-end.typ"
#include "chapters/31-latency.typ"
#include "chapters/32-recovery.typ"
#include "chapters/33-security.typ"
#include "chapters/34-acceptance.typ"

#part[Understand and Maintain the Project]
#include "chapters/40-structure.typ"
#include "chapters/41-decisions.typ"
#include "chapters/42-debugging.typ"
#include "chapters/43-limits.typ"

#part[Extend the Controller]
#include "chapters/60-start-select.typ"
#include "chapters/61-analog-sticks.typ"
#include "chapters/62-pairing.typ"
#include "chapters/63-the-shell.typ"
#include "chapters/64-shoulders.typ"
#include "chapters/65-an-icon.typ"
#include "chapters/66-two-players.typ"
#include "chapters/67-a-code-to-scan.typ"
#include "chapters/68-rearranging.typ"
#include "chapters/69-layouts-with-names.typ"

#part[Reference]
#include "chapters/50-glossary.typ"
#include "chapters/51-references.typ"
