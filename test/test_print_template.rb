# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "open3"
require "tmpdir"

class TestPrintTemplate < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  PANDOC = Dir[File.join(ROOT, "tools/quarto-*/bin/tools/*/pandoc")].first
  TYPST = Dir[File.join(ROOT, "tools/quarto-*/bin/tools/*/typst")].first
  TEMPLATE = File.read(File.join(ROOT, "_extensions/akita-book/typst-template.typ"))
  NUMBERING = File.read(File.join(ROOT, "_extensions/akita-book/numbering.typ"))

  def render(*metadata)
    skip "pinned Pandoc unavailable" unless PANDOC
    out, err, status = Open3.capture3(PANDOC, "-f", "markdown", "-t", "typst",
      "--template", File.join(ROOT, "_extensions/akita-book/typst-template.typ"),
      *metadata.flat_map { ["-M", _1] }, stdin_data: "Test\n")
    assert status.success?, err
    out
  end

  def test_amazon_defaults_are_preserved
    out = render
    assert_includes out, "#let ak-page-w = 6in"
    assert_includes out, "#let ak-page-h = 9in"
    assert_includes out, "#let ak-uiclap = false"
  end

  def test_uiclap_dimensions_and_margin_switch
    out = render("print-width=160mm", "print-height=230mm", "uiclap-print=true")
    assert_includes out, "#let ak-page-w = 160mm"
    assert_includes out, "#let ak-page-h = 230mm"
    assert_includes out, "#let ak-uiclap = true"
    assert_includes out, "inside: 25mm, outside: 20mm"
  end

  # Regression for #16: placing place.flush() / state updates before pagebreak()
  # inside `show heading.where(level: 1)` anchored heading.location() on the
  # pre-break page, shifting every PDF Sumário folio, TOC link, PDF bookmark and
  # ak-opening-page() check by 1-2 pages and inserting spurious blank pages.
  def test_toc_links_folios_and_blank_pages_in_print_and_ebook
    skip "pinned Typst unavailable" unless TYPST
    tpl = File.read(File.join(ROOT, "_extensions/akita-book/typst-template.typ"))
              .sub("$if(print-width)$$print-width$$else$6in$endif$", "6in")
              .sub("$if(print-height)$$print-height$$else$9in$endif$", "9in")
              .sub("$if(uiclap-print)$true$else$false$endif$", "false")
    doc = <<~TYPST
      #{NUMBERING}
      #{tpl}
      #show: akita-book.with(
        title: [Livro de Teste],
        subtitle: [Subtítulo],
        author: "Autor Teste",
        toc: true,
        toc-title: [Sumário],
        colophon: [Colofão],
      )
      #heading(level: 1, numbering: none)[Prefácio] <sec-prefacio>
      #ak-unit("prefacio")[
        Texto do prefácio na primeira página.
        #pagebreak()
        Segunda página do prefácio.
        #pagebreak()
        Terceira página do prefácio (ímpar, força verso em branco na edição impressa).
      ]
      #heading(level: 1, numbering: none)[Parte I: Começo] <akita-part>
      = Primeiro capítulo <sec-ch01>
      #ak-unit("ch01")[
        #figure(placement: auto, kind: "quarto-float-fig", supplement: [Figura], caption: [Teste])[
          #rect(width: 2in, height: 1in)
        ]
        Texto do capítulo um.
        #pagebreak()
        Segunda página do capítulo um.
      ]
      = Segundo capítulo <sec-ch02>
      #ak-unit("ch02")[
        Texto do capítulo dois.
      ]
    TYPST

    eval_expr = <<~EXPR
      (
        locs: query(heading.where(level: 1)).map(h => (
          page: h.location().page(),
          folio: counter(page).at(h.location()).first(),
        )),
        meta: query(metadata).map(it => it.value).filter(v => type(v) == dictionary and v.at("ak", default: "") == "h1"),
      )
    EXPR

    Dir.mktmpdir do |dir|
      typ = File.join(dir, "book.typ")
      File.write(typ, doc)

      %w[ebook print].each do |edition|
        out, err, st = Open3.capture3(TYPST, "eval", eval_expr, "--in", typ, "--root", dir,
                                      "--font-path", File.join(ROOT, "assets/fonts"),
                                      "--input", "edition=#{edition}")
        assert st.success?, err
        data = JSON.parse(out)
        locs = data.fetch("locs")
        meta = data.fetch("meta")
        assert_equal meta.size, locs.size

        meta.zip(locs).each do |m, loc|
          assert_equal m["page"], loc["page"],
            "#{edition}: #{m['title']} heading.location() is on p.#{loc['page']} instead of rendered p.#{m['page']}"
        end

        pref_idx = meta.index { _1["title"] == "Prefácio" }
        assert_equal 1, locs[pref_idx]["folio"], "#{edition}: Prefácio must open on folio 1"

        pdf = File.join(dir, "#{edition}.pdf")
        _, err, st = Open3.capture3(TYPST, "compile", "--root", dir,
                                    "--font-path", File.join(ROOT, "assets/fonts"),
                                    "--input", "edition=#{edition}", typ, pdf)
        assert st.success?, err

        if system("which pdftotext >/dev/null 2>&1")
          # Last page of Prefácio (right before Parte I) must keep its running header,
          # and in print the even parity blank pages after Prefácio and after Parte I must be completely empty.
          parte_page = meta.find { _1["title"].start_with?("Parte I") }.fetch("page")
          ch1_page = meta.find { _1["title"] == "Primeiro capítulo" }.fetch("page")
          if edition == "print"
            [parte_page - 1, ch1_page - 1].each do |blank_p|
              blank_txt, = Open3.capture2("pdftotext", "-f", blank_p.to_s, "-l", blank_p.to_s, pdf, "-")
              assert_equal "", blank_txt.strip, "print blank verso page #{blank_p} must have no header or footer"
            end
            pref_last_p = parte_page - 2
          else
            pref_last_p = parte_page - 1
          end
          pref_last_txt, = Open3.capture2("pdftotext", "-f", pref_last_p.to_s, "-l", pref_last_p.to_s, pdf, "-")
          assert_match(/LIVRO DE TESTE|P\s*R\s*E\s*F\s*Á\s*C\s*I\s*O/i, pref_last_txt,
            "#{edition}: final page of Prefácio lost its running header")
          pref_open_txt, = Open3.capture2("pdftotext", "-f", meta[pref_idx]["page"].to_s, "-l", meta[pref_idx]["page"].to_s, pdf, "-")
          assert_match(/\b1\z/, pref_open_txt.strip, "#{edition}: Prefácio opening page must show centered footer folio 1")
        end
      end
    end
  end
end
