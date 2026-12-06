#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
output=$(mktemp -d /private/tmp/kyro-build149-checks.XXXXXX)
xcrun swiftc -D KYRO_WIDGET_HOST_TESTS -parse-as-library -o "$output/checks" \
  iosApp/Tests/KyroBuild149HostChecks.swift iosApp/iosApp/Kyro/Widgets/KyroWidgetSnapshot.swift
"$output/checks" "$output"
# Since 26b71542 the entitlements name $(SILO_APP_GROUP); each target's tracked
# xcconfig must resolve it to the standard app's group.
for pair in Silo.entitlements:Silo KyroWidgets/KyroWidgets.entitlements:KyroWidgets; do
  plist="iosApp/${pair%%:*}" config="iosApp/Signing/${pair##*:}.xcconfig"
  plutil -lint "$plist"
  group="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "$plist")"
  # shellcheck disable=SC2016 # the literal build-setting reference, not a shell expansion
  if [[ $group == '$(SILO_APP_GROUP)' ]]; then
    group="$(sed -n 's/^SILO_APP_GROUP = //p' "$config")"
  fi
  test "$group" = group.com.cubbiestream.kyro
done
test "$(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' iosApp/KyroWidgets/Info.plist)" = com.apple.widgetkit-extension
if [[ ${1:-} == --behavior-only ]]; then exit 0; fi
for build in 148 147 146 145 133 137 142 143 144; do
  bash "scripts/run-build$build-host-checks.sh" --behavior-only
done
