#!/bin/bash
set -euo pipefail
rsvg-convert -w 660 -h 400 docs/brand/dmg-background.svg -o Resources/dmg-background.png
rsvg-convert -w 1320 -h 800 docs/brand/dmg-background.svg -o Resources/dmg-background@2x.png
tiffutil -cathidpicheck Resources/dmg-background.png Resources/dmg-background@2x.png -out Resources/dmg-background.tiff
