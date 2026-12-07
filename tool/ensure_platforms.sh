#!/usr/bin/env bash
# Generates android/ and ios/ with `flutter create` if they are missing, then
# applies this app's native settings. Existing files are never overwritten.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d android ] || [ ! -d ios ]; then
  had_widget_test=0
  [ -f test/widget_test.dart ] && had_widget_test=1
  flutter create --no-pub --org com.heatseekerops --project-name imt_scenario_clock \
    --platforms android,ios .
  # flutter create adds a counter-app widget test that does not apply here.
  if [ "$had_widget_test" = 0 ] && [ -f test/widget_test.dart ]; then rm test/widget_test.dart; fi
fi

python3 tool/configure_platforms.py
