#!/usr/bin/python3

# weather.py - the day's weather for the time-lapse, from an Ambient Weather
# station through the ambientweather.net API.
#
#   weather.py fetch DAY            get the day's records into timelapse-raw/DAY/weather.json
#                                   (once; --refresh to fetch again)
#   weather.py summary DAY          print the title line: "High 71°F   Low 46°F   Rain 0.12 in"
#   weather.py monthly-captions YEAR MONTH CROPDIR SRTFILE [OFFSET]
#                                   the subtitle file for a monthly recap: each day's date, high,
#                                   low and rain while its frames (DAY_HHMMSS.jpg in CROPDIR) play
#   weather.py yearly-captions CROPDIR SRTFILE [OFFSET]
#                                   the subtitle file for a one-frame-a-day time-lapse: each
#                                   calendar month's average high and low and its rain
#   weather.py captions DAY CROPDIR SRTFILE [OFFSET]
#                                   write the subtitle file (SRT, uploaded to YouTube as a
#                                   caption track the viewer can turn on) for the time-lapse
#                                   frames in CROPDIR (named DAY_HHMMSS.jpg): the time,
#                                   temperature, wind and, on a wet day, the rain so far, every
#                                   SUNSETPI_WEATHER_INTERVAL minutes. OFFSET is the seconds of
#                                   title card before the first frame.
#
# When SUNSETPI_WEATHER is not "ambient", the keys are missing, the API cannot be
# reached or the day has no records, every command prints nothing and exits 0:
# the video is simply made without weather.
#
# Settings (config.sh / config.local.sh):
#   SUNSETPI_WEATHER=ambient
#   SUNSETPI_AMBIENT_APP_KEY, SUNSETPI_AMBIENT_API_KEY   from ambientweather.net, account page
#   SUNSETPI_AMBIENT_MAC                                  the station; the account's first when unset
#   SUNSETPI_WEATHER_INTERVAL=10                          minutes between caption changes
#
# IMPORTANT: Please source the config.sh file before running.

import json
import os
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta
from os import path

sys.path.insert(0, path.dirname(path.abspath(__file__)))

API = 'https://rt.ambientweather.net/v1/devices'
FPS = 25
MAX_AGE = timedelta(minutes=15)   # a reading older than this is not shown
COMPASS = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE',
           'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW']


def log(msg):
    print('weather.py: ' + msg, file=sys.stderr)


def data_dir():
    return os.getenv('SUNSETPI_DATA_PATH') or ''


def json_path(day):
    return path.join(data_dir(), 'timelapse-raw', day, 'weather.json')


def window(day):
    """the day's time-lapse window: an hour before sunrise to an hour after sunset"""
    import solar_times
    d = datetime.strptime(day, '%Y-%m-%d')
    rise, noon, sunset = solar_times.getSolarTimes(d)
    return rise - timedelta(hours=1), sunset + timedelta(hours=1)


def api_get(url, params):
    """one API call; waits out the 1-per-second rate limit"""
    for attempt in range(5):
        try:
            with urllib.request.urlopen(url + '?' + urllib.parse.urlencode(params), timeout=30) as r:
                data = json.load(r)
            time.sleep(1.1)           # so the next call (another day) is not refused
            return data
        except urllib.error.HTTPError as e:
            if e.code == 429:
                time.sleep(1.5)
                continue
            log('API answered %d %s' % (e.code, e.reason))
            return None
        except Exception as e:   # no network, DNS, timeout
            log('API not reachable: %s' % e)
            time.sleep(2)
    return None


def fetch(day, refresh=False):
    """the day's records (newest first, as the API gives them), from the file or the API"""
    if os.getenv('SUNSETPI_WEATHER') != 'ambient':
        return []
    f = json_path(day)
    if path.isfile(f) and not refresh:
        with open(f) as fh:
            return json.load(fh)
    app, key = os.getenv('SUNSETPI_AMBIENT_APP_KEY', ''), os.getenv('SUNSETPI_AMBIENT_API_KEY', '')
    if not app or not key:
        log('SUNSETPI_AMBIENT_APP_KEY / SUNSETPI_AMBIENT_API_KEY not set')
        return []
    auth = {'applicationKey': app, 'apiKey': key}
    mac = os.getenv('SUNSETPI_AMBIENT_MAC', '')
    if not mac:
        devices = api_get(API, auth)
        if not devices:
            return []
        mac = devices[0]['macAddress']
        os.environ['SUNSETPI_AMBIENT_MAC'] = mac     # once per run
    start, end = window(day)
    over = end <= datetime.now()        # the file is only written for a finished day
    end = min(end, datetime.now())
    # one call reaches back 288 five-minute records, 24 h, from endDate
    params = dict(auth, endDate=int(end.timestamp() * 1000), limit=288)
    records = api_get(API + '/' + mac, params)
    if records is None:
        return []
    lo, hi = (start - MAX_AGE).timestamp() * 1000, end.timestamp() * 1000 + 1
    records = [r for r in records if lo <= r.get('dateutc', 0) <= hi and 'tempf' in r]
    if not records:
        log('no records for %s' % day)
    if over:
        os.makedirs(path.dirname(f), exist_ok=True)
        with open(f, 'w') as fh:
            json.dump(records, fh)
    log('%d records for %s%s' % (len(records), day, '' if over else ' (day not over, not saved)'))
    return records


def day_stats(records):
    """(high, low, rain) for a day's records, or None"""
    temps = [r['tempf'] for r in records if 'tempf' in r]
    if not temps:
        return None
    rain = max([r['dailyrainin'] for r in records if 'dailyrainin' in r] or [0])
    return max(temps), min(temps), rain


def summary(records):
    stats = day_stats(records)
    if not stats:
        return ''
    high, low, rain = stats
    parts = ['High %.0f°F' % high, 'Low %.0f°F' % low]
    if rain >= 0.005:                 # a dry day says nothing about rain
        parts.append('Rain %.2f in' % rain)
    return '   '.join(parts)


def compass(deg):
    return COMPASS[int((deg + 11.25) // 22.5) % 16]


def caption(r, when):
    text = when.strftime('%-I:%M %p') + '   %.0f°F' % r['tempf']
    speed = r.get('windspeedmph')
    if speed is not None:
        if speed < 1:
            text += '   calm'
        else:
            text += '   %s %.0f mph' % (compass(r.get('winddir', 0)), speed)
            gust = r.get('windgustmph', 0)
            if gust >= speed + 5:
                text += ', gusts %.0f' % gust
    rain = r.get('dailyrainin', 0)    # the station's running total since midnight
    if rain >= 0.005:
        text += '   %.2f" rain' % rain
    return text


def srt_time(seconds):
    ms = int(round(seconds * 1000))
    return '%02d:%02d:%02d,%03d' % (ms // 3600000, ms // 60000 % 60, ms // 1000 % 60, ms % 1000)


def captions(day, crop_dir, srt_file, records, offset=0.0):
    frames = sorted(f for f in os.listdir(crop_dir) if f.startswith(day + '_') and f.endswith('.jpg'))
    if not frames or not records:
        return 0
    recs = sorted(((datetime.fromtimestamp(r['dateutc'] / 1000), r) for r in records), key=lambda x: x[0])
    interval = timedelta(minutes=int(os.getenv('SUNSETPI_WEATHER_INTERVAL', '10') or 10))
    cues, last = [], None                             # [start, end, text]
    for i, f in enumerate(frames):
        t = datetime.strptime(f[:-4], '%Y-%m-%d_%H%M%S')
        slot = t - (t - datetime.min) % interval          # the interval the frame falls in
        text = ''
        for when, r in reversed(recs):                    # the latest reading at its start
            if when <= slot:
                if slot - when <= MAX_AGE:
                    text = caption(r, slot)
                break
        at = offset + i / FPS
        if cues:
            cues[-1][1] = at
        if text != last:
            cues.append([at, at, text])
            last = text
    cues[-1][1] = offset + len(frames) / FPS
    cues = [c for c in cues if c[2]]
    with open(srt_file, 'w') as fh:
        for n, (start, end, text) in enumerate(cues, 1):
            fh.write('%d\n%s --> %s\n%s\n\n' % (n, srt_time(start), srt_time(end), text))
    return len(cues)


def monthly_captions(crop_dir, srt_file, offset=0.0):
    """one cue per day of the recap: its date, high, low and rain"""
    frames = sorted(f for f in os.listdir(crop_dir) if f.endswith('.jpg') and len(f) > 11 and f[10] == '_')
    cues, i = [], 0
    while i < len(frames):
        day = frames[i][:10]
        n = sum(1 for f in frames[i:] if f.startswith(day))
        text = summary(fetch(day))
        if text:
            when = datetime.strptime(day, '%Y-%m-%d').strftime('%A, %B %-d')
            cues.append((offset + i / FPS, offset + (i + n) / FPS, when + '   ' + text))
        i += n
    return write_srt(srt_file, cues)


def write_srt(srt_file, cues):
    with open(srt_file, 'w') as fh:
        for n, (start, end, text) in enumerate(cues, 1):
            fh.write('%d\n%s --> %s\n%s\n\n' % (n, srt_time(start), srt_time(end), text))
    return len(cues)


def yearly_captions(crop_dir, srt_file, offset=0.0):
    """one cue per calendar month of a one-frame-a-day time-lapse"""
    frames = sorted(f for f in os.listdir(crop_dir) if f.endswith('.jpg') and len(f) > 11 and f[10] == '_')
    cues, i = [], 0
    while i < len(frames):
        month = frames[i][:7]
        n = sum(1 for f in frames[i:] if f.startswith(month))
        stats = [s for s in (day_stats(fetch(f[:10])) for f in frames[i:i + n]) if s]
        if stats:
            highs, lows, rain = [s[0] for s in stats], [s[1] for s in stats], sum(s[2] for s in stats)
            text = '%s   Avg high %.0f°F   Avg low %.0f°F' % (
                datetime.strptime(month, '%Y-%m').strftime('%B %Y'),
                sum(highs) / len(highs), sum(lows) / len(lows))
            if rain >= 0.005:
                text += '   Rain %.1f in' % rain
            cues.append((offset + i / FPS, offset + (i + n) / FPS, text))
        i += n
    return write_srt(srt_file, cues)


def main():
    if len(sys.argv) < 3:
        print(__doc__ or 'usage: weather.py fetch|summary|captions DAY ...', file=sys.stderr)
        return 2
    cmd, day = sys.argv[1], sys.argv[2]
    if os.getenv('SUNSETPI_WEATHER') != 'ambient':
        return 0
    try:
        if cmd == 'fetch':
            fetch(day, refresh='--refresh' in sys.argv)
        elif cmd == 'summary':
            print(summary(fetch(day)))
        elif cmd == 'captions':
            offset = float(sys.argv[5]) if len(sys.argv) > 5 else 0.0
            n = captions(day, sys.argv[3], sys.argv[4], fetch(day), offset)
            log('%d captions for %s' % (n, day))
        elif cmd == 'monthly-captions':
            offset = float(sys.argv[6]) if len(sys.argv) > 6 else 0.0
            n = monthly_captions(sys.argv[4], sys.argv[5], offset)
            log('%d daily captions for %s-%s' % (n, day, sys.argv[3]))
        elif cmd == 'yearly-captions':
            offset = float(sys.argv[4]) if len(sys.argv) > 4 else 0.0
            n = yearly_captions(sys.argv[2], sys.argv[3], offset)
            log('%d monthly captions' % n)
        else:
            return 2
    except Exception as e:
        log('failed: %r' % e)
    return 0


if __name__ == '__main__':
    sys.exit(main())
