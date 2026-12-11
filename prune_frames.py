#!/usr/bin/python3

# prune_frames.py - deletes the frames a day no longer needs, in two tiers.
#
# Every day's frames feed three things: the daily time-lapse (all of them), the
# monthly recap (80 of the once-a-minute frames, chosen by
# list_monthly_recap.py) and the multi-year time-lapses (one frame a day near
# solar noon or sunset, list_yearly_timelapse.py). So:
#
#   tier 1  after the daily video: keep the 80 recap frames and the yearly
#           frames; delete the rest, and the day's cropped frames and temp
#           files. The recap choice is written to recap-80.txt in the day's
#           directory, and list_monthly_recap.py uses it from then on.
#   tier 2  after the monthly recap: keep only the yearly frames.
#
# The yearly frames are the frame nearest each offset in SUNSETPI_KEEP_NOON
# and SUNSETPI_KEEP_SUNSET in config.sh, minutes from solar noon and from
# sunset (defaults "0" and "-30,-20,-15,-10,-5,0,5,10,15,20,30": 12 frames a
# day), chosen as list_yearly_timelapse.py chooses, so those offsets are the
# ones a multi-year time-lapse can be made at afterwards.
#
# Safety: tier 1 wants the day's mp4 and tier 2 the month's recap to exist
# (--force overrides); when SUNSETPI_ARCHIVE_PATH is set, a frame is only
# deleted if the archive has a copy of the same size, and nothing is deleted
# at all if the archive is not mounted (--no-archive-check overrides, for
# pruning the archive itself). Files that are not frames are never touched,
# except the *~ leftovers of captures that never finished.
#
# IMPORTANT: Please source the config.sh file before running.
#
# USAGE: prune_frames.py [--dry-run] [--tier 1|2] [--force] [--no-archive-check]
#                        [--data DIR] YYYY-MM-DD|YYYY-MM ...

import argparse
import os
import re
import shutil
import sys
from datetime import datetime, timedelta
from os import path

sys.path.insert(0, path.dirname(path.abspath(__file__)))
import list_monthly_recap  # noqa: E402
import solar_times  # noqa: E402

RECAP_PHOTOS = 80
FRAME_RE = re.compile(r'^(\d{4}-\d{2}-\d{2})_(\d{6})\.jpg$')


def offsets(env, default):
    """the minutes listed in a setting, as timedeltas"""
    value = os.getenv(env) or default
    return [timedelta(minutes=int(m)) for m in value.split(',') if m.strip()]


def frames_in(day_dir):
    """name -> timestamp for the frames in a day's directory"""
    frames = {}
    for f in os.listdir(day_dir):
        m = FRAME_RE.match(f)
        if m:
            frames[f] = datetime.strptime(m.group(1) + m.group(2), '%Y-%m-%d%H%M%S')
    return frames


def yearly_frames(frames, day):
    """the frame nearest each kept offset from solar noon and from sunset"""
    rise, noon, sunset = solar_times.getSolarTimes(day)
    targets = [noon + d for d in offsets('SUNSETPI_KEEP_NOON', '0')]
    targets += [sunset + d for d in offsets('SUNSETPI_KEEP_SUNSET', '-30,-20,-15,-10,-5,0,5,10,15,20,30')]
    keep = set()
    for when in targets:
        # the same choice as list_yearly_timelapse.getDayPhoto: the nearest frame within 10 minutes
        best, best_dt = None, timedelta(minutes=10)
        for f, t in frames.items():
            if abs(t - when) < best_dt:
                best, best_dt = f, abs(t - when)
        if best:
            keep.add(best)
    return keep


def human(n):
    for unit in ('B', 'KB', 'MB', 'GB'):
        if n < 1024:
            return '%.0f %s' % (n, unit)
        n /= 1024.0
    return '%.1f TB' % n


def clear_dir(d, remove=False):
    """delete a derived directory (the crop) or its contents (the temp dir, which marks the day as done)"""
    if not path.isdir(d):
        return 0
    freed = sum(path.getsize(path.join(r, f)) for r, _, fs in os.walk(d) for f in fs)
    if remove:
        shutil.rmtree(d)
    else:
        for f in os.listdir(d):
            p = path.join(d, f)
            if path.isfile(p):
                os.remove(p)
    return freed


def prune_day(data, day_str, tier, args, archive):
    day_dir = path.join(data, 'timelapse-raw', day_str)
    if not path.isdir(day_dir):
        print('%s: no raw directory, nothing to do' % day_str)
        return 0
    day = datetime.strptime(day_str, '%Y-%m-%d')
    frames = frames_in(day_dir)
    try:
        keep = yearly_frames(frames, day)
    except FileNotFoundError as e:
        print('%s: no solar table (%s); skipped' % (day_str, e.filename), file=sys.stderr)
        return 1
    recap = []
    if tier == 1:
        if not args.force and not path.isfile(path.join(data, 'timelapse-mp4s', day_str + '.mp4')):
            print('%s: no %s.mp4 yet; skipped (--force to prune anyway)' % (day_str, day_str), file=sys.stderr)
            return 1
        recap = [path.basename(p) for p in list_monthly_recap.dailyRecapPhotos(day_dir, RECAP_PHOTOS)]
        keep |= set(recap)
    delete = sorted(set(frames) - keep)
    if archive:
        adir = path.join(archive, 'timelapse-raw', day_str)
        missing = [f for f in delete
                   if not (path.isfile(path.join(adir, f))
                           and path.getsize(path.join(adir, f)) == path.getsize(path.join(day_dir, f)))]
        if missing:
            print('%s: %d frames are not in the archive, keeping them' % (day_str, len(missing)), file=sys.stderr)
            delete = [f for f in delete if f not in set(missing)]
    junk = [f for f in os.listdir(day_dir) if f.endswith('~')]
    freed = sum(path.getsize(path.join(day_dir, f)) for f in delete + junk)
    tag = ' [dry run]' if args.dry_run else ''
    print('%s: keeping %d frames (%d for the recap, %d more for the yearlies), deleting %d frames and %d leftovers, %s%s'
          % (day_str, len(keep), len(recap), len(keep) - len(set(recap)), len(delete), len(junk), human(freed), tag))
    if args.dry_run:
        return 0
    manifest = path.join(day_dir, 'recap-%d.txt' % RECAP_PHOTOS)
    if tier == 1 and recap and not path.isfile(manifest):
        with open(manifest, 'w') as m:
            m.write('\n'.join(recap) + '\n')
    for f in delete + junk:
        os.remove(path.join(day_dir, f))
    derived = clear_dir(path.join(data, 'timelapse-crop', day_str), remove=True)
    derived += clear_dir(path.join(data, 'timelapse-temp', day_str))
    if derived:
        print('%s: also removed %s of cropped frames and temp files' % (day_str, human(derived)))
    return 0


def days_of(data, month_str):
    raw = path.join(data, 'timelapse-raw')
    return sorted(d for d in os.listdir(raw) if d.startswith(month_str + '-') and path.isdir(path.join(raw, d)))


def main():
    p = argparse.ArgumentParser(description='delete the frames a day no longer needs')
    p.add_argument('--dry-run', action='store_true', help='say what would go, delete nothing')
    p.add_argument('--tier', type=int, choices=(1, 2), default=1)
    p.add_argument('--force', action='store_true', help="prune without the day's mp4 or the month's recap")
    p.add_argument('--no-archive-check', action='store_true', help='delete frames the archive does not have')
    p.add_argument('--data', default=None, help='data directory (default SUNSETPI_DATA_PATH)')
    p.add_argument('when', nargs='+', help='days (YYYY-MM-DD) or months (YYYY-MM)')
    args = p.parse_args()

    data = args.data or os.getenv('SUNSETPI_DATA_PATH')
    if not data or not path.isdir(path.join(data, 'timelapse-raw')):
        print('no timelapse-raw under %s; source config.sh or give --data' % data, file=sys.stderr)
        return 2
    archive = os.getenv('SUNSETPI_ARCHIVE_PATH') or ''
    if args.no_archive_check or (archive and path.realpath(archive) == path.realpath(data)):
        archive = ''
    elif archive and not path.ismount(archive):
        print('%s is not mounted: nothing deleted (--no-archive-check to prune anyway)' % archive, file=sys.stderr)
        return 1

    rc = 0
    for when in args.when:
        if re.match(r'^\d{4}-\d{2}$', when):
            if args.tier == 2 and not args.force and not path.isfile(path.join(data, 'timelapse-mp4s', when + '-recap.mp4')):
                print('%s: no %s-recap.mp4 yet; skipped (--force to prune anyway)' % (when, when), file=sys.stderr)
                rc = 1
                continue
            for day in days_of(data, when):
                rc |= prune_day(data, day, args.tier, args, archive)
            if not args.dry_run:
                derived = clear_dir(path.join(data, 'timelapse-crop', when), remove=True)
                derived += clear_dir(path.join(data, 'timelapse-temp', when))
                if derived:
                    print("%s: also removed %s of the recap's cropped frames and temp files" % (when, human(derived)))
        elif re.match(r'^\d{4}-\d{2}-\d{2}$', when):
            rc |= prune_day(data, when, args.tier, args, archive)
        else:
            print('%s: not a day or a month' % when, file=sys.stderr)
            rc = 2
    return rc


if __name__ == '__main__':
    sys.exit(main())
