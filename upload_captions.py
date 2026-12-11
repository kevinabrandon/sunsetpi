#!/usr/bin/python3

# upload_captions.py - adds a subtitle file to a YouTube video as a caption
# track the viewer can turn on (the weather captions from weather.py).
# Replaces a track of the same name. Needs a token with the youtube.force-ssl
# scope (youtube_auth.py --authorize); without one it says so and exits 0, so
# the video upload it follows still counts as done.
#
# USAGE: upload_captions.py --video-id ID --file DAY.srt [--name Weather] [--language en]

import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import youtube_auth  # noqa: E402


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--video-id', required=True)
    p.add_argument('--file', required=True, help='subtitle file (SRT)')
    p.add_argument('--name', default='Weather')
    p.add_argument('--language', default='en')
    args = p.parse_args()
    if not os.path.isfile(args.file) or os.path.getsize(args.file) == 0:
        print('upload_captions.py: no %s, nothing to add' % args.file)
        return 0
    if not youtube_auth.can(youtube_auth.SCOPES[1]):
        print('upload_captions.py: the token cannot manage captions; run youtube_auth.py --authorize', file=sys.stderr)
        return 0
    from googleapiclient.errors import HttpError
    from googleapiclient.http import MediaFileUpload
    youtube = youtube_auth.service()
    try:
        existing = youtube.captions().list(part='snippet', videoId=args.video_id).execute()
        for item in existing.get('items', []):
            if item['snippet'].get('name') == args.name:
                youtube.captions().delete(id=item['id']).execute()
        body = dict(snippet=dict(videoId=args.video_id, language=args.language, name=args.name, isDraft=False))
        r = youtube.captions().insert(part='snippet', body=body,
                                      media_body=MediaFileUpload(args.file, mimetype='application/octet-stream')).execute()
        print("Caption track '%s' (%s) added to video %s" % (args.name, r['id'], args.video_id))
    except HttpError as e:
        print('upload_captions.py: HTTP error %d:\n%s' % (e.resp.status, e.content), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
