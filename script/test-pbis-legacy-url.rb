# frozen_string_literal: true

require "date"
require "minitest/autorun"
require "time"
require "yaml"

class PbisLegacyUrlTest < Minitest::Test
  NOTE_PATH = File.expand_path(
    "../_notes/posts/2014-02-14-2014-11-8-pbis-at-copperview.md",
    __dir__
  )
  OLD_ALIAS = "/2014/02/13/pbis-at-copperview/"

  def test_legacy_alias_preserves_existing_note_identity
    front_matter = YAML.safe_load(front_matter_source, permitted_classes: [Date, Time])

    assert_includes front_matter.fetch("redirect_from"), OLD_ALIAS
    assert_equal "/2014/02/14/2014-11-8-pbis-at-copperview/", front_matter.fetch("permalink")
    assert_equal "note", front_matter.fetch("layout")
    assert_equal true, front_matter.fetch("published")
    assert_equal Date.new(2014, 2, 14), front_matter.fetch("date")
  end

  private

  def front_matter_source
    source = File.read(NOTE_PATH)
    assert_equal 1, source.scan(/^redirect_from:/).length, "Expected one redirect_from key"
    source[/\A---\n(.*?)^---\n/m, 1] || raise("Missing front matter in #{NOTE_PATH}")
  end
end

# Created by Codex on 2026-11-28 10:39 PT on Jethro-MBP
