#!/bin/bash

#
# crop_frame.sh - makes the video frame CROP from the camera frame RAW at
# SUNSETPI_VIDEO_SIZE (default 3840x2160). A frame already that size is kept as
# it is; a larger frame is center-cropped, as this project always did with the
# HQ camera's 4056x3040; a smaller one (a 1440p stream for a 4K video) is scaled
# to fill the size and then cropped. Used by trigger_cam.sh and the monthly
# recap.
#
# USAGE: crop_frame.sh RAW CROP
#

raw=$1
crop=$2
size=${SUNSETPI_VIDEO_SIZE:-3840x2160}
w=${size%x*}
h=${size#*x}
read rw rh < <(identify -format '%w %h\n' "$raw" 2>/dev/null)
if [ -z "$rw" ]; then
  echo "crop_frame.sh: $raw is not an image" >&2
  exit 1
fi
if [ "$rw" = "$w" ] && [ "$rh" = "$h" ]; then
  cp "$raw" "$crop"
elif [ "$rw" -ge "$w" ] && [ "$rh" -ge "$h" ]; then
  convert -gravity center -crop "${size}+0+0" +repage "$raw" "$crop"
else
  convert "$raw" -resize "${size}^" -gravity center -crop "${size}+0+0" +repage "$crop"
fi
