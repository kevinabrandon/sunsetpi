#!/bin/bash

#
# triggercam.sh - triggers the raspberry pi camera if the current time is
# within the day window.
#
# Intended to be installed as a cron job every minute or even multiple times
# a minute.
#
# IMPORTANT: Please source the config.sh file before runing.
#
# USAGE: triggercam.sh [optional sleep seconds]
#  If called with the optional sleep seconds it first sleeps the given
#  number of seconds. Also, if called with the optional sleep seconds
#  it will only trigger the camera if it is within +/- one hour of sunset.
#
# Install as crontab:
#
# # First once a minute without arguments
# * * * * * . $HOME/sunsetpi/config.sh; $SUNSETPI_PATH/triggercam.sh
#
# # Next once a minute with arguments of 15, 30 and 45 seconds
# * * * * * . $HOME/sunsetpi/config.sh; $SUNSETPI_PATH/triggercam.sh 15
# * * * * * . $HOME/sunsetpi/config.sh; $SUNSETPI_PATH/triggercam.sh 30
# * * * * * . $HOME/sunsetpi/config.sh; $SUNSETPI_PATH/triggercam.sh 45
#
# # This will create a timelapse where one photo is taken every minute
# # throughout the day window, but when +/- an hour of sunset it will
# # take a photo every 15 seconds - effectively slowing the timelapse
# # down by a factor of four.
#

if [ $# -ne 0 ] ; then
  sleep $1
fi

DAY=$(date +"%Y-%m-%d")
TIME=$(date +"%H%M%S")
DATE="${DAY}_${TIME}"

# Normally we will save the data in the SUNSETPI_DATA_PATH, but since it's
# an external drive we first check that it is connected. If it is not
# connected then we save to the system disk.
if [ -d "$SUNSETPI_DATA_PATH" ]; then
  dataDir="$SUNSETPI_DATA_PATH"
else
  dataDir="$SUNSETPI_DATA_NO_MNT"
fi
rawDir="$dataDir/timelapse-raw/$DAY"
cropDir="$dataDir/timelapse-crop/$DAY"
tempDir="$dataDir/timelapse-temp/$DAY"
mp4File="$dataDir/timelapse-mp4s/$DAY.mp4"

# get the sunrise and sunset times from the python script and parse out the
# output to get the times without the colons
sunriseTime=`$SUNSETPI_PATH/solar_times.py sunrise | \
  awk {'print $NF'} | \
  awk -F ':' {'print $1 $2 $3'}`

sunsetTime=`$SUNSETPI_PATH/solar_times.py sunset | \
  awk {'print $NF'} | \
  awk -F ':' {'print $1 $2 $3'}`

# without the day's solar times every window test below would pass and the
# camera would fire all night, so stop here instead
if [ -z "$sunriseTime" ] || [ -z "$sunsetTime" ]; then
  echo "$DATE: no sunrise/sunset time for $DAY; is the ${DAY%%-*} solar table missing? (make_solar_tables.py)" >&2
  exit 1
fi

# get the hours before and after sunrise and sunset
hourBeforeSunrise=`expr $sunriseTime - 10000`
hourBeforeSunset=`expr $sunsetTime - 10000`
hourAfterSunset=`expr $sunsetTime + 10000`

echo "                DAY: $DAY"
echo "               TIME: $TIME"
echo "               DATE: $DATE"
echo "Hour Before Sunrise: $hourBeforeSunrise"
echo "            Sunrise: $sunriseTime"
echo " Hour Before Sunset: $hourBeforeSunset"
echo "             Sunset: $sunsetTime"
echo "  Hour After Sunset: $hourAfterSunset"

# check that we are inside the daytime window
if [ $TIME -gt $hourAfterSunset ] ; then
  echo "$TIME is after hours ($hourAfterSunset)"
  # The first run after the window closes comes right after the last photo
  # of the day, so this is where the day's time-lapse gets made, whatever
  # time sunset was. make_daily_timelapse.sh creates $tempDir first thing,
  # so its existence means today was already attempted (made, or failed:
  # look in logs/make_daily_timelapse.log, delete the temp dir to retry) and
  # the thousands of later runs tonight do nothing. flock keeps the four
  # copies of this script that cron starts each minute from encoding at once.
  # A day missed entirely (machine off at sunset) is made by hand:
  # make_daily_timelapse.sh YYYY-MM-DD
  if [ ! -f "$mp4File" ] && [ ! -d "$tempDir" ] && ls "$cropDir"/*.jpg >/dev/null 2>&1 ; then
    mkdir -p "$SUNSETPI_PATH/logs"
    echo "making the time-lapse for $DAY"
    flock -n "$SUNSETPI_PATH/logs/make_daily_timelapse.lock" \
      "$SUNSETPI_PATH/make_daily_timelapse.sh" "$DAY" \
      >> "$SUNSETPI_PATH/logs/make_daily_timelapse.log" 2>&1 || true
  fi
  # The previous month's recap, the same way: made once its recap mp4 is
  # missing and it has photos, so on the first evening of a month (or the
  # first evening after a gap). Its temp directory is the attempted marker.
  prevMonth=$(date -d "${DAY%-*}-01 -1 day" +"%Y-%m")
  recapFile="$dataDir/timelapse-mp4s/$prevMonth-recap.mp4"
  monthTemp="$dataDir/timelapse-temp/$prevMonth"
  if [ ! -f "$recapFile" ] && [ ! -d "$monthTemp" ] && ls -d "$dataDir/timelapse-raw/$prevMonth-"* >/dev/null 2>&1 ; then
    echo "making the recap time-lapse for $prevMonth"
    flock -n "$SUNSETPI_PATH/logs/make_monthly_timelapse.lock" \
      "$SUNSETPI_PATH/make_monthly_recap_timelapse.sh" "${prevMonth%-*}" "${prevMonth#*-}" 80 \
      >> "$SUNSETPI_PATH/logs/make_monthly_timelapse.log" 2>&1 || true
  fi
  exit 0
fi

if [ $TIME -lt $hourBeforeSunrise ] ; then
  echo "$TIME is before hours ($hourBeforeSunrise)"
  exit 0
fi

# if we were called with an argument then only trigger the camera if
# we are within an hour of sunset
if [ $# -ne 0 ] && [ $TIME -lt $hourBeforeSunset ] ; then
  echo "Within day window but outside of sunset window"
  echo "$1 $TIME $hourBeforeSunset"
  exit 0
fi

mkdir -p $rawDir
mkdir -p $cropDir

rawFile="$rawDir/$DATE.jpg"
cropFile="$cropDir/$DATE.jpg"

# Actually take the picture (capture_frame.sh: the Pi camera or an IP camera,
# SUNSETPI_CAMERA in config.sh).
$SUNSETPI_PATH/capture_frame.sh "$rawFile" || exit 1

echo $rawFile

#### This is to resize for 1440p which a raspberry pi 3 b+ is able to
#### enocde to mp4 using ffmpeg but it's occasionally runs out of memory
# convert -resize 2844x -gravity center -crop 2560x1440+0+0 $rawFile $cropFile

#### This is to resize to 1080p which a raspberry pi 3 b+ is able to
#### encode without any problems.
# convert -resize 2074x -gravity center -crop 1920x1080+0+0 $rawFile $cropFile

#### This is to resize to 2160p which must only be used on a high memory pi 4
#### (now crop_frame.sh: the video size comes from SUNSETPI_VIDEO_SIZE)
$SUNSETPI_PATH/crop_frame.sh "$rawFile" "$cropFile"

echo $cropFile
