#!/bin/bash
# Adds 1 to the build number (CURRENT_PROJECT_VERSION in Config/Version.xcconfig).
set -e
cd "$(dirname "$0")/.."
N=$(sed -n 's/^CURRENT_PROJECT_VERSION = //p' Config/Version.xcconfig)
sed -i '' "s/^CURRENT_PROJECT_VERSION = .*/CURRENT_PROJECT_VERSION = $((N + 1))/" Config/Version.xcconfig
echo "Build number is now $((N + 1))"
