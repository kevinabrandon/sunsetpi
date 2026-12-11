#!/bin/bash

#
# A script that makes a monthly recap video and uploads it to youtube.
#
# Intended to be called as a cron job in the early hours of the first day of each month
#
# usage: make-monthly-recap-timelapse.sh [year] [month]
#   If called with no arguments it makes the most recent complete month
#
# IMPORTANT: be sure to source $SUNSETPI_PATH/config.sh before calling.
#
# 1. Gets a list of all the raw images for time lapse
# 2. Crops and renames the images to have sequential file names.
# 2. Creates a title sequence with the date and music info.
# 3. Create the timelapse sequence.
# 4. Join the title with the timelapse.
# 5. Calculate the length of the timelapse and cut the music to length with
#    a fade out filter.
# 6. Join the music with the video and save it in the output directory.
# 7. Upload the video to YouTube.
#

# get a list of all the images for the timelapse
# if there are 3 arguments assume they're [year] [month] [nPicsPerDay]
# if no arguments assume it's the previous month with 80 pics per day
if [ $# -eq 3 ]; then
  allPics=`$SUNSETPI_PATH/list_monthly_recap.py $1 $2 $3`
  year=$1
  month=$(printf "%02d" "${2#0}")   # 8 and 08 both name 2026-08-recap.mp4
else
  allPics=`$SUNSETPI_PATH/list_monthly_recap.py`
  year=`$SUNSETPI_PATH/previous_month.py year`
  month=`$SUNSETPI_PATH/previous_month.py month`
fi

# directories
cropDir="$SUNSETPI_DATA_PATH/timelapse-crop/$year-$month"
tempDir="$SUNSETPI_DATA_PATH/timelapse-temp/$year-$month"
outDir="$SUNSETPI_DATA_PATH/timelapse-mp4s"

mkdir -p "$tempDir"
mkdir -p "$cropDir"
mkdir -p "$outDir"

# the temp and output file names
titleImg="$SUNSETPI_DATA_PATH/title-image.jpg"
titleFile="$tempDir/recap-title.mp4"
timeLapseFile="$tempDir/recap-timelapse.mp4"
fullVidNoAudio="$tempDir/recap-fullVidNoAudio.mp4"
outFile="$outDir/$year-$month-recap.mp4"

# crop the raw files to size and store them in the cropDir
if [ -z "$allPics" ]; then
  echo "$year-$month: no photos to recap" >&2
  exit 1
fi
# crop every picture at once, as many at a time as there are cores
echo "cropping $(echo "$allPics" | wc -l) photos into $cropDir"
export SUNSETPI_PATH SUNSETPI_VIDEO_SIZE
echo "$allPics" | xargs -P "$(nproc 2>/dev/null || echo 2)" -I{} sh -c '"$SUNSETPI_PATH"/crop_frame.sh "$1" "'"$cropDir"'/$(basename "$1")"' _ {}

# the weather (weather.py): a subtitle file next to the recap with each day's
# high, low and rain, uploaded with it as a caption track. Empty days are skipped.
titleSeconds=6
subtitleFile="$outDir/$year-$month-recap.srt"
rm -f "$subtitleFile"
$SUNSETPI_PATH/weather.py monthly-captions "$year" "$month" "$cropDir" "$subtitleFile" "$titleSeconds"

# rename all the images in the crop dir to be sequential numbers:
cd "$cropDir" || { echo "$year-$month: no $cropDir" >&2; exit 1; }
a=1
for i in *.jpg; do
  new=$(printf "%04d.jpg" "$a")
  mv -i -- "$i" "$new"
  let a=a+1
done

# get the daily music path and info
musicPath=`$SUNSETPI_PATH/monthly_music.py path $month`
musicInfo=`$SUNSETPI_PATH/monthly_music.py info $month`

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

subtitleText=$(drawtext_text "${SUNSETPI_MONTHLY_SUBTITLE//\{month\}/"$(date --date="$year-$month-01" +"%B %Y")"}")
subtitleSize=$(printf "%.0f" "$(echo "108 * $fontScale" | bc)")

musicTitleText="Music\: $musicInfo"
musicTitleSize=$(printf "%.0f" "$(echo "74 * $fontScale" | bc)")

fontfile="fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
zoompan="zoompan=x='(iw-iw/zoom)/2':y='(ih-ih/zoom)/2':z='zoom+0.0015':d=$frameRate*$titleSeconds:s=$size"
fade="fade=out:$frameRate*$titleFadeStart:$frameRate*$titleFadeDuration"
title="drawtext=$fontfile: text='$titleText': fontcolor=white: fontsize=$titleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-text_h)/3"
subtitle="drawtext=$fontfile: text='$subtitleText': fontcolor=white: fontsize=$subtitleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-text_h)*2/3"
musicTitle="drawtext=$fontfile: text='$musicTitleText': fontcolor=white: fontsize=$musicTitleSize: box=1: boxcolor=black@$boxAlpha: boxborderw=$boxBorder: x=(w-text_w)/2: y=(h-text_h)*4/5"

echo "Title image: $titleImg"

ffmpeg -nostdin \
  -i "$titleImg" \
  -filter_complex "$zoompan, $fade, $title, $subtitle, $musicTitle" \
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

# the recap goes to the archive, then the month's frames are pruned to the
# ones the multi-year time-lapses need (see prune_frames.py)
if [ "${SUNSETPI_UPLOAD:-0}" = "1" ]; then
  $SUNSETPI_PATH/upload_monthly_timelapse.sh "$year" "$month"
fi
$SUNSETPI_PATH/archive_to_nas.sh --file "$outFile"
[ -s "$subtitleFile" ] && $SUNSETPI_PATH/archive_to_nas.sh --file "$subtitleFile"
if [ "${SUNSETPI_PRUNE:-0}" = "1" ]; then
  $SUNSETPI_PATH/prune_frames.py --tier 2 "$year-$month"
fi

