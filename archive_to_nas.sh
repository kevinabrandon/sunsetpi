#!/bin/bash

#
# archive_to_nas.sh - copies the day's raw frames and its mp4 from the data
# drive to the archive, a mounted NAS share with the same layout
# (timelapse-raw/<day>/ and timelapse-mp4s/<day>.mp4). Does nothing unless
# SUNSETPI_ARCHIVE_PATH is set and mounted. Cropped frames and temp files are
# not archived; they are made from the raw frames.
#
# make_daily_timelapse.sh runs this for the day after the video is made (and
# uploaded). Run it by hand to catch up a day the archive was unreachable.
#
# IMPORTANT: Please source the config.sh file before running.
#
# USAGE: archive_to_nas.sh [YYYY-MM-DD]   the day to archive (default: today)
#        archive_to_nas.sh --all          every day on the data drive
#        archive_to_nas.sh --file MP4     one video (a monthly recap) into timelapse-mp4s
#

if [ -z "$SUNSETPI_ARCHIVE_PATH" ]; then
  echo "SUNSETPI_ARCHIVE_PATH is not set: not archiving"
  exit 0
fi
if ! mountpoint -q "$SUNSETPI_ARCHIVE_PATH"; then
  echo "$SUNSETPI_ARCHIVE_PATH is not mounted: not archiving" >&2
  exit 1
fi

if [ -d "$SUNSETPI_DATA_PATH" ]; then
  dataDir="$SUNSETPI_DATA_PATH"
else
  dataDir="$SUNSETPI_DATA_NO_MNT"
fi

# -rt: recurse and keep times; no owner, group or permission bits, which a
# cifs mount cannot take. -m skips the empty day directories a dead camera
# leaves behind. *~ files are captures that never finished.
opts=(-rt -m --exclude '*~' --human-readable --info=stats1)

if [ "$1" = "--file" ]; then
  echo "archiving $(basename "$2")"
  mkdir -p "$SUNSETPI_ARCHIVE_PATH/timelapse-mp4s"
  rsync -t --human-readable "$2" "$SUNSETPI_ARCHIVE_PATH/timelapse-mp4s/"
  exit $?
fi

if [ "$1" = "--all" ]; then
  echo "archiving everything on $dataDir to $SUNSETPI_ARCHIVE_PATH"
  rsync "${opts[@]}" "$dataDir/timelapse-raw/" "$SUNSETPI_ARCHIVE_PATH/timelapse-raw/"
  rsync "${opts[@]}" "$dataDir/timelapse-mp4s/" "$SUNSETPI_ARCHIVE_PATH/timelapse-mp4s/"
  exit $?
fi

DAY=${1:-$(date +"%Y-%m-%d")}
rc=0
if ls "$dataDir/timelapse-raw/$DAY"/*.jpg >/dev/null 2>&1; then
  echo "archiving the raw frames for $DAY"
  mkdir -p "$SUNSETPI_ARCHIVE_PATH/timelapse-raw"
  rsync "${opts[@]}" "$dataDir/timelapse-raw/$DAY/" "$SUNSETPI_ARCHIVE_PATH/timelapse-raw/$DAY/" || rc=$?
else
  echo "no raw frames for $DAY"
fi
if [ -f "$dataDir/timelapse-mp4s/$DAY.mp4" ]; then
  echo "archiving $DAY.mp4"
  mkdir -p "$SUNSETPI_ARCHIVE_PATH/timelapse-mp4s"
  rsync -t --human-readable "$dataDir/timelapse-mp4s/$DAY.mp4" "$SUNSETPI_ARCHIVE_PATH/timelapse-mp4s/" || rc=$?
  [ -f "$dataDir/timelapse-mp4s/$DAY.srt" ] && rsync -t "$dataDir/timelapse-mp4s/$DAY.srt" "$SUNSETPI_ARCHIVE_PATH/timelapse-mp4s/"
else
  echo "no $DAY.mp4"
fi
exit $rc
