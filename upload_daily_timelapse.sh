#!/bin/bash

# A simple script that finds today's timelapse and uploads it to youtube.

# USAGE: upload_daily_timelapse.sh [YYYY-MM-DD]  (default: today)
DAY=${1:-$(date +"%Y-%m-%d")}

if [ -d "$SUNSETPI_DATA_PATH" ]; then
  timelapseFile="$SUNSETPI_DATA_PATH/timelapse-mp4s/$DAY.mp4"
else
  timelapseFile="$SUNSETPI_DATA_NO_MNT/timelapse-mp4s/$DAY.mp4"
fi

sunriseTime=`$SUNSETPI_PATH/solar_times.py sunrise $DAY | \
  awk {'print $NF'} | \
  awk -F ':' {'printf "%s:%s", $1, $2'}`

noonTime=`$SUNSETPI_PATH/solar_times.py noon $DAY | \
  awk {'print $NF'} | \
  awk -F ':' {'printf "%s:%s", $1, $2'}`

sunsetTime=`$SUNSETPI_PATH/solar_times.py sunset $DAY | \
  awk {'print $NF'} | \
  awk -F ':' {'printf "%s:%s", $1, $2'}`

humanReadableDate=`date -d "$DAY" +"%A, %B %-d, %Y"`
musicInfo=`$SUNSETPI_PATH/daily_music.py info $(date -d "$DAY" +"%-d")`
# the title and description are the templates in config.sh with the words filled in
fill() {
  local t=$1
  t=${t//\{date\}/"$humanReadableDate"}; t=${t//\{day\}/"$DAY"}
  t=${t//\{source\}/"$SUNSETPI_CAPTURE_DESCRIPTION"}; t=${t//\{project\}/"$SUNSETPI_PROJECT_URL"}
  t=${t//\{sunrise\}/"$sunriseTime"}; t=${t//\{noon\}/"$noonTime"}; t=${t//\{sunset\}/"$sunsetTime"}
  printf '%s' "${t//\{music\}/"$musicInfo"}"
}
title=$(fill "$SUNSETPI_DAILY_YOUTUBE_TITLE")
desc=$(fill "$SUNSETPI_DAILY_YOUTUBE_DESCRIPTION")

source $HOME/youtube/bin/activate

echo "$timelapseFile"

uploadOutput=$(python $SUNSETPI_PATH/upload_video.py \
   --file "$timelapseFile" \
   --title "$title" \
   --description "$desc" \
   --keywords "$SUNSETPI_YOUTUBE_TAGS" \
   --privacyStatus public | tee /dev/stderr)
videoId=$(echo "$uploadOutput" | sed -n "s/^Video id '\([^']*\)' was successfully uploaded.*/\1/p")

# the weather captions (weather.py), as a caption track the viewer can turn on
subtitleFile="${timelapseFile%.mp4}.srt"
if [ -n "$videoId" ] && [ -s "$subtitleFile" ]; then
  python $SUNSETPI_PATH/upload_captions.py --video-id "$videoId" --file "$subtitleFile" --name Weather
fi

deactivate
