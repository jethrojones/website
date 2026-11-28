#!/usr/bin/env ruby
# frozen_string_literal: true

require "minitest/autorun"
require_relative "check-markdown-headings"

class MarkdownHeadingCheckerTest < Minitest::Test
  def setup
    @checker = MarkdownHeadingChecker.new(root: Dir.pwd)
  end

  def test_normalizes_marker_spacing_and_nbsp_without_changing_level_or_body
    analysis = @checker.analyze_text(
      "fixture.md",
      "#Title\n###\u00a0NBSP title\n######Last level\n"
    )

    assert_equal 3, analysis.changes.length
    assert_equal "# Title\n### NBSP title\n###### Last level\n", analysis.transformed
    assert_equal [1, 3, 6], analysis.changes.map(&:level)
    assert_equal [false, true, false], analysis.changes.map(&:nbsp)
  end

  def test_normalizes_headings_inside_blockquotes
    analysis = @checker.analyze_text("fixture.md", "> # Already spaced\n> ##Nested\n> >#Deep\n")

    assert_equal 2, analysis.changes.length
    assert_equal "> # Already spaced\n> ## Nested\n> ># Deep\n", analysis.transformed
  end

  def test_skips_front_matter_fences_liquid_raw_html_and_indented_code
    source = <<~MARKDOWN
      ---
      title: "#Front matter"
      #Front matter comment
      ---
      #Body

      ```bash
      #!/bin/bash
      # Code comment
      ```

      {% raw %}
      #Raw template
      {% endraw %}

      {% highlight ruby %}
      #Ruby comment
      {% endhighlight %}

      <pre>
      #Preformatted
      </pre>

      <script>
      #Script content
      </script>

      <style>
      #Style content
      </style>

          #Indented code
    MARKDOWN

    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal 1, analysis.changes.length
    assert_includes analysis.transformed, "# Body\n"
    assert_includes analysis.transformed, "#!/bin/bash\n"
    assert_includes analysis.transformed, "#Raw template\n"
    assert_includes analysis.transformed, "#Preformatted\n"
    assert_includes analysis.transformed, "#Script content\n"
    assert_includes analysis.transformed, "#Style content\n"
    assert_equal 1, analysis.skipped[:front_matter]
    assert_equal 1, analysis.skipped[:fence]
    assert_equal 2, analysis.skipped[:liquid]
    assert_equal 3, analysis.skipped[:html]
  end

  def test_preserves_reviewed_hash_literals
    cases = {
      "_notes/Compass Among us.md" => "#substack \n",
      "_notes/Splitting Rodecaster Pro WAV files.md" => "#!/bin/bash\n",
      "_notes/posts/2015-01-27-2015-1-25--slack-for-educators.md" => "#and @. A paragraph\n",
      "_notes/Anyone interested in Fundraising Should Listen to this Podcast.md" => "#1: Label\n#5: Label\n"
    }

    cases.each do |path, source|
      analysis = @checker.analyze_text(path, source)
      assert_empty analysis.changes, path
      assert_equal source, analysis.transformed, path
    end
  end

  def test_scans_legacy_post_paths_without_ownership_exclusions
    path = "_notes/posts/2014-01-17-2014-1-16-grade-wide-data-in-a-different-view.md"
    analysis = @checker.analyze_text(path, "#Heading\n")

    assert_equal 1, analysis.changes.length
    assert_equal "# Heading\n", analysis.transformed
  end

  def test_fence_like_code_lines_do_not_close_the_code_block
    source = "```text~example\n``` not a closing fence\n#Literal code\n```\n#Real heading\n"
    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal 1, analysis.changes.length
    assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed
  end

  def test_tilde_fence_info_can_contain_tildes
    source = "~~~ text~example\n#Literal code\n~~~\n#Real heading\n"
    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal 1, analysis.changes.length
    assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed
  end

  def test_indented_fence_does_not_hide_a_following_heading
    source = "    ```\n#Real heading\n"
    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal "    ```\n# Real heading\n", analysis.transformed
  end

  def test_list_contained_fences_preserve_code_and_close_at_container_indentation
    ["- ", "123. ", "> - "].each do |prefix|
      quote = prefix.start_with?(">") ? "> " : ""
      indent = " " * prefix.delete_prefix(quote).length
      source = "#{prefix}```bash\n#{quote}#{indent}#!/bin/bash\n#{quote}#{indent}```\n#Real heading\n"
      analysis = @checker.analyze_text("fixture.md", source)

      assert_equal 1, analysis.changes.length, prefix
      assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed, prefix
    end
  end

  def test_preserves_html_and_liquid_comment_blocks
    source = "<!--\n#HTML literal\n-->\n{% comment %}\n#Liquid literal\n{% endcomment %}\n{%- comment -%}\n#Trimmed literal\n{%- endcomment -%}\n#Real heading\n"
    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal 1, analysis.changes.length
    assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed
  end

  def test_inline_liquid_block_does_not_hide_later_headings
    source = "{% raw %}#Literal{% endraw %}\n#Real heading\n"
    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed
  end

  def test_fence_like_text_inside_other_protected_blocks_does_not_leak_state
    [["<!--", "-->"], ["{% comment %}", "{% endcomment %}"], ["<pre>", "</pre>"]].each do |opening, closing|
      source = "#{opening}\n```\n#Literal\n#{closing}\n#Real heading\n"
      analysis = @checker.analyze_text("fixture.md", source)

      assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed, opening
    end
  end

  def test_tab_list_fence_closes_using_equivalent_container_columns
    source = "-\t```bash\n\t#!/bin/bash\n\t```\n#Real heading\n"
    analysis = @checker.analyze_text("fixture.md", source)

    assert_equal 1, analysis.changes.length
    assert_equal source.sub("#Real heading", "# Real heading"), analysis.transformed
  end
end

# Created by Codex GPT-5.6 Luna on 2026-11-28 11:40 PT on Jethro-MBP
