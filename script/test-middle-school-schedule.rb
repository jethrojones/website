# frozen_string_literal: true

require "date"
require "digest"
require "minitest/autorun"
require "yaml"

class MiddleSchoolScheduleTest < Minitest::Test
  REPO_ROOT = File.expand_path("..", __dir__)
  NOTE_PATH = File.join(REPO_ROOT, "_notes", "posts", "2014-02-12-middle-school-schedule.md")
  IMAGE_PATH = File.join(REPO_ROOT, "assets", "msschedule.png")

  def setup
    raw = File.read(NOTE_PATH)
    match = raw.match(/\A---\n(.*?)\n---\n(.*)\z/m)
    refute_nil match, "Expected the article to have YAML front matter"

    @front_matter = YAML.safe_load(
      match[1],
      permitted_classes: [Date, DateTime, Time],
      aliases: false
    )
    @body = match[2]
  end

  def test_front_matter_keeps_canonical_post_metadata
    assert_equal "note", @front_matter.fetch("layout")
    assert_equal "post", @front_matter.fetch("content_type")
    assert_equal "/2014/02/12/middle-school-schedule/", @front_matter.fetch("permalink")
    assert_equal true, @front_matter.fetch("published")
    assert_equal %w[education learning career growth impact], @front_matter.fetch("categories")

    date = DateTime.parse(@front_matter.fetch("date").to_s)
    assert_equal DateTime.new(2014, 2, 12, 23, 19, 11, Rational(-8, 24)), date
  end

  def test_original_article_prose_and_image_reference_remain
    prose = @body.sub(/\n<!-- Created by .*?-->\s*\z/m, "")
    normalized_prose = prose.lines.map(&:rstrip).join("\n").strip
    assert_equal "cb0f35e618df83be8d0dcfbcb2c8a356a928e28b3c238e2cf81b2233895bac22",
                 Digest::SHA256.hexdigest(normalized_prose),
                 "Expected the complete original prose and links, excluding the recovery attribution"

    expected_passages = [
      "When I was in the EBL Department, the other specialists and I spent months working on a middle school schedule",
      '"Middle school reading scores have skyrocketed this fall, following an emphasis on reading and interdisciplinary teaming',
      "It is really awesome to see the model that I had a hand in creating come to fruition",
      "Leslie, Mike, and I had all worked to create this sort of schedule when Leslie and I were teachers for Mike",
      "I really love the idea that in education, we can make innovative strides that lead to success for our students.",
      "Have a Good Life."
    ]

    expected_passages.each { |passage| assert_includes @body, passage }
    assert_includes @body, "![Middle School Schedule]({{ site.url }}/assets/msschedule.png)"
  end

  def test_original_image_is_present_locally
    assert File.file?(IMAGE_PATH), "Expected the original image at #{IMAGE_PATH}"
    assert_equal "3ed89d6eeaa8ee108a6c00fd0059f638e70f71bab12d07fbc877c3caececa6da",
                 Digest::SHA256.file(IMAGE_PATH).hexdigest,
                 "Expected the original recovered PNG, not a substitute"
  end
end

# Created by Codex GPT-5.6 on 2026-11-28 10:30 PT on Jethro-MBP
