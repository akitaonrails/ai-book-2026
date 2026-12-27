# Change playbook: structural changes without breaking the book

Learned from the February cut-off change (2026-10-13): the author moved the
book's start from January to February, which removed ten source posts. Three
chapters needed new scenes, about a dozen units needed small repairs, and the
damage that is easy to miss was elsewhere: callbacks in untouched chapters
("os cinco revisores de @sec-ch05"), hand-offs between chapters, timeline and
project appendices, figure labels, the afterword's examples, and every
translated unit. This is the procedure that keeps such a change safe.

## 1. Encode the decision as data first

Policy lives in `book/outline.yml`, where scripts can enforce it:

- `meta.source_from`: the earliest post date the book may use;
- `excluded`: posts left out, each with a `reason`; `borrowed_by: [unit]`
  lists units allowed to use a narrow part of an excluded post;
- chapter `sources`, `scene`, `arc`: the new plan for affected chapters.

`ruby scripts/outline_check.rb` must pass.

## 2. Map the impact before editing

```sh
ruby scripts/impact.rb posts-before 2026-02-01   # or: post <id> | unit <id> | term "<name>"
```

It lists, per post, the marked paragraphs (with word counts and lines) in
each unit, figures and chart scripts citing it, references noted as cited by
it, and lineage entries; per unit, the callbacks into it, its hand-offs, its
figures and the translation that will go stale. Sort the units into:

- **rebuild**: a scene or most of the chapter depends on the change (needs a
  new brief in the outline);
- **repair**: a few paragraphs, a hook, a callback;
- **derived**: appendices, generated pages, figures, translations.

## 3. Edit in parallel without overlapping files

One agent per group of units, each owning disjoint files; tell each agent
which neighbouring hooks and callbacks it must keep working, and to *report*
(not fix) breakage it finds in units it doesn't own. Rebuild agents start
from `docs/DRAFTING.md`; repair agents from `docs/INTEGRATION.md`.

## 4. Verify mechanically, then by reading

```sh
ruby scripts/inventory.rb && ruby scripts/drift.rb   # provenance in sync
rake check            # outline, lint, doctor (refs, citations, glossary,
                      # figures, provenance + cut-off, callback heuristic)
ruby scripts/impact.rb posts-before <date>           # must report 0 posts
rake build            # all formats, epubcheck, page audit, doctor --output
```

Checklist for structural changes (`docs/EDITORIAL-RULES.md` R12, R14, R16): update the "Como ler" routing, keep callbacks pointing at the unit that now owns the material, park instead of deleting when the reason isn't quality, and record the decision in `book/integration.yml`.

Then read `build/<lang>/seams.md` (every unit's closing paragraph next to the
next unit's opening) and the doctor's callback warnings: each warning is a
sentence that points at another chapter by names that chapter no longer
contains. Spelled-out numbers ("sessenta e nove") are a known false
positive.

## 5. Propagate to the other edition

```sh
ruby scripts/drift.rb --lang en --diff   # word-level PT diff since each translation
```

Re-sync only the changed paragraphs (docs/TRANSLATING.md, "Re-sync");
retranslate rebuilt units in full. `rake check build BOOK_LANG=en`.

## 6. Release

`rake release_check` (strict: placeholders and stale translations are
errors) for each language, CHANGELOG entry, `vX.Y.Z` tag.

## Tools and what they guarantee

| Tool | Guarantees |
|---|---|
| `scripts/outline_check.rb` | every AI post is placed or excluded with a reason; ids exist; `background_sources` (older posts cited for context, not counted as used) exist in the blog |
| `scripts/drift.rb [--lang] [--diff] [--unit ID]` | the book matches the blog; translations match the PT units (`--unit` limits the report and diffs to those units); an informational "Parked" section lists posts cited only by `book/parked/<topic>/` material that changed since `book/parked/<topic>/sources.yml` (`posts: [{post, sha256, commit}]`) or are untracked |
| `scripts/restamp.rb <post> \| --parked <topic> \| --translation <unit> \| --all-translations` | records that a unit was reviewed against a post's new hash (or, with `--parked`, writes the topic's `sources.yml`), or that an EN unit follows its PT unit's current hash (sets only `translated_from.sha256`) |
| `scripts/impact.rb` | the full blast radius of a change, before making it |
| `scripts/doctor.rb [--output] [--release]` | cross-references, citations, glossary keys (including early unmarked mentions and PT/EN glossary parity), figures and credits resolve; provenance consistent; cut-off and exclusions respected (`background_sources` exempt; any other source must be in the corpus); callbacks plausible (versioned names match by stem); apA timeline in date order; warnings for numbers that contradict `canonical_figures` (R6, patterns per key in the script) and for jargon in a chapter's first paragraph (R8); translation parity; no unresolved references in the built PDF |
| `scripts/lint_chapter.rb` | voice bans, paragraph length, raw URLs, unknown keys, provenance markers, naming rules (`naming_rules` in `book/continuity.yml`: GPT tiers, Z.ai, sprint); warnings for `generalization_watch` phrases (R3), name-dense sentences and bullet lists over 8 items outside appendices (R9) |
| `scripts/en_quote_punct.rb [--check]` | EN house style: periods and commas inside closing quotes (`rake check BOOK_LANG=en` runs it with `--check`) |
| `scripts/review.rb validate\|summary\|status` (`rake review DIR=...`) | copyedit findings files are well-formed, quotes exist in their units, items carry stable ids; after applying, which items are still unchanged (docs/COPYEDIT.md) |
| `scripts/page_audit.rb` | no split blocks, stranded headings, gaps, runts, oversized images, overfull lines, or TOC/bookmark page offsets (`TOC-OFFSET`, including main matter opening on folio 1) |
| `epubcheck` | valid EPUB |
| `scripts/style_report.rb` (`rake style`) | copyedit step 1: repeated passages, recurring phrases, overused words, term variants, PT comparatives, `signature_lines` outside their units (R10; `--strict` exits 1) (docs/COPYEDIT.md) |
| `scripts/balance_report.rb` (`rake balance`) | structural balance: words per unit and per source post, share of the narrative, overlap between units (build/<lang>/balance.md) |
| `test/` (`rake test`) | the tools themselves keep doing the above |
