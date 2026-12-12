#!/bin/bash

#
# A script that makes the daily timelapse video and uploads it to youtube.
#
# Intended to be called by a cron job after the day window.
#
# IMPORTANT: be sure to source $SUNSETPI_PATH/config.sh before calling.
#
# 1. Renames all the images to have sequential file names.
# 2. Creates a title sequence with the date and music info.
# 3. Create the timelapse sequence.
# 4. Join the title with the timelapse.
# 5. Calculate the length of the timelapse and cut the music to length with
#    a fade out filter.
# 6. Join the music with the video and save it in the output directory.
# 7. Upload the video to YouTube.
#

# USAGE: make_daily_timelapse.sh [YYYY-MM-DD]  (default: today)
DAY=${1:-$(date +"%Y-%m-%d")}
dayOfMonth=$(date -d "$DAY" +"%-d")

# check to see if the external drive is connected
if [ -d "$SUNSETPI_DATA_PATH" ]; then
  cropDir="$SUNSETPI_DATA_PATH/timelapse-crop/$DAY"
  tempDir="$SUNSETPI_DATA_PATH/timelapse-temp/$DAY"
  outDir="$SUNSETPI_DATA_PATH/timelapse-mp4s/"
  titleImg="$SUNSETPI_DATA_PATH/title-image.jpg"
else
  cropDir="$SUNSETPI_DATA_NO_MNT/timelapse-crop/$DAY"
  tempDir="$SUNSETPI_DATA_NO_MNT/timelapse-temp/$DAY"
  outDir="$SUNSETPI_DATA_NO_MNT/timelapse-mp4s/"
  titleImg="$SUNSETPI_DATA_NO_MNT/title-image.jpg"
fi

mkdir -p "$tempDir"
mkdir -p "$outDir"

# the temp and output file names
titleFile="$tempDir/title.mp4"
timeLapseFile="$tempDir/timelapse.mp4"
fullVidNoAudio="$tempDir/fullVidNoAudio.mp4"
outFile="$outDir/$DAY.mp4"

# rename all the images in the crop dir to be sequential numbers:
# Without this guard a missing day would leave us in cron's working
# directory, renaming whatever *.jpg it finds there.
cd "$cropDir" || { echo "$DAY: no frames in $cropDir" >&2; exit 1; }
if ! ls *.jpg >/dev/null 2>&1; then
  echo "$DAY: no frames in $cropDir" >&2
  exit 1
fi
# the day's weather (weather.py): a subtitle file next to the mp4, uploaded
# with it as a caption track, and a line for the title. Both are left out
# when there is no weather.
titleSeconds=6
subtitleFile="$outDir/$DAY.srt"
rm -f "$subtitleFile"
$SUNSETPI_PATH/weather.py fetch "$DAY"
$SUNSETPI_PATH/weather.py captions "$DAY" "$cropDir" "$subtitleFile" "$titleSeconds"
weatherText=`$SUNSETPI_PATH/weather.py summary "$DAY"`

a=1
for i in *.jpg; do
  new=$(printf "%04d.jpg" "$a")
  mv -i -- "$i" "$new"
  let a=a+1
done

# get the daily music path and info
musicPath=`$SUNSETPI_PATH/daily_music.py path $dayOfMonth`
musicInfo=`$SUNSETPI_PATH/daily_music.py info $dayOfMonth`

# make title
frameRate=25
titleFadeDuration=1
titleFadeStart=`expr $titleSeconds - $titleFadeDuration`

size=${SUNSETPI_VIDEO_SIZE:-3840x2160}
# the font sizes below were chosen for 2160p; scale them to the video height
fontScale=$(echo "scale=4; ${size#*x} / 2160" | bc)
boxBorder=15
boxAlpha=0.25

# the title card's text goes through ffmpeg's drawtext, where : and \ are special
drawtext_text() { local t=${1//\\/\\\\}; t=${t//:/\\:}; printf '%s' "${t//\'/$'\u2019'}"; }
titleText=$(drawtext_text "$SUNSETPI_TITLE")
titleSize=$(printf "%.0f" "$(echo "144 * $fontScale" | bc)")

subtitleText=`date -d "$DAY" +"%A, %B %-d, %Y"`
subtitleSize=$(printf "%.0f" "$(echo "108 * $fontScale" | bc)")

musicTitleText="Music\: $musicInfo"
musicTitleSize=$(printf "%.0f" "$(echo "74 * $fontScale" | bc)")

fontfile="fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
zoompan="zoompan=x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':z='zoom+0.0015':d=$frameRate*$titleSeconds:s=$size"
fade="fade=out:$frameRate*$titleFadeStart:$frameRate*$titleFadeDuration"
title="drawtext=$fontfile: text='$titleText': fontcolor=white: fontsize=$titleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-text_h)/3"
subtitle="drawtext=$fontfile: text='$subtitleText': fontcolor=white: fontsize=$subtitleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-text_h)*2/3"
musicTitle="drawtext=$fontfile: text='$musicTitleText': fontcolor=white: fontsize=$musicTitleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-text_h)*4/5"
# the weather line sits under the date, and is left out when there is none
weatherTitle=""
if [ -n "$weatherText" ]; then
  weatherTitle=", drawtext=$fontfile: text='$weatherText': fontcolor=white: fontsize=$musicTitleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-$subtitleSize)*2/3+$subtitleSize+2*$boxBorder+12"
fi

echo "Title image: $titleImg"

ffmpeg -nostdin \
  -i "$titleImg" \
  -filter_complex "$zoompan, $fade, $title, $subtitle, $musicTitle$weatherTitle" \
  -c:v libx264 \
  -pix_fmt yuv420p \
  "$titleFile"
echo "$titleFile"

# make timelapse
ffmpeg -nostdin \
  -start_number 1 \
  -i %04d.jpg \
  -c:v libx264 \
  -pix_fmt yuv420p \
  "$timeLapseFile"
echo "$timeLapseFile"

# join title/timelpase
echo "file '$titleFile'" > vidlist.txt
echo "file '$timeLapseFile'" >> vidlist.txt
ffmpeg -nostdin \
  -f concat \
  -safe 0 \
  -i vidlist.txt \
  -c copy \
  "$fullVidNoAudio"
echo "$fullVidNoAudio"

# get length of final file
vidLen=`ffprobe \
  -v error \
  -show_entries format=duration \
  -of default=noprint_wrappers=1:nokey=1 \
  $fullVidNoAudio`
echo "$fullVidNoAudio is $vidLen seconds"

# audio fade the music
audioFadeOut=3.0
fadeOutStart=`python3 -c "print($vidLen-$audioFadeOut)"`
echo "Audio fade out begins at $audioFadeOut seconds before the end of the video: $fadeOutStart"
ffmpeg -nostdin \
  -i "$fullVidNoAudio" \
  -i "$musicPath" \
  -af afade=t=out:st=${fadeOutStart}:d=${audioFadeOut} \
  -c:v copy \
  -map 0:v:0 \
  -map 1:a:0 \
  -shortest \
  "$outFile"
echo "$outFile"

# upload the mp4 to youtube:
if [ "${SUNSETPI_UPLOAD:-1}" = "1" ]; then
  $SUNSETPI_PATH/upload_daily_timelapse.sh "$DAY"
else
  echo "SUNSETPI_UPLOAD is not 1: not uploading $outFile"
fi

$SUNSETPI_PATH/archive_to_nas.sh "$DAY"

if [ "${SUNSETPI_PRUNE:-0}" = "1" ]; then
  $SUNSETPI_PATH/prune_frames.py --tier 1 "$DAY"
  # and the archive's copy of the day, to the same frames, when asked; the
  # archive is never pruned further than this
  if [ "${SUNSETPI_PRUNE_ARCHIVE:-0}" = "1" ] && [ -n "$SUNSETPI_ARCHIVE_PATH" ] && mountpoint -q "$SUNSETPI_ARCHIVE_PATH"; then
    $SUNSETPI_PATH/prune_frames.py --tier 1 --no-archive-check --data "$SUNSETPI_ARCHIVE_PATH" "$DAY"
  fi
fi


