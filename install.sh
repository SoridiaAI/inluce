#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local/bin}"

mkdir -p "$PREFIX"
cp -f "$SCRIPT_DIR/inluce" "$PREFIX/inluce"
chmod 755 "$PREFIX/inluce"

echo "Inluce v0.1.0 installed to $PREFIX/inluce"
case ":$PATH:" in
  *":$PREFIX:"*) ;;
  *) echo "Add $PREFIX to PATH: export PATH=\"$PREFIX:\$PATH\"" ;;
esac
echo "Check with: inluce --help"
