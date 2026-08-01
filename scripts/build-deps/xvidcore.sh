#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../env.sh"
source "$(dirname "$0")/../build-static-common.sh"

NAME="xvidcore"
SRC_DIR="$SRC/$NAME"
LOG_FILE="$LOGS/$NAME-build.log"

# Xvid (GPL-2.0-or-later) has no upstream git mirror — releases are only
# published as tarballs from downloads.xvid.com. Every other dependency in
# this repo is fetched by git-fetch.sh from DEPS_LIST, but xvidcore has to be
# fetched and verified here instead, at build time, the same way the FFmpeg
# suite's own tarball is fetched in build-ffmpeg-suite.sh.
XVIDCORE_VERSION="1.3.7"
XVIDCORE_TARBALL="xvidcore-${XVIDCORE_VERSION}.tar.bz2"
XVIDCORE_URL="https://downloads.xvid.com/downloads/${XVIDCORE_TARBALL}"
# Matches the sha256 Homebrew core's xvid.rb formula pins for the same tarball.
XVIDCORE_SHA256="aeeaae952d4db395249839a3bd03841d6844843f5a4f84c271ff88f7aa1acff7"

banner_start

fetch_xvidcore_source() {
  step "Check $NAME source"

  if [ -d "$SRC_DIR" ]; then
    say "source already exists: $SRC_DIR"
    done_step "check $NAME source"
    return 0
  fi

  mkdir -p "$SRC"
  cd "$SRC"

  say "downloading $XVIDCORE_URL"
  curl -fL -o "$XVIDCORE_TARBALL" "$XVIDCORE_URL"

  say "verifying sha256"
  echo "$XVIDCORE_SHA256  $XVIDCORE_TARBALL" | shasum -a 256 -c -

  say "extracting $XVIDCORE_TARBALL"
  tar -xjf "$XVIDCORE_TARBALL"

  if [ ! -d "$SRC_DIR" ]; then
    fail_step "xvidcore source extraction failed: $SRC_DIR not found"
    exit 1
  fi

  rm -f "$XVIDCORE_TARBALL"

  done_step "check $NAME source"
}

fetch_xvidcore_source

BUILD_DIR="$SRC_DIR/build/generic"

echo "==> Building $NAME (configure)"
echo "Source : $BUILD_DIR"
echo "Prefix : $PREFIX"
echo "Log    : $LOG_FILE"

require_file "$BUILD_DIR/configure" "xvidcore configure script not found"

mkdir -p "$LOGS"
cd "$BUILD_DIR"

step "clean previous build state"
say "make distclean (ignore errors if tree is fresh)"
make distclean >/dev/null 2>&1 || true

log_build_env "$LOG_FILE"

step "configuring static-only build"
# --disable-shared skips the dylib link step entirely, which is what needs
# the -flat_namespace patch on modern Xcode toolchains (see Homebrew's
# xvid.rb formula). We only need the static archive, so we sidestep it.
run_with_heartbeat "configure $NAME" "$LOG_FILE" \
  env \
    CC="$CC" \
    CFLAGS="$CFLAGS" \
    LDFLAGS="$LDFLAGS" \
    ./configure \
      --prefix="$PREFIX" \
      --disable-assembly \
      --disable-shared
done_step "configure"

step "running make"
run_with_heartbeat "build $NAME" "$LOG_FILE" \
  make
done_step "build"

step "running make install"
run_with_heartbeat "install $NAME" "$LOG_FILE" \
  make install
done_step "install"

remove_one_la "$PREFIX/lib/libxvidcore.la"

step "verify installed files"
find "$PREFIX/lib" -maxdepth 1 -name 'libxvidcore*' -print | sort
find "$PREFIX/include" -maxdepth 1 -name 'xvid.h' -print | sort

require_file "$PREFIX/lib/libxvidcore.a" "static library not found"
require_file "$PREFIX/include/xvid.h" "header not found"

begin_final_verify
print_verified_file "$PREFIX/lib/libxvidcore.a"
print_verified_file "$PREFIX/include/xvid.h"

banner_end
