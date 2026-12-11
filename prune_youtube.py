#!/usr/bin/python3

# prune_youtube.py - deletes the title-only daily videos from the channel.
#
# When the camera stopped, the daily job kept uploading a video of nothing but
# the six-second title card every night. This lists the channel's uploads,
# picks the daily time-lapses shorter than --max-seconds (10 by default; a real
# day is a minute or more), and deletes them.
#
# Dry run by default: nothing is deleted without --delete. The listing costs a
# few quota units; each delete costs 50 of the project's 10,000 a day, so about
# 190 videos go per day. The script stops when the quota runs out and carries
# on where it left off when run again (a daily cron line until it reports
# nothing left, then remove it).
#
# Needs the youtube.force-ssl scope (youtube_auth.py --authorize).
#
# USAGE: prune_youtube.py [--delete] [--max-seconds 10] [--limit N]

import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import youtube_auth  # noqa: E402

DURATION = re.compile(r'PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?')


def seconds(iso):
    m = DURATION.match(iso or '')
    h, mi, s = (int(x or 0) for x in m.groups()) if m else (0, 0, 0)
    return h * 3600 + mi * 60 + s


def uploads(youtube):
    """(id, title, seconds) for every video on the channel"""
    ch = youtube.channels().list(part='contentDetails', mine=True).execute()
    playlist = ch['items'][0]['contentDetails']['relatedPlaylists']['uploads']
    page = None
    while True:
        r = youtube.playlistItems().list(part='contentDetails', playlistId=playlist, maxResults=50,
                                         pageToken=page).execute()
        ids = [i['contentDetails']['videoId'] for i in r.get('items', [])]
        if ids:
            v = youtube.videos().list(part='snippet,contentDetails', id=','.join(ids)).execute()
            for item in v.get('items', []):
                yield item['id'], item['snippet']['title'], seconds(item['contentDetails']['duration'])
        page = r.get('nextPageToken')
        if not page:
            break


def main():
    p = argparse.ArgumentParser(description='delete the title-only daily videos from the channel')
    p.add_argument('--delete', action='store_true', help='really delete (default: list only)')
    p.add_argument('--max-seconds', type=int, default=10, help='a video this short is title-only')
    p.add_argument('--limit', type=int, default=0, help='stop after this many deletions')
    args = p.parse_args()
    from googleapiclient.errors import HttpError
    youtube = youtube_auth.service()
    total, short, deleted = 0, [], 0
    for vid, title, secs in uploads(youtube):
        total += 1
        if secs <= args.max_seconds and title.startswith('Daily Time-Lapse'):
            short.append((vid, title, secs))
    short.sort(key=lambda x: x[1])
    print('%d videos on the channel, %d title-only daily videos' % (total, len(short)))
    for vid, title, secs in short:
        if not args.delete:
            print('  would delete %s  %s  (%ds)' % (vid, title, secs))
            continue
        if args.limit and deleted >= args.limit:
            break
        try:
            youtube.videos().delete(id=vid).execute()
            deleted += 1
            print('  deleted %s  %s' % (vid, title))
        except HttpError as e:
            if e.resp.status == 403 and b'quota' in e.content:
                print('quota used up for today after %d deletions; %d left, run again tomorrow'
                      % (deleted, len(short) - deleted))
                return 0
            raise
    if args.delete:
        print('%d deleted, %d left' % (deleted, len(short) - deleted))
    return 0


if __name__ == '__main__':
    sys.exit(main())
