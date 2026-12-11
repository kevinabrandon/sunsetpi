#!/usr/bin/python3

# upload_video.py - uploads a video to YouTube. Prints the video id on the last
# line as "Video id 'XXXX' was successfully uploaded." (the upload scripts read
# it from there). Credentials: youtube_auth.py.
#
# USAGE: upload_video.py --file F --title T [--description D] [--category 22]
#                        [--keywords a,b] [--privacyStatus public|private|unlisted]

import argparse
import http.client
import os
import random
import sys
import time

import httplib2

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import youtube_auth  # noqa: E402

MAX_RETRIES = 10
RETRIABLE_STATUS_CODES = (500, 502, 503, 504)


def upload(youtube, args):
    from googleapiclient.errors import HttpError
    from googleapiclient.http import MediaFileUpload
    body = dict(
        snippet=dict(title=args.title, description=args.description,
                     tags=args.keywords.split(',') if args.keywords else None,
                     categoryId=args.category),
        status=dict(privacyStatus=args.privacyStatus))
    request = youtube.videos().insert(part=','.join(body.keys()), body=body,
                                      media_body=MediaFileUpload(args.file, chunksize=-1, resumable=True))
    response, retry = None, 0
    while response is None:
        error = None
        try:
            print('Uploading file...')
            status, response = request.next_chunk()
        except HttpError as e:
            if e.resp.status not in RETRIABLE_STATUS_CODES:
                raise
            error = 'A retriable HTTP error %d occurred:\n%s' % (e.resp.status, e.content)
        except (IOError, OSError, httplib2.HttpLib2Error, http.client.HTTPException) as e:
            error = 'A retriable error occurred: %s' % e
        if error:
            print(error)
            retry += 1
            if retry > MAX_RETRIES:
                sys.exit('No longer attempting to retry.')
            seconds = random.random() * 2 ** retry
            print('Sleeping %f seconds and then retrying...' % seconds)
            time.sleep(seconds)
    if 'id' not in response:
        sys.exit('The upload failed with an unexpected response: %s' % response)
    print("Video id '%s' was successfully uploaded." % response['id'])
    return response['id']


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('--file', required=True, help='video file to upload')
    p.add_argument('--title', default='Test Title')
    p.add_argument('--description', default='Test Description')
    p.add_argument('--category', default='22', help='numeric video category')
    p.add_argument('--keywords', default='', help='comma separated')
    p.add_argument('--privacyStatus', choices=('public', 'private', 'unlisted'), default='public')
    p.add_argument('--noauth_local_webserver', action='store_true', help='ignored (old oauth2client flag)')
    args = p.parse_args()
    if not os.path.exists(args.file):
        sys.exit('Please specify a valid file using the --file= parameter.')
    from googleapiclient.errors import HttpError
    try:
        upload(youtube_auth.service(), args)
    except HttpError as e:
        sys.exit('An HTTP error %d occurred:\n%s' % (e.resp.status, e.content))
