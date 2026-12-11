#!/bin/bash

#
# upload_monthly_timelapse.sh - uploads a month's recap time-lapse to YouTube,
# with its weather captions when there are any (weather.py).
#
# IMPORTANT: Please source the config.sh file before running.
#
# USAGE: upload_monthly_timelapse.sh [YEAR MONTH]   (default: the previous month)
#

if [ $# -eq 2 ]; then
  year=$1
  month=$(printf "%02d" "${2#0}")
else
  year=`$SUNSETPI_PATH/previous_month.py year`
  month=`$SUNSETPI_PATH/previous_month.py month`
fi

if [ -d "$SUNSETPI_DATA_PATH" ]; then
  timelapseFile="$SUNSETPI_DATA_PATH/timelapse-mp4s/$year-$month-recap.mp4"
else
  timelapseFile="$SUNSETPI_DATA_NO_MNT/timelapse-mp4s/$year-$month-recap.mp4"
fi
subtitleFile="${timelapseFile%.mp4}.srt"

monthName=`date --date="$year-$month-01" +"%B %Y"`
musicInfo=`$SUNSETPI_PATH/monthly_music.py info $month`

# the title and description are the templates in config.sh with the words filled in
fill() {
  local t=$1
  t=${t//\{month\}/"$monthName"}; t=${t//\{source\}/"$SUNSETPI_CAPTURE_DESCRIPTION"}
  t=${t//\{project\}/"$SUNSETPI_PROJECT_URL"}
  printf '%s' "${t//\{music\}/"$musicInfo"}"
}
title=$(fill "$SUNSETPI_MONTHLY_YOUTUBE_TITLE")
desc=$(fill "$SUNSETPI_MONTHLY_YOUTUBE_DESCRIPTION")

source $HOME/youtube/bin/activate

echo "$timelapseFile"

uploadOutput=$(python $SUNSETPI_PATH/upload_video.py \
   --file "$timelapseFile" \
   --title "$title" \
   --description "$desc" \
   --keywords "$SUNSETPI_YOUTUBE_TAGS, recap" \
   --privacyStatus public | tee /dev/stderr)
videoId=$(echo "$uploadOutput" | sed -n "s/^Video id '\([^']*\)' was successfully uploaded.*/\1/p")

if [ -n "$videoId" ] && [ -s "$subtitleFile" ]; then
  python $SUNSETPI_PATH/upload_captions.py --video-id "$videoId" --file "$subtitleFile" --name Weather
fi

deactivate
