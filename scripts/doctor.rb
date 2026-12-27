#!/usr/bin/env ruby
# frozen_string_literal: true

# Book integrity check. Run after any change, before building or releasing.
# Born from the February cut-off rewrite, where removing source material broke
# callbacks in chapters nobody touched ("os cinco revisores de @sec-ch05").
#
# Source checks (fast, no build needed):
#   ids        every @sec-/@fig- reference resolves to an id defined in the edition
#   citations  every [@key] exists in the bibliography; uncited entries (warning)
#   glossary   every {.gls} key exists; defined-but-unused keys (warning);
#              glossary term appearing unmarked in prose before its first {.gls}
#              link (warning); non-PT glossary keys match PT (error)
#   figures    every image exists, has a credits record, isn't a placeholder
#   provenance markers and front-matter sources agree; no source predates the
#              cut-off (outline meta.source_from) or is in outline `excluded`;
#              posts in outline `background_sources` are exempt from both, any
#              other post missing from the inventory corpus is an error
#   callbacks  heuristic: a sentence that points at another unit (@sec-x) and
#              names something (quoted phrase, Capitalised Name, number) must
#              find at least one of those names in the target unit (warning)
#   timeline   apA: within each month section entries are in order; loose labels
#              span days (Começo/Early 1-10, Meados/Mid 11-20, Fim/Late 21-31) (warning)
#   parity     (non-PT editions) same src-marker sequence and the same
#              ids/citations/figures as the PT unit; translated_from is current
# Output checks (--output, after `rake build`):
#   the render log (build/logs/render-<lang>.log) has no unresolved cross-references, unknown glossary keys
#   or missing citations; the PDF text has no "??" / "key?" artefacts
#   figures    (warning) R6, docs/EDITORIAL-RULES.md: a number stated next to a
#              keyword of a `canonical_figures` key (book/continuity.yml) that is
#              not among the numbers of that key's registered values. Heuristic:
#              FIGURE_PATTERNS below holds, per key, a regex per language that
#              captures the number(s) plus an optional range filter; a key with
#              no entry is not checked. Extend by adding a key there.
#   opening    (warning) R8: a chapter (ch*) whose first prose paragraph has inline
#              code or three or more glossary marks, i.e. jargon before orientation
# Scans read only the units listed in book/outline.yml, so book/<lang>/_staging
# and book/parked are never looked at.
# Also writes build/<lang>/seams.md: each unit's last paragraph next to the
# next unit's first, for a quick human or agent review of the hand-offs.
#
# Usage: scripts/doctor.rb [--lang pt] [--output] [--release]
# Exit 1 on errors. --release turns placeholder figures and stale
# translations into errors.

require "yaml"
require "date"
require "digest"
require "optparse"

opts = { lang: "pt", output: false, release: false }
OptionParser.new do |o|
  o.on("--lang LANG") { opts[:lang] = _1 }
  o.on("--output") { opts[:output] = true }
  o.on("--release") { opts[:release] = true }
end.parse!

ROOT = File.expand_path("..", __dir__)
LANG = opts[:lang]
DIR = File.join(ROOT, "book", LANG)
GENERATED = %w[glossario bibliografia fontes creditos].freeze
outline = YAML.load_file(File.join(ROOT, "book", "outline.yml"))
errors = []
warnings = []
err = ->(where, msg) { errors << "#{where}: #{msg}" }
warn_ = ->(where, msg) { warnings << "#{where}: #{msg}" }

def split_fm(text)
  return [{}, text] unless text.start_with?("---")

  _, fm, body = text.split(/^---[ \t]*$/, 3)
  [YAML.safe_load(fm, permitted_classes: [Date, Time]) || {}, body.to_s]
end

def fold(s)
  s.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase
end

# Units in reading order, from the outline.
order = outline["front"].map { _1["id"] } +
        outline["parts"].flat_map { |p| p["chapters"] ? p["chapters"].map { _1["id"] } : [p["id"]] } +
        outline["back"].reject { _1["kind"] == "generated" }.map { _1["id"] }
file_of = ->(id, lang = LANG) { File.join(ROOT, "book", lang, id == "prefacio" ? "index.md" : "#{id}.md") }
units = order.select { File.exist?(file_of.(_1)) }.to_h do |id|
  fm, body = split_fm(File.read(file_of.(id)))
  [id, { fm: fm, body: body, text: body.gsub(/<!--.*?-->/m, "") }]
end
order.reject { File.exist?(file_of.(_1)) }.each { err.("outline", "unit #{_1} has no file book/#{LANG}/") }

# ---- ids --------------------------------------------------------------------
defined = units.flat_map { |_, u| u[:body].scan(/\{#((?:sec|fig|tbl)-[\w-]+)/).flatten }
defined += GENERATED.map { "sec-#{_1}" } + %w[sec-como-ler-anuncio]
defined += units.flat_map { |_, u| u[:body].scan(/\{#(sec-[\w-]+)/).flatten }
units.each do |id, u|
  u[:text].scan(/(?<![\w.\/])@((?:sec|fig|tbl)-[\w-]*\w)/).flatten.uniq.each do |ref|
    err.("#{id}", "@#{ref} doesn't resolve") unless defined.include?(ref)
  end
end

# ---- citations --------------------------------------------------------------
refs = Array((YAML.load_file(File.join(ROOT, "book", "back", "references.yaml")) || {})["references"]).map { _1["id"] }
cited = units.flat_map { |_, u| u[:text].scan(/(?<![\w.\/])@([\w:.-]*\w)/).flatten }.reject { _1.start_with?("sec-", "fig-", "tbl-") }.uniq
(cited - refs).each { err.("citations", "@#{_1} not in book/back/references.yaml (run scripts/merge_refs.rb)") }
if LANG == "pt"
  (refs - cited).each { warn_.("citations", "#{_1} is in the bibliography but no unit cites it") }
end

# ---- glossary ---------------------------------------------------------------
GLS_SPAN_RE = /\[([^\]]+)\]\{\.gls(?:\s+key=([\w-]+))?\}/
# Polysemous ordinary words that legitimately appear in non-technical senses
# before their technical definition (e.g. "contexto" of a blog post, "perda"
# of detail, "recall binário", model "snapshot", "at its root", "assembly line",
# "hooks your chat apps", refusal-knob "calibration").
GLOSSARY_SKIP_EARLY = {
  "pt" => %w[contexto perda binario snapshot],
  "en" => %w[contexto perda binario snapshot root assembly hook calibracao],
}.freeze
gfile = File.join(ROOT, "book", "back", "glossary-#{LANG}.yml")
glossary = File.exist?(gfile) ? (YAML.load_file(gfile) || {}) : {}
gkeys = glossary.keys
err.("glossary", "#{gfile.delete_prefix(ROOT + '/')} missing") if gkeys.empty?
first_gls = {}
units.each_with_index do |(id, u), ui|
  u[:text].scan(GLS_SPAN_RE) do |t, k|
    key = k || t.downcase
    first_gls[key] ||= [ui, id, Regexp.last_match.begin(0)]
  end
end
used = first_gls.keys
(used - gkeys).each { err.("glossary", "key #{_1} used but not defined") }
(gkeys - used).each { warn_.("glossary", "key #{_1} defined but never used") }

# Flag glossary terms used unmarked in prose before their first {.gls} link.
term_pattern = lambda do |term|
  variants = [term]
  if term.end_with?("ão")
    variants << term.sub(/ão\z/, "ões")
  elsif term.match?(/[^aeiou]y\z/i)
    variants << term.sub(/y\z/i, "ies")
  elsif term.match?(/(?:[rzsx]|ch|sh)\z/i)
    variants << "#{term}es"
  else
    variants << "#{term}s"
  end
  /(?<![\p{L}\d-])(?:#{variants.uniq.map { Regexp.escape(_1) }.join('|')})(?![\p{L}\d-])/i
end
strip_nonprose = lambda do |text|
  text.gsub(/^```.*?^```/m, "")
      .lines.reject { _1.lstrip.start_with?("#", "![") }.join
      .gsub(GLS_SPAN_RE, "")
      .gsub(/\[@[^\]]+\]/, "")
      .gsub(/`[^`]+`/, "")
      .gsub(/"[^"\n]*"/, "")
end
unit_list = units.to_a
skip_early = GLOSSARY_SKIP_EARLY.fetch(LANG, GLOSSARY_SKIP_EARLY["pt"])
first_gls.each do |key, (fg_idx, fg_unit, fg_pos)|
  next if skip_early.include?(key) || !glossary.key?(key)

  term = glossary[key]["term"].to_s
  next if term.empty?

  pat = term_pattern.(term)
  unit_list[0..fg_idx].each_with_index do |(id, u), ui|
    if ui == fg_idx
      para_start = u[:text].rindex("\n\n", fg_pos)
      next unless para_start

      slice = u[:text][0, para_start]
    else
      slice = u[:text]
    end
    if strip_nonprose.(slice).match?(pat)
      warn_.("glossary", "key #{key} (#{term}) appears unmarked in #{id} before first {.gls} in #{fg_unit}")
      break
    end
  end
end

# ---- figures ----------------------------------------------------------------
credits = Dir[File.join(ROOT, "assets", "credits", "*.yml")].to_h { r = YAML.load_file(_1, permitted_classes: [Date, Time]); [r["file"], r] }
placeholders = File.exist?(f = File.join(ROOT, "assets", "figures", ".placeholders")) ? File.readlines(f, chomp: true) : []
units.each do |id, u|
  u[:text].scan(%r{\]\((assets/[^)\s]+)\)}).flatten.each do |path|
    err.(id, "image #{path} missing") unless File.exist?(File.join(ROOT, path))
    canonical = path.sub(%r{figures/[a-z]{2}/}, "figures/")
    err.(id, "image #{path} has no assets/credits record") unless credits.key?(path) || credits.key?(canonical)
    if placeholders.include?(File.basename(path))
      (opts[:release] ? err : warn_).(id, "image #{path} is still a placeholder")
    end
  end
end

# ---- provenance and cut-off -------------------------------------------------
cutoff = outline.dig("meta", "source_from") && Date.parse(outline.dig("meta", "source_from").to_s)
excluded = Array(outline["excluded"]).to_h { ["2026/#{_1['post']}", Array(_1["borrowed_by"])] }
background = Array(outline["background_sources"]).map { _1["post"] }
corpus = (YAML.load_file(File.join(ROOT, "inventory", "posts.yml"))["posts"] rescue []).reject { _1["background"] }.map { _1["id"] }
units.each do |id, u|
  sources = Array(u[:fm]["sources"]).map { _1["post"] }
  markers = u[:body].scan(%r{<!-- src: (\d{4}/\d\d/\d\d/[^ ]+) -->}).flatten.uniq
  (markers - sources).each { err.(id, "src marker #{_1} not listed in front-matter sources") }
  (sources - markers).each { warn_.(id, "source #{_1} listed but no paragraph is marked with it") }
  (sources | markers).each do |post|
    next if background.include?(post)

    err.(id, "#{post} is neither in the corpus nor in outline `background_sources`") if !corpus.empty? && !corpus.include?(post)
    date = Date.parse(post[0, 10].tr("/", "-")) rescue nil
    err.(id, "#{post} predates the cut-off #{cutoff}") if cutoff && date && date < cutoff
    err.(id, "#{post} is in outline `excluded`") if excluded.key?(post) && !excluded[post].include?(id)
  end
end

# ---- callbacks (heuristic) --------------------------------------------------
# A sentence pointing at other units (@sec-x) usually names what it points
# at: a quoted phrase, a proper name, a number. If none of those occur in
# any of the target units, the callback probably points at removed material.
STOP = %w[Parte Part Capítulo Chapter Apêndice Appendix Interlúdio Interlude II III IV VI].freeze
names_in = lambda do |sentence|
  # A leading bold label ("**Março.** Compro...") ends a "sentence": the next
  # word is capitalised by grammar, not because it's a name. Glossary spans
  # keep their text.
  plain = sentence.sub(/\A\s*\*\*[^*]+\*\*\s*/, "").gsub(/\[([^\]]*)\]\{[^}]*\}/) { Regexp.last_match(1) }
                  .gsub(/[*_`]/, "").gsub(/@sec-[\w-]+|\[@[^\]]*\]/, "")
  words = plain.split(/\s+/)
  quoted = plain.scan(/"([^"]{3,60})"/).flatten
  proper = words.drop(1).each_cons(1).map(&:first).map { _1.gsub(/\A[^\p{L}\d]+|[^\p{L}\d+]+\z/, "") }
                .select { _1.match?(/\A\p{Lu}[\p{L}\d+.-]{2,}\z/) }
  numbers = plain.scan(/\b(\d{2,}(?:[.,]\d+)*)\b/).flatten.reject { _1.match?(/\A20\d\d\z/) }
  # Roman numerals (Parte VII) are labels, not names.
  (quoted + proper + numbers).uniq.reject { STOP.include?(_1) || _1.match?(/\A[IVX]+\z/) }
end
units.each do |id, u|
  # Headings, images, tables and divs aren't prose; split the rest into sentences.
  prose = u[:text].split(/\n{2,}/).reject { _1.lstrip.start_with?("#", "!", "|", ":::") }.join("\n\n")
  prose.split(/(?<=[.!?:])\s+|\n{2,}/).each do |sentence|
    targets = sentence.scan(/@sec-([\w-]+)/).flatten.uniq.reject { _1 == id }.select { units.key?(_1) }
    next if targets.empty?

    names = names_in.(sentence)
    next if names.empty?

    hay = targets.map { fold(units[_1][:text]) }.join("\n")
    # "DeepSeek-V3" or "GPT-4o" count as found when the stem ("DeepSeek", "GPT") is.
    next if names.any? { hay.include?(fold(_1)) || (_1 =~ /\A(\p{L}{3,})[-\d]/ && hay.include?(fold(Regexp.last_match(1)))) }

    warn_.(id, "callback to #{targets.map { "@sec-#{_1}" }.join('/')} names #{names.first(4).join(', ')}, none found there: \"#{sentence.strip[0, 110]}\"")
  end
end

# ---- timeline order (apA) ----------------------------------------------------
# `### <month>` sections list paragraphs led by a bold date label: dated
# (**9 de março.**, **6 a 9 de abril.**, **April 7.**) or loose (**Março.**,
# **Começo de/Meados de/Fim de <mês>.**, **Early/Mid/Late <Month>.**).
if units.key?("apA")
  # Loose labels cover a range of days; an entry is out of order only when it
  # must lie entirely before the previous one.
  loose = LANG == "pt" ? { /\AComeço de / => 1..10, /\AMeados de / => 11..20, /\AFim de / => 21..31 } : { /\AEarly / => 1..10, /\AMid / => 11..20, /\ALate / => 21..31 }
  dated_re = LANG == "pt" ? /\A(\d{1,2})º?\b.* de \p{L}+\z/ : /\A\p{Lu}\p{Ll}+ (\d{1,2})\b/
  month = nil
  last = nil # [day range, label]
  units["apA"][:text].split(/\n{2,}/).each do |para|
    if (h = para.match(/\A###? +(.+)/))
      month = h[1].strip
      last = nil
      next
    end
    label = para[/\A\*\*([^*]+?)\.?\*\*/, 1] or next
    next unless month

    days = (d = label.match(dated_re)) ? d[1].to_i..d[1].to_i : loose.find { |re, _| re.match?(label) }&.last
    next unless days

    warn_.("apA", "#{month}: \"#{label}\" is out of order after \"#{last[1]}\"") if last && days.max < last[0].min
    last = [days, label]
  end
end

# ---- translation parity -----------------------------------------------------
unless LANG == "pt"
  pt_gfile = File.join(ROOT, "book", "back", "glossary-pt.yml")
  if File.exist?(pt_gfile) && !gkeys.empty?
    pt_gkeys = (YAML.load_file(pt_gfile) || {}).keys
    if pt_gkeys.sort != gkeys.sort
      err.("glossary", "keys differ from PT: missing=#{(pt_gkeys - gkeys).first(5)} extra=#{(gkeys - pt_gkeys).first(5)}")
    end
  end
  units.each do |id, u|
    pt_file = file_of.(id, "pt")
    next unless File.exist?(pt_file)

    tf = u[:fm]["translated_from"]
    if tf.nil?
      err.(id, "no translated_from in front matter")
    elsif Digest::SHA256.file(pt_file).hexdigest != tf["sha256"]
      (opts[:release] ? err : warn_).(id, "PT unit changed since translation (scripts/drift.rb --lang #{LANG} --diff)")
    end
    _, pt_body = split_fm(File.read(pt_file))
    pt_markers = pt_body.scan(/<!-- src: ([^ ]+) -->/).flatten
    markers = u[:body].scan(/<!-- src: ([^ ]+) -->/).flatten
    err.(id, "src markers differ from PT (#{markers.size} vs #{pt_markers.size})") if markers != pt_markers
    { "references" => /(?<![\w.\/])@([\w:.-]*\w)/, "ids" => /\{#((?:sec|fig|tbl)-[\w-]+)/ }.each do |what, re|
      a = pt_body.gsub(/<!--.*?-->/m, "").scan(re).flatten.sort
      b = u[:text].scan(re).flatten.sort
      warn_.(id, "#{what} differ from PT: #{(a - b).first(3)} / #{(b - a).first(3)}") if a != b
    end
    pt_gls = pt_body.gsub(/<!--.*?-->/m, "").scan(GLS_SPAN_RE).map { |t, k| k || t.downcase }.uniq.sort
    en_gls = u[:text].scan(GLS_SPAN_RE).map { |t, k| k || t.downcase }.uniq.sort
    warn_.(id, "glossary marks differ from PT: #{(pt_gls - en_gls).first(3)} / #{(en_gls - pt_gls).first(3)}") if pt_gls != en_gls
  end
end

# ---- canonical figures (R6, heuristic) -----------------------------------------
# Per key, per language: `re` captures one or two numbers (digits or number
# words) before the keyword; `only` limits which stated values are checked
# (keeps "duas vezes" or "seis repositórios" about something else quiet).
NUM = '(?<![\d.,])(\d+(?:[.,]\d+)?|um|uma|dois|duas|três|quatro|cinco|seis|sete|oito|nove|dez|onze|doze|quinze|vinte|one|two|three|four|five|six|seven|eight|nine|ten|twelve|fifteen|twenty)'
RANGE = "(?:\\s*(?:a|ao|ou|-|to|or)\\s*#{NUM})?"
# `ctx`: the sentence must look like the author talking about his own work
# (first person); `skip`: sentences about someone else's claim or a figure of
# speech. Both keep the heuristic quiet on vendor numbers ("prometia 193,6
# vezes mais rápido") and rhetoric ("corda pra se enforcar dez vezes mais rápido").
FIRST_PERSON = { "pt" => /\b(?:eu|me|meu|meus|minha|minhas|fiz|publiquei|mantenho)\b/i,
                 "en" => /\b(?:I|me|my|mine)\b/ }.freeze
NOT_MINE = { "pt" => /\b(?:prometia|promete|anuncia|anunciou|vende|enforcar|derrubou|mediu|mediram)\b/i,
             "en" => /\b(?:promised|promises|announced|sells|hang yourself|took down|measured)\b/i }.freeze
FIGURE_PATTERNS = {
  "speedup" => {
    "pt" => { re: /\b#{NUM}#{RANGE}\s*(?:vezes|x)\s+mais\s+(?:rápid|veloz|produtiv)/i, only: ->(n) { n >= 2 }, first_person: true },
    "en" => { re: /\b#{NUM}#{RANGE}\s*(?:times|x)\s+(?:faster|more productive)/i, only: ->(n) { n >= 2 }, first_person: true },
  },
  "repositories" => {
    "pt" => { re: /\b#{NUM}\s+repositórios/i, only: ->(n) { n >= 10 }, first_person: true },
    "en" => { re: /\b#{NUM}\s+repositories/i, only: ->(n) { n >= 10 }, first_person: true },
  },
  "hours" => {
    "pt" => { re: /(?<![\d.,])(\d{1,3}(?:[.,]\d{3})*|\d+)\s+horas/i, only: ->(n) { n.between?(300, 900) } },
    "en" => { re: /(?<![\d.,])(\d{1,3}(?:[.,]\d{3})*|\d+)\s+hours/i, only: ->(n) { n.between?(300, 900) } },
  },
}.freeze
WORDS = %w[zero um dois três quatro cinco seis sete oito nove dez onze doze].each_with_index.to_h
WORDS.merge!({ "uma" => 1, "duas" => 2, "quinze" => 15, "vinte" => 20, "one" => 1, "two" => 2, "three" => 3, "four" => 4, "five" => 5,
               "six" => 6, "seven" => 7, "eight" => 8, "nine" => 9, "ten" => 10, "twelve" => 12, "fifteen" => 15, "twenty" => 20 })
to_n = lambda do |tok|
  WORDS[tok.downcase] || (tok.match?(/\A\d{1,3}([.,]\d{3})+\z/) ? tok.delete(".,").to_i : tok.tr(",", ".").to_f.round)
end
continuity = File.join(ROOT, "book", "continuity.yml")
registry = (File.exist?(continuity) && YAML.load_file(continuity) || {})["canonical_figures"] || {}
registry.each do |key, entries|
  pat = FIGURE_PATTERNS.dig(key, LANG) or next

  allowed = Array(entries).flat_map { |e| e["value"].to_s.scan(/\d+|[[:alpha:]]+/).map { to_n.(_1) }.select(&:positive?) }.uniq
  units.each do |id, u|
    seen = []
    flat = u[:text].gsub(/\s+/, " ")
    flat.scan(pat[:re]) do
      m = Regexp.last_match
      if pat[:first_person]
        start = flat.rindex(/[.!?]\s/, m.begin(0)) || 0
        stop = flat.index(/[.!?](\s|\z)/, m.end(0)) || flat.size
        sentence = flat[start..stop]
        next unless sentence.match?(FIRST_PERSON[LANG]) && !sentence.match?(NOT_MINE[LANG])
      end
      nums = m.captures.compact.map { to_n.(_1) }
      next if nums.none? { pat[:only].(_1) } || nums.all? { allowed.include?(_1) }

      stated = m[0].strip
      next if seen.include?(stated.downcase)

      seen << stated.downcase
      warn_.(id, "figure '#{key}': states \"#{stated}\", registry (continuity.yml canonical_figures) has #{entries.map { _1['value'] }.join(' / ')}")
    end
  end
end

# ---- opening jargon (R8) -------------------------------------------------------
units.each do |id, u|
  next unless id.match?(/\Ach\d/)

  first = u[:text].split(/\n{2,}/).map(&:strip).find { !_1.empty? && !_1.start_with?("#", "!", ":::", "{", "|") }
  next unless first

  code = first.scan(/`[^`]+`/).size
  gls = first.scan(/\]\{\.gls/).size
  warn_.(id, "opening paragraph uses jargon before orienting the reader (R8): #{code} code span(s), #{gls} glossary mark(s): \"#{first[0, 80]}\"") if code.positive? || gls >= 3
end

# ---- seams ------------------------------------------------------------------
paras = ->(text) { text.split(/\n{2,}/).map(&:strip).reject { _1.empty? || _1.start_with?("#", "!", ":::", "{", "|") } }
seams = ["# Seams (#{LANG}): how each unit ends and the next begins", ""]
order.each_cons(2) do |a, b|
  next unless units[a] && units[b]

  seams << "## #{a} → #{b}" << "" << "> …#{paras.(units[a][:text]).last.to_s[-400..] || paras.(units[a][:text]).last}" << "" <<
    "> #{paras.(units[b][:text]).first.to_s[0, 400]}…" << ""
end
FileUtils_mkdir = ->(d) { Dir.mkdir(d) unless Dir.exist?(d) }
FileUtils_mkdir.(File.join(ROOT, "build"))
FileUtils_mkdir.(File.join(ROOT, "build", LANG))
File.write(File.join(ROOT, "build", LANG, "seams.md"), seams.join("\n"))

# ---- output checks ----------------------------------------------------------
if opts[:output]
  log = File.join(ROOT, "build", "logs", "render-#{LANG}.log")
  if File.exist?(log)
    text = File.read(log).gsub(/\e\[[0-9;]*m/, "")
    text.scan(/Unable to resolve crossref @?([\w-]+)/).flatten.uniq.each { err.("render", "unresolved cross-reference #{_1}") }
    text.scan(/\[glossary\] unknown key: (\S+)/).flatten.uniq.each { err.("render", "unknown glossary key #{_1}") }
    text.scan(/[Cc]itation (?:not found|missing)[: ]+(\S+)/).flatten.uniq.each { err.("render", "missing citation #{_1}") }
  else
    warn_.("render", "no build/logs/render-#{LANG}.log (rake build writes it)")
  end
  Dir[File.join(ROOT, "build", LANG, "*.pdf")].each do |pdf|
    txt = `pdftotext -q #{pdf} - 2>/dev/null`
    # Standalone "??" or "?@id" only: titles like "Bend Over for AI??" are text.
    { /(?<![\p{L}\d?])\?\?(?![\p{L}\d?])|\?@[\w-]+/ => "'??' (unresolved reference)", /\b[\w-]+\?\)/ => "'key?)' (missing citation)",
      /(Se[cç][aã]o|Section|Figura|Figure) \?/ => "unresolved numbered reference" }.each do |re, what|
      hits = txt.scan(re).size
      err.(File.basename(pdf), "#{hits}× #{what}") if hits.positive?
    end
  end
end

puts "doctor (#{LANG}): #{units.size} units, #{errors.size} error(s), #{warnings.size} warning(s)"
errors.each { puts "  ERROR #{_1}" }
warnings.each { puts "  warn  #{_1}" }
puts "  seams: build/#{LANG}/seams.md"
exit(errors.empty? ? 0 : 1)
