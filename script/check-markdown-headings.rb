#!/usr/bin/env ruby
# frozen_string_literal: true

require "find"
require "optparse"

class MarkdownHeadingChecker
  EXTENSIONS = %w[.md .markdown .html].freeze
  DEFAULT_ROOTS = %w[_notes _posts].freeze
  GENERATED_DIRECTORIES = %w[.bundle .git .jekyll-cache .netlify _site].freeze
  EXPLICIT_EXCEPTIONS = {
    "_notes/Compass Among us.md" => [%r{\A#substack[ \t]*\z}],
    "_notes/Splitting Rodecaster Pro WAV files.md" => [%r{\A#!/bin/bash\z}],
    "_notes/posts/2015-01-27-2015-1-25--slack-for-educators.md" => [%r{\A#and @\..*\z}],
    "_notes/Anyone interested in Fundraising Should Listen to this Podcast.md" => [%r{\A#[1-5]:.*\z}]
  }.freeze

  # The separator is either NBSP or the first non-whitespace, non-hash body byte.
  ATX_CANDIDATE = /\A(?<prefix>(?:[ \t]{0,3}>[ \t]?)*[ \t]{0,3})(?<markers>\#{1,6})(?<separator>\u00a0|(?![# \t\r\n\u00a0]).)(?<body>.*)\z/
  FENCE = /\A[ \t]{0,3}(?:[ \t]{0,3}>[ \t]?)*(?<marker>`{3,}|~{3,})(?<info>.*)\z/
  FENCE_CLOSE = /\A[ \t]{0,3}(?:[ \t]{0,3}>[ \t]?)*(?<marker>`{3,}|~{3,})[ \t]*\z/
  HTML_BLOCK = %r{<(?<tag>pre|script|style)\b[^>]*>}i

  Analysis = Struct.new(
    :relative_path,
    :original,
    :transformed,
    :candidate_count,
    :changes,
    :skipped,
    keyword_init: true
  )
  Change = Struct.new(:line_number, :before, :after, :level, :nbsp, keyword_init: true)

  attr_reader :root

  def initialize(root:, paths: [])
    @root = File.expand_path(root)
    @paths = paths
  end

  def run(fix: false, output: $stdout)
    analyses = source_files.map { |path| analyze_file(path) }
    if fix
      analyses.each do |analysis|
        next if analysis.changes.empty?

        File.write(absolute_path(analysis.relative_path), analysis.transformed)
      end
    end

    print_report(analyses, fix: fix, output: output)
    return 0 if fix

    analyses.sum { |analysis| analysis.changes.length }.zero? ? 0 : 1
  end

  def analyze_text(relative_path, text)
    analyze_content(relative_path, text)
  end

  private

  def source_files
    roots = @paths.empty? ? DEFAULT_ROOTS : @paths
    roots.flat_map do |entry|
      path = absolute_path(entry)
      if File.file?(path)
        source_file?(path) ? [path] : []
      elsif File.directory?(path)
        files_under(path)
      else
        warn "Skipping missing path: #{entry}"
        []
      end
    end.uniq.sort
  end

  def files_under(directory)
    files = []
    Find.find(directory) do |path|
      if File.directory?(path)
        basename = File.basename(path)
        if path != directory && (basename.start_with?(".") || GENERATED_DIRECTORIES.include?(basename))
          Find.prune
        end
      elsif source_file?(path)
        files << path
      end
    end
    files
  end

  def source_file?(path)
    EXTENSIONS.include?(File.extname(path).downcase)
  end

  def absolute_path(path)
    File.expand_path(path, root)
  end

  def relative_path(path)
    path.delete_prefix("#{root}/")
  end

  def analyze_file(path)
    text = File.read(path, encoding: "UTF-8")
    analyze_content(relative_path(path), text)
  end

  def analyze_content(relative, text)
    lines = text.lines
    front_matter_end = front_matter_end(lines)
    fence = nil
    liquid_block = nil
    html_block = nil
    html_comment = false
    candidate_count = 0
    skipped = Hash.new(0)
    changes = []
    transformed_lines = []

    lines.each_with_index do |line, index|
      content = line_without_ending(line)
      candidate = content.match(ATX_CANDIDATE)
      candidate_count += 1 if candidate

      if front_matter_end && index <= front_matter_end
        skipped[:front_matter] += 1 if candidate
        transformed_lines << line
        next
      end

      if fence
        skipped[:fence] += 1 if candidate
        fence = nil if closing_fence?(content, fence)
        transformed_lines << line
        next
      end

      if liquid_block
        skipped[:liquid] += 1 if candidate
        liquid_block = nil if content.match?(/\{%-?\s*end#{liquid_block}\b/i)
        transformed_lines << line
        next
      end

      if html_comment
        skipped[:html_comment] += 1 if candidate
        html_comment = false if content.include?("-->")
        transformed_lines << line
        next
      end

      if html_block
        skipped[:html] += 1 if candidate
        html_block = nil if content.match?(%r{</#{html_block}\s*>}i)
        transformed_lines << line
        next
      end

      if (opening_fence = opening_fence(content))
        fence = opening_fence
        transformed_lines << line
        next
      end

      comment_start = content.index("<!--")
      if comment_start
        html_comment = !content.index("-->", comment_start + 4)
        unless candidate
          transformed_lines << line
          next
        end
      end

      if (liquid = content.match(/\{%-?\s*(raw|highlight|comment)\b/i))
        liquid_block = liquid[1].downcase unless content.match?(/\{%-?\s*end#{liquid[1]}\b/i)
        transformed_lines << line
        next
      end

      if (html = content.match(HTML_BLOCK))
        html_block = html[:tag].downcase unless content.match?(%r{</#{html[:tag]}\s*>}i)
        transformed_lines << line
        next
      end

      unless candidate
        transformed_lines << line
        next
      end

      if indented_code_line?(content)
        skipped[:indented_code] += 1
        transformed_lines << line
        next
      end

      if explicit_exception?(relative, content)
        skipped[:explicit_exception] += 1
        transformed_lines << line
        next
      end

      body = candidate[:separator] == "\u00a0" ? candidate[:body] : "#{candidate[:separator]}#{candidate[:body]}"
      newline = line[/\r?\n\z/] || ""
      replacement = "#{candidate[:prefix]}#{candidate[:markers]} #{body}#{newline}"
      changes << Change.new(
        line_number: index + 1,
        before: line,
        after: replacement,
        level: candidate[:markers].length,
        nbsp: candidate[:separator] == "\u00a0"
      )
      transformed_lines << replacement
    end

    Analysis.new(
      relative_path: relative,
      original: text,
      transformed: transformed_lines.join,
      candidate_count: candidate_count,
      changes: changes,
      skipped: skipped
    )
  end

  def front_matter_end(lines)
    return nil unless lines.first&.match?(/\A\uFEFF?---[ \t]*(?:\r?\n)?\z/)

    closing = lines[1..]&.find_index { |line| line.match?(/\A(?:---|\.\.\.)[ \t]*(?:\r?\n)?\z/) }
    closing ? closing + 1 : lines.length - 1
  end

  def line_without_ending(line)
    line.sub(/\r?\n\z/, "")
  end

  def opening_fence(line)
    line = expand_tabs(line)
    return nil if indented_code_line?(line)

    content = without_blockquotes(line)
    container_indent = 0
    # A list marker can introduce a fenced block; following lines use its indentation.
    while (list = content.match(/\A {0,3}(?:[-+*]|\d{1,9}[.)])[ \t]+/))
      container_indent += list[0].length
      content = content[list[0].length..]
    end
    return nil if indented_code_line?(content)

    match = content.match(FENCE)
    return nil unless match
    return nil if match[:marker].start_with?("`") && match[:info].include?("`")

    { marker: match[:marker], container_indent: container_indent }
  end

  def closing_fence?(line, opening)
    content = without_blockquotes(expand_tabs(line))
    content = content.sub(/\A {0,#{opening[:container_indent]}}/, "")
    return false if indented_code_line?(content)

    closing = content.match(FENCE_CLOSE)
    return false unless closing

    closing[:marker][0] == opening[:marker][0] && closing[:marker].length >= opening[:marker].length
  end

  def expand_tabs(line)
    column = 0
    line.each_char.map do |character|
      width = character == "\t" ? 4 - (column % 4) : 1
      column += width
      character == "\t" ? " " * width : character
    end.join
  end

  def without_blockquotes(line)
    remainder = line.dup
    quote = /\A[ \t]{0,3}>[ \t]?/
    while remainder.sub!(quote, "")
      # Remove nested blockquote prefixes before checking content indentation.
    end
    remainder
  end

  def indented_code_line?(line)
    without_blockquotes(line).match?(/\A(?: {4,}|\t)/)
  end

  def explicit_exception?(relative, content)
    EXPLICIT_EXCEPTIONS.fetch(relative, []).any? { |pattern| pattern.match?(content) }
  end

  def print_report(analyses, fix:, output:)
    candidates = analyses.sum(&:candidate_count)
    changes = analyses.sum { |analysis| analysis.changes.length }
    changed_files = analyses.count { |analysis| !analysis.changes.empty? }
    nbsp = analyses.sum { |analysis| analysis.changes.count(&:nbsp) }
    skipped = analyses.flat_map { |analysis| analysis.skipped.to_a }.each_with_object(Hash.new(0)) do |(key, count), totals|
      totals[key] += count
    end

    output.puts "Scanned files: #{analyses.length}"
    output.puts "Malformed ATX candidates: #{candidates}"
    output.puts "#{fix ? 'Fixed' : 'Fixable'} headings: #{changes} in #{changed_files} files"
    output.puts "NBSP fixes: #{nbsp}"
    output.puts "Protected/excluded candidates: #{skipped.values.sum}"
    skipped.sort.each { |key, count| output.puts "  #{key}: #{count}" }
    output.puts "Remaining fixable headings: #{fix ? 0 : changes}"
    output.puts "Run with --fix to apply changes." if !fix && changes.positive?
  end
end

if $PROGRAM_NAME == __FILE__
  options = {
    fix: false,
    root: File.expand_path("..", __dir__)
  }

  OptionParser.new do |parser|
    parser.banner = "Usage: check-markdown-headings.rb [options] [path ...]"
    parser.on("--fix", "Apply whitespace-only heading fixes") { options[:fix] = true }
    parser.on("--check", "Check without changing files") { options[:fix] = false }
    parser.on("--root PATH", "Use PATH as the repository root") { |path| options[:root] = path }
  end.parse!

  exit MarkdownHeadingChecker.new(root: options[:root], paths: ARGV).run(fix: options[:fix])
end

# Created by Codex GPT-5.6 Luna on 2026-11-28 11:37 PT on Jethro-MBP
