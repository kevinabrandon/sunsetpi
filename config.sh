#!/bin/bash

# config.sh - The main configuration for the sunsetpi project.

# SUNSETPI_PATH is the path to where the project is installed. A checkout
# somewhere else sets SUNSETPI_PATH before sourcing this file (a crontab can
# set it at the top: SUNSETPI_PATH=/home/me/src/sunsetpi).
export SUNSETPI_PATH=${SUNSETPI_PATH:-$HOME/sunsetpi}

# SUNSETPI_DATA is the path to where the timelapse data is stored. Typically
# this should be on an external hard drive. The project will create three
# top level directories here:
#   timelapse-raw, timelapse-resized, and timelapse-mp4s
export SUNSETPI_DATA_PATH=/mnt/sunsetpi

# SUNSETPI_DATA_NO_MNT is used when the SUNSETPI_DATA_PATH is not found (if
# the external drive is not available). Files stored in this directory will be
# cleared daily to prevent filling up the system disk.
export SUNSETPI_DATA_NO_MNT=$HOME

# YOUTUBE_CLIENT_SECRET_PATH is the path to the google api client secret json
# for the youtube upload.
export YOUTUBE_CLIENT_SECRET_PATH=$SUNSETPI_PATH/client_secrets.json

# SUNSETPI_VIDEO_SIZE is the frame and video size (WxH). The HQ camera's
# 4056x3040 is center-cropped to it; an IP camera's frame is scaled to fill
# it and then cropped.
export SUNSETPI_VIDEO_SIZE=3840x2160

# The words on the videos and on YouTube. The title card shows SUNSETPI_TITLE,
# then the date (the daily), the month (SUNSETPI_MONTHLY_SUBTITLE) or the
# long-term time-lapse's name (SUNSETPI_YEARLY_SUBTITLE), the day's weather
# and the music credit. The YouTube titles and descriptions are templates;
# these words are filled in at upload time:
#   {date}     Thursday, December 10, 2026     {day}    2026-12-10
#   {month}    December 2026                   {source} SUNSETPI_CAPTURE_DESCRIPTION
#   {sunrise} {noon} {sunset}  the day's times  {music}  the track and artist
#   {project}  SUNSETPI_PROJECT_URL            {type} {delta}  the yearly's arguments
export SUNSETPI_TITLE="Nipomo Sunset Pi"
export SUNSETPI_CAPTURE_DESCRIPTION="a Raspberry Pi 4 in Nipomo, CA"
export SUNSETPI_PROJECT_URL="https://github.com/kevinabrandon/sunsetpi"
export SUNSETPI_YOUTUBE_TAGS="Raspberry pi, timelapse, sunset, sunsetpi"
export SUNSETPI_DAILY_YOUTUBE_TITLE="Daily Time-Lapse {day}"
export SUNSETPI_DAILY_YOUTUBE_DESCRIPTION="Daily time-lapse for {date}.
Captured, processed, encoded, and uploaded automatically from {source}.
Sunrise was at {sunrise}, solar noon at {noon}, and sunset at {sunset}.
The time-lapse begins 1 hour before sunrise and ends 1 hour after sunset. Photos are taken once per minute until an hour before sunset, then every 15 seconds until the end. The photos are played back at 25fps.
Turn on the captions for the time, temperature, wind and rain through the day.
Music: {music} from the YouTube Audio Library
See {project} for implementation details."
export SUNSETPI_MONTHLY_SUBTITLE="Recap Time-lapse for {month}"
export SUNSETPI_MONTHLY_YOUTUBE_TITLE="Monthly Recap Time-Lapse {month}"
export SUNSETPI_MONTHLY_YOUTUBE_DESCRIPTION="Recap time-lapse for {month}: about three seconds from each day, from an hour before sunrise to an hour after sunset.
Captured, processed, encoded, and uploaded automatically from {source}.
Turn on the captions for each day's high, low and rain.
Music: {music} from the YouTube Audio Library
See {project} for implementation details."
export SUNSETPI_YEARLY_SUBTITLE="{type} {delta} time-lapse"

# SUNSETPI_ARCHIVE_PATH is a mounted NAS share to copy each day's raw frames
# and mp4 to after the time-lapse is made (archive_to_nas.sh); empty for no
# archive.
export SUNSETPI_ARCHIVE_PATH=

# SUNSETPI_PRUNE is 1 to delete the frames a day no longer needs once its
# video (and, later, its month's recap) is made; see prune_frames.py. For the
# multi-year time-lapses it keeps the frame nearest each of these offsets, in
# minutes from solar noon and from sunset: 12 frames a day.
export SUNSETPI_PRUNE=0
# SUNSETPI_PRUNE_ARCHIVE is 1 to prune the archive's copy of each day too,
# right after the local prune and to the same 80 + 12 frames, so the archive
# stays small enough to back up offsite. The month's recap prune never
# touches the archive: a day there always keeps what its recap needs.
export SUNSETPI_PRUNE_ARCHIVE=0
export SUNSETPI_KEEP_NOON=0
export SUNSETPI_KEEP_SUNSET=-30,-20,-15,-10,-5,0,5,10,15,20,30

# Weather for the captions and the title line, from an Ambient Weather station
# through ambientweather.net (see weather.py). SUNSETPI_WEATHER is "ambient" or
# "none"; with the keys missing or the service down the video is made without.
export SUNSETPI_WEATHER=none
export SUNSETPI_AMBIENT_APP_KEY=
export SUNSETPI_AMBIENT_API_KEY=
export SUNSETPI_AMBIENT_MAC=
export SUNSETPI_WEATHER_INTERVAL=10

# SUNSETPI_UPLOAD is 1 to upload the daily time-lapse to YouTube when it is
# done, 0 to only keep the mp4.
export SUNSETPI_UPLOAD=1

# Camera (see SETUP.md). SUNSETPI_CAMERA is raspistill (the Raspberry Pi
# camera), reolink (a Reolink IP camera's snapshot API at SUNSETPI_CAMERA_HOST),
# snapshot (any camera that serves a JPEG at SUNSETPI_CAMERA_URL) or rtsp (one
# frame from the RTSP stream at SUNSETPI_CAMERA_URL). The user and password are
# used by all three IP camera kinds; the password belongs in config.local.sh,
# which git ignores, not here.
export SUNSETPI_CAMERA=raspistill
export SUNSETPI_CAMERA_HOST=
export SUNSETPI_CAMERA_URL=
export SUNSETPI_CAMERA_USER=admin
export SUNSETPI_CAMERA_PASSWORD=

# config.local.sh holds this machine's overrides of anything above and the
# camera password. It is not in git; copy config.local.sh.example to start.
if [ -f "$SUNSETPI_PATH/config.local.sh" ]; then
  . "$SUNSETPI_PATH/config.local.sh"
fi
