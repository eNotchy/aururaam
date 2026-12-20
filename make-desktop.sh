#!/usr/bin/env bash
#
# Build aururaam.desktop from aururaam.scm.
# The desktop entry's Exec line carries the whole script, base64-encoded.
#
# Usage: make-desktop.sh [SCRIPT.scm [OUTPUT.desktop]]
#
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
source_file="${1:-$here/aururaam.scm}"
output_file="${2:-$here/aururaam.desktop}"

[[ -r "$source_file" ]] || { printf 'Cannot read: %s\n' "$source_file" >&2; exit 1; }
command -v base64 >/dev/null || { printf 'base64 not found\n' >&2; exit 1; }

payload="$(base64 -w0 -- "$source_file")"

cat >"$output_file" <<DESKTOP
[Desktop Entry]
Type=Application
Version=1.5
Name=Aururaam
Comment=GUI helpers for command-line tools: share a folder over HTTP, download files, extract archives
Comment[es]=Interfaz gráfica para herramientas de línea de comandos: compartir carpetas por HTTP, descargar y extraer archivos
Comment[ja]=コマンドラインツールのGUI：HTTPでフォルダを共有、ファイルのダウンロード、アーカイブの展開
Icon=utilities-terminal
Categories=Utility;
Terminal=false
StartupNotify=false
# The whole program is the Guile script aururaam.scm, base64-encoded in Exec.
# To read it back:
#   sed -n 's/^Exec=sh -c "echo \([^ ]*\) .*/\1/p' aururaam.desktop | base64 -d
Exec=sh -c "echo $payload | base64 -d | guile --no-auto-compile -s /dev/stdin"
DESKTOP

chmod +x "$output_file"
printf 'Wrote %s (%s bytes)\n' "$output_file" "$(wc -c <"$output_file")"
