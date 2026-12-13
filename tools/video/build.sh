#!/bin/bash
# Regenera docs/media/cyn-introduccion.mp4 (macOS: usa `say` con la voz Paulina; necesita ffmpeg y Pillow).
# Uso: tools/video/build.sh   — edita la narración en narr.py y las diapositivas en slides.py.
set -euo pipefail
cd "$(dirname "$0")"
HERE="$PWD"; W="$(mktemp -d)"; ( cd "$W"
  python3 "$HERE/slides.py" && python3 "$HERE/narr.py"
  for s in slide*.png; do i=${s#slide}; i=${i%.png}
    ffmpeg -y -loglevel error -loop 1 -framerate 5 -i "$s" -i "n$i.aiff" -af "apad=pad_dur=1.0" -shortest -c:v libx264 -tune stillimage -pix_fmt yuv420p -r 5 -c:a aac -b:a 128k "seg$i.mp4"
  done
  ls seg*.mp4 | sed "s/^/file '/;s/$/'/" > list.txt
  ffmpeg -y -loglevel error -f concat -safe 0 -i list.txt -c copy out.mp4 )
mv "$W/out.mp4" ../../docs/media/cyn-introduccion.mp4
echo "docs/media/cyn-introduccion.mp4 generado"
