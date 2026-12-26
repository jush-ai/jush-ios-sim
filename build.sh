#!/bin/bash
#
# Builds jush-ios-sim.tar.zst, the archive jush-mobile carries: the helper, the
# stub frameworks it loads from beside itself, idb's guest bridge, and Jush's
# and idb's licenses.
#
#   ./build.sh [<output directory, out/ by default>]
#
# Needs an Apple silicon Mac with Xcode, its iOS platform, and zstd. The
# downloads and the builds stay under .build/, so a second run is quick.

set -euo pipefail

# idb's source, whose guest bridge this builds. Package.swift links the
# libraries of the same release.
readonly IDB_VERSION=1.7.6
readonly IDB_SHA256=f8fe969e067c55cc5a5fa6a43a231c45697fec1df343c689e1263968a041386f
# XcodeGen, which writes the bridge's Xcode project from its project.yml.
readonly XCODEGEN_VERSION=2.49.1
readonly XCODEGEN_SHA256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
# The bridge's name in the archive's Resources/, where idb looks for it beside
# the helper.
readonly BRIDGE=SimulatorFrameworkBridge-iOS

#######################################
# Downloads a pinned file once.
# Arguments:
#   The URL, the file to write, and the SHA-256 it must have.
#######################################
fetch() {
  local url="$1" file="$2" sha256="$3"
  if [[ -f "${file}" ]] && shasum -a 256 -c - <<< "${sha256}  ${file}" > /dev/null 2>&1; then
    return
  fi
  curl --fail --location --silent --show-error --retry 5 --retry-all-errors \
    --output "${file}.part" "${url}"
  shasum -a 256 -c - <<< "${sha256}  ${file}.part" > /dev/null
  mv "${file}.part" "${file}"
}

main() {
  local package output
  package="$(cd "$(dirname "$0")" && pwd)"
  mkdir -p "${1:-${package}/out}"
  output="$(cd "${1:-${package}/out}" && pwd)"
  local work="${package}/.build/archive"
  mkdir -p "${work}"

  # Unpacked anew each time: a partial source would build another bridge.
  local idb="${work}/idb-${IDB_VERSION}"
  fetch "https://github.com/facebook/idb/archive/refs/tags/v${IDB_VERSION}.tar.gz" \
    "${work}/idb.tar.gz" "${IDB_SHA256}"
  rm -rf "${idb}"
  tar -xzf "${work}/idb.tar.gz" -C "${work}"
  local xcodegen="${work}/xcodegen-${XCODEGEN_VERSION}"
  fetch "https://github.com/yonaskolb/XcodeGen/releases/download/${XCODEGEN_VERSION}/xcodegen.zip" \
    "${work}/xcodegen.zip" "${XCODEGEN_SHA256}"
  rm -rf "${xcodegen}"
  ditto -x -k "${work}/xcodegen.zip" "${xcodegen}"

  # The bridge, which runs inside the simulator.
  (cd "${idb}/SimulatorFrameworkBridge" \
    && "${xcodegen}/xcodegen/bin/xcodegen" generate --quiet --spec project.yml)
  xcodebuild -project "${idb}/SimulatorFrameworkBridge/SimulatorFrameworkBridge.xcodeproj" \
    -scheme "${BRIDGE}" -sdk iphonesimulator -configuration Release \
    -derivedDataPath "${work}/bridge" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO -quiet build

  # The helper. The stub frameworks are beside it: Swift 6.2's packages looked
  # there by default and Swift 6.4's do not, so the build says it.
  local -a swift=(build -c release --arch arm64 --package-path "${package}"
    -Xlinker -rpath -Xlinker @executable_path)
  swift "${swift[@]}"
  local products
  products="$(swift "${swift[@]}" --show-bin-path)"

  local staging="${work}/staging"
  rm -rf "${staging}"
  mkdir -p "${staging}/Resources"
  cp "${products}/jush-ios-sim" "${staging}/"
  codesign --force --sign - "${staging}/jush-ios-sim"
  # Their symlinks are kept.
  local framework
  for framework in "${products}"/*.framework; do
    ditto "${framework}" "${staging}/$(basename "${framework}")"
  done
  # It keeps the signature its build gives it.
  ditto "${work}/bridge/Build/Products/Release-iphonesimulator/${BRIDGE}" \
    "${staging}/Resources/${BRIDGE}"
  cp "${package}/LICENSE-idb" "${package}/LICENSE" "${staging}/"

  # Without the Mac's own metadata, which tar would add as ._ files.
  COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata --format ustar --uid 0 --gid 0 \
    -cf - -C "${staging}" . | zstd -19 --quiet --force -o "${output}/jush-ios-sim.tar.zst"
  (cd "${output}" && shasum -a 256 jush-ios-sim.tar.zst | tee SHA256SUMS)
}

main "$@"
