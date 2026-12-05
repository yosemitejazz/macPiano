#!/bin/bash
# Regenerates macPiano.xcodeproj from project.yml (needs XcodeGen: brew install xcodegen).
set -e
cd "$(dirname "$0")/.."
xcodegen generate
