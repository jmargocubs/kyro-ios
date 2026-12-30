# Source triage, not a runtime route map. Run from the reviewed app source root.
require "json"

roles = {
  "canvas" => /siloPageBackground|SiloPageBackdrop|SettingsBackdrop|liveTVPageBackground|MarqueeStage/,
  "surface" => /kyroSettingsRowSurface|KyroControlSurface|KyroCardSurface|KyroSettingsRowSurface/,
  "header" => /kyroSectionHeading|HomeSectionHeader|PhoneSectionHeader|KyroAudioHeader|RequestsSectionHeader/,
  "field" => /kyroSearchSurface|KyroAudioSearchField|SettingsSearchField|searchable\(|siloSearchable/,
  "action" => /kyroChip|KyroListChip|KyroPrimaryButtonStyle|siloPrimaryButton|KyroSecondaryButtonStyle/,
  "state" => /kyroReadingColumn|EmptyStateView|ContentUnavailableView|ErrorView|LoadingView|ProgressView/,
  "palette" => /KyroTheme\.|KyroSignature\.|\.silo[A-Z]\w*Text|\.siloOnSurface/
}
rows = []
Dir.glob("iosApp/iosApp/**/*.swift").sort.each do |file|
  next if file.match?(%r{/(tvOS|macOS)/})
  source = File.read(file)
  next if source.match?(/\A\s*#if os\((tvOS|macOS)\)/)
  views = source.scan(/\bstruct\s+(\w+)[^\n{]*:\s*(?:SwiftUI\.)?View\b/).flatten
  next if views.empty?
  patterns = roles.select { |_, regex| source.match?(regex) }.keys
  nav = {"stack" => /NavigationStack|NavigationSplitView/, "push" => /NavigationLink|navigationDestination|router\.push/,
         "sheet" => /\.sheet\(|fullScreenCover|\.popover\(/, "bar" => /\.toolbar|navigationTitle|TopBar/}
  routes = nav.select { |_, regex| source.match?(regex) }.keys
  counts = [/\.font\(\.system\(size:/, /\.padding\([^\n]*\d/, /\.frame\(height: \d/].map { |rx| source.scan(rx).size }
  adaptive = source.match?(/horizontalSizeClass|ViewThatFits|GeometryReader|adaptive\(|AdaptiveColumns|containerRelativeFrame|dynamicTypeSize|ScaledMetric|AnyLayout/)
  rows << [file.delete_prefix("iosApp/iosApp/"), views, patterns, routes, counts, adaptive]
end
puts JSON.generate(rows)
