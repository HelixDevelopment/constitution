sudo apt-get install ImageMagick

magick helix-seal-v2.png \
  -fill none -draw 'alpha 0,0 floodfill' \
  -trim +repage \
  -resize 2048x2048 -gravity center -extent 2048x2048 -background none \
  helix-seal-transparent.png

# Provera na tamnoj podlozi:
magick helix-seal-transparent.png -background '#0d1117' -flatten check.png && eog check.png