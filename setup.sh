#!/usr/bin/env bash
# Run once on your PC (and by the cloud build). Creates the android/ folder.
set -euo pipefail
cd "$(dirname "$0")"
flutter create --platforms=android --org com.worklog --project-name work_hours .
rm -f test/widget_test.dart
python3 tool/configure_android.py
flutter pub get
