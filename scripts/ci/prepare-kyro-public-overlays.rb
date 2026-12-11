#!/usr/bin/env ruby
# Produces a few reviewed replacement inputs, not a repository, source offer,
# or publishable snapshot. Originals and local app assets are left alone.
require 'json'
require 'tmpdir'
require 'uri'
require 'fileutils'

ROOT = File.expand_path('../..', __dir__)
FIXTURES = %w[
  iosApp/Tests/Fixtures/APIv2/playback_start_opaque_ids.json
  iosApp/Tests/Fixtures/PlaybackV3/subtitle_inventory.json
].freeze
RADIO_SETS = %w[RadioLogoIHeartRadio RadioLogoMusicChoice RadioLogoRadioBrowser RadioLogoSiriusXM].freeze
GENERIC_RADIO = <<~SVG.freeze
  <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">
    <rect x="10" y="27" width="76" height="53" rx="10" fill="#232d3c"/>
    <path d="M27 27 68 12" fill="none" stroke="#65cbbe" stroke-width="5" stroke-linecap="round"/>
    <circle cx="34" cy="53" r="12" fill="none" stroke="#65cbbe" stroke-width="5"/>
    <path d="M55 48h18M55 59h18" fill="none" stroke="#eef5f4" stroke-width="4" stroke-linecap="round"/>
  </svg>
SVG

# Only rewrite transport URLs in these named fixtures. Preserve query-item
# names and expiry/inert parameters, not authorization values. Test route
# and track IDs are intentionally opaque. Remaining fields still require
# the full export review; this tool is not a sanitizer for arbitrary captures.
def replace_transport_urls(node, stats)
  case node
  when Hash
    node.transform_keys(&:to_s).each_with_object({}) do |(key, value), result|
      if key == 'url' && value.is_a?(String) && !value.empty?
        url = URI.parse(value)
        host = url.host.to_s.downcase
        unless url.userinfo.nil? && (host.empty? || host.end_with?('.invalid', '.test') || %w[example.com example.net example.org].include?(host))
          raise ArgumentError, 'unexpected non-fixture URL in a playback fixture'
        end
        pairs = URI.decode_www_form(url.query.to_s)
        updated = pairs.map do |name, original|
          if name.match?(/sig|token|auth|pass|secret|key/i)
            stats[:replaced] += 1
            [name, 'synthetic-fixture']
          else
            [name, original]
          end
        end
        url.query = URI.encode_www_form(updated) unless updated.empty?
        result[key] = url.to_s
      else
        result[key] = replace_transport_urls(value, stats)
      end
    end
  when Array
    node.map { |value| replace_transport_urls(value, stats) }
  else
    node
  end
end

def write_new(root, relative, bytes)
  path = File.join(root, relative)
  FileUtils.mkdir_p(File.dirname(path))
  File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |out| out.write(bytes) }
end

if $PROGRAM_NAME == __FILE__
  abort 'no arguments: creates a fresh local temporary overlay directory' unless ARGV.empty?
  fixtures = FIXTURES.map do |path|
    stats = { replaced: 0 }
    data = replace_transport_urls(JSON.parse(File.binread(File.join(ROOT, path))), stats)
    abort "expected at least one fixture substitution: #{path}" if stats[:replaced].zero?
    [path, JSON.pretty_generate(data) + "\n", stats[:replaced]]
  end
  out = Dir.mktmpdir('kyro-public-overlays.')
  fixtures.each do |path, data, count|
    write_new(out, path, data)
    puts "#{path}: #{count} authorization values replaced"
  end
  RADIO_SETS.each do |name|
    parent = "iosApp/iosApp/ThirdPartyLogos.xcassets/#{name}.imageset"
    contents = { images: [{ filename: 'generic-radio.svg', idiom: 'universal' }], info: { author: 'xcode', version: 1 } }
    write_new(out, "#{parent}/Contents.json", JSON.pretty_generate(contents) + "\n")
    write_new(out, "#{parent}/generic-radio.svg", GENERIC_RADIO)
  end
  puts "#{RADIO_SETS.length} generic radio image sets; exclude original radio images from the export instead of merging directories"
  puts "Local staged overlays only: #{out}"
end
