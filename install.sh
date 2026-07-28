#!/bin/sh
# thisway installer — downloads the latest release binary for this OS/arch,
# verifies its SHA-256 checksum, and installs it to /usr/local/bin/thisway.
#
#   curl -fsSL https://raw.githubusercontent.com/ijasonwhite/thisway-lb/main/install.sh | sh
#
# Override the install directory with:  BINDIR=/somewhere sh install.sh
set -eu

REPO="ijasonwhite/thisway-lb"
BINDIR="${BINDIR:-/usr/local/bin}"
NAME="thisway"

os=$(uname -s | tr '[:upper:]' '[:lower:]')
arch=$(uname -m)
case "$arch" in
  x86_64|amd64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo "unsupported architecture: $arch" >&2; exit 1 ;;
esac
case "$os" in
  linux) asset="thisway-linux-$arch" ;;
  darwin) asset="thisway-darwin-$arch" ;;
  *) echo "unsupported OS: $os (Windows users: download the .exe from the Releases page)" >&2; exit 1 ;;
esac

base="https://github.com/$REPO/releases/latest/download"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "Downloading $asset ..."
curl -fsSL "$base/$asset" -o "$tmp/$NAME"
curl -fsSL "$base/CHECKSUMS.txt" -o "$tmp/CHECKSUMS.txt"

echo "Verifying checksum ..."
want=$(grep " $asset\$" "$tmp/CHECKSUMS.txt" | awk '{print $1}')
if [ -z "$want" ]; then echo "no checksum found for $asset" >&2; exit 1; fi
if command -v sha256sum >/dev/null 2>&1; then
  got=$(sha256sum "$tmp/$NAME" | awk '{print $1}')
else
  got=$(shasum -a 256 "$tmp/$NAME" | awk '{print $1}')
fi
if [ "$want" != "$got" ]; then
  echo "checksum mismatch!  want $want  got $got" >&2; exit 1
fi

chmod +x "$tmp/$NAME"
if [ -w "$BINDIR" ]; then
  mv "$tmp/$NAME" "$BINDIR/$NAME"
else
  echo "Installing to $BINDIR (needs sudo) ..."
  sudo mv "$tmp/$NAME" "$BINDIR/$NAME"
fi

echo "Installed: $("$BINDIR/$NAME" -version)"
echo "Next: create /etc/thisway/config.json (see config.example.json) and run '$NAME -config /etc/thisway/config.json'."
