# frozen_string_literal: true

require "date"
require "minitest/autorun"
require "time"
require "yaml"

class LegacyRedirectsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  ARTICLES = [
    ["2014-01-17-2014-1-16-grade-wide-data-in-a-different-view.md",
     "/2014/01/16/aptm-data-collection/",
     "/data/2014/01/17/2014-1-16-grade-wide-data-in-a-different-view/"],
    ["2014-01-18-2014-1-18-storylines-or-how-to-deal-with-misunderstandings.md",
     "/2014/01/18/storylines/",
     "/2014/01/18/2014-1-18-storylines-or-how-to-deal-with-misunderstandings/"],
    ["2014-02-10-flipped-faculty-meetings-technology-and.md",
     "/2014/02/09/tp010-melinda-miller-part-1/",
     "/2014/02/10/flipped-faculty-meetings-technology-and/"],
    ["2014-05-01-2014-4-30-7j6fic6rofgs503akh93lq6fqflr06.md",
     "/2014/04/30/kindergarten-orientation-automating-pictures/",
     "/2014/05/01/2014-4-30-7j6fic6rofgs503akh93lq6fqflr06/"],
    ["2014-01-07-some-thoughts-on-accountability-movement.md",
     "/2014/01/06/accountability-movement/",
     "/2014/01/07/some-thoughts-on-accountability-movement/"],
    ["2014-02-14-2014-11-8-pbis-at-copperview.md",
     "/2014/02/13/pbis-at-copperview/",
     "/2014/02/14/2014-11-8-pbis-at-copperview/"]
  ].freeze

  FILES = {
    "/assets/Copperview%20PBIS%20Matrix.pdf" => "/assets/copperview-pbis-matrix.pdf",
    "/assets/Copperview%20PBIS%20Matrix.xlsx" => "/assets/copperview-pbis-matrix.xlsx",
    "/assets/PBIS%20initiatives%20at%20Copperview%20small.pdf" => "/assets/copperview-pbis-initiatives.pdf",
    "/assets/odrs%20over%20three%20years.png" => "/assets/copperview-odrs-over-three-years.png",
    "/feeder.xml" => "/feed.xml"
  }.freeze

  def test_plugin_and_exact_article_aliases
    assert_includes metadata("_config.yml", front_matter: false).fetch("plugins"), "jekyll-redirect-from"
    ARTICLES.each do |name, old_url, current_url|
      source = File.read(File.join(ROOT, "_notes/posts", name))
      assert_equal 1, source.scan(/^redirect_from:/).length, name
      data = metadata("_notes/posts/#{name}")
      assert_includes data.fetch("redirect_from"), old_url
      assert_equal current_url, data.fetch("permalink")
      assert_equal "note", data.fetch("layout")
      refute_equal false, data["published"]
    end
  end

  def test_download_and_feed_redirects_use_http_not_html
    rules = File.read(File.join(ROOT, "netlify.toml")).split(/^\[\[redirects\]\]\s*$/).drop(1)
    FILES.each do |old_url, current_url|
      matches = rules.select { |rule| rule.match?(/^\s*from = #{Regexp.escape(old_url.inspect)}\s*$/) }
      assert_equal 1, matches.length, old_url
      assert_match(/^\s*to = #{Regexp.escape(current_url.inspect)}\s*$/, matches.first)
      assert_match(/^\s*status = 301\s*$/, matches.first)
      assert File.file?(File.join(ROOT, current_url.delete_prefix("/"))), current_url
    end
  end

  def test_generated_redirect_documents
    build = ENV["JEKYLL_BUILD_DEST"]
    skip "Set JEKYLL_BUILD_DEST to verify a full Jekyll build" unless build

    ARTICLES.each do |_name, old_url, current_url|
      html = File.read(File.join(build, old_url.delete_prefix("/"), "index.html"))
      target = "https://jethrojones.com#{current_url}"
      assert_match(/<link(?=[^>]*href="#{Regexp.escape(target)}")(?=[^>]*rel="canonical")[^>]*>/, html)
      assert_match(/<meta[^>]*http-equiv="refresh"[^>]*content="0;\s*url=#{Regexp.escape(target)}"/, html)
      assert_includes html, "href=\"#{target}\""
      assert File.file?(File.join(build, current_url.delete_prefix("/"), "index.html")), current_url
    end
    FILES.each_key do |old_url|
      refute File.exist?(File.join(build, old_url.delete_prefix("/"))), "No HTML page at a download/feed URL"
    end
  end

  private

  def metadata(path, front_matter: true)
    source = File.read(File.join(ROOT, path))
    source = source[/\A---\n(.*?)^---\n/m, 1] if front_matter
    YAML.safe_load(source, permitted_classes: [Date, Time, Symbol])
  end
end

# Created by Codex on 2026-11-28 11:29 PT on Jethro-MBP
