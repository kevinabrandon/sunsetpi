#!/usr/bin/python3

# youtube_auth.py - the YouTube API credentials for the upload scripts.
#
# The token lives in youtube-token.json next to this file (google-auth's
# "authorized user" format). When it is missing, a token file written by the
# old oauth2client-based upload_video.py (upload_video.py-oauth2.json) is
# converted; that one can upload videos but not captions, which need the
# youtube.force-ssl scope, so authorize once more for both:
#
#   youtube_auth.py --authorize [--port 8080]
#
# runs Google's loopback flow with the project's client_secrets.json: it prints
# a URL to open in a browser, and the browser is sent back to
# http://localhost:PORT on the machine running this script. On a headless box,
# forward the port from the machine with the browser first:
#
#   ssh -L 8080:localhost:8080 the-box
#   ~/youtube/bin/python youtube_auth.py --authorize --port 8080
#
# and open the URL on the machine you ran ssh from. Google's old copy-the-code
# flow (--noauth_local_webserver) no longer exists.
#
# The token is refreshed automatically, and lasts as long as it is used at least
# every six months (Google revokes an unused refresh token after that).

import json
import os
import sys
from os import path

SCOPES = ['https://www.googleapis.com/auth/youtube.upload',
          'https://www.googleapis.com/auth/youtube.force-ssl']
HERE = path.dirname(path.abspath(__file__))
TOKEN_FILE = path.join(HERE, 'youtube-token.json')
LEGACY_TOKEN_FILE = path.join(HERE, 'upload_video.py-oauth2.json')
CLIENT_SECRETS_FILE = os.getenv('YOUTUBE_CLIENT_SECRET_PATH', path.join(HERE, 'client_secrets.json'))


def convert_legacy():
    """the oauth2client token file as google-auth credentials, or None"""
    if not path.isfile(LEGACY_TOKEN_FILE):
        return None
    with open(LEGACY_TOKEN_FILE) as f:
        old = json.load(f)
    if not old.get('refresh_token'):
        return None
    from google.oauth2.credentials import Credentials
    creds = Credentials(None, refresh_token=old['refresh_token'], token_uri=old['token_uri'],
                        client_id=old['client_id'], client_secret=old['client_secret'],
                        scopes=old.get('scopes') or SCOPES[:1])
    save(creds)
    print('youtube_auth.py: converted %s to %s' % (path.basename(LEGACY_TOKEN_FILE), path.basename(TOKEN_FILE)),
          file=sys.stderr)
    return creds


def save(creds):
    with open(TOKEN_FILE, 'w') as f:
        f.write(creds.to_json())
    os.chmod(TOKEN_FILE, 0o600)


_creds = None


def credentials():
    """valid credentials, refreshed (and saved) when needed; read once per run"""
    global _creds
    if _creds is not None:
        return _creds
    from google.auth.exceptions import RefreshError
    from google.auth.transport.requests import Request
    from google.oauth2.credentials import Credentials
    creds = None
    if path.isfile(TOKEN_FILE):
        creds = Credentials.from_authorized_user_file(TOKEN_FILE)
    if creds is None:
        creds = convert_legacy()
    if creds is None:
        sys.exit('youtube_auth.py: no token; run youtube_auth.py --authorize')
    if not creds.valid:
        try:
            creds.refresh(Request())
        except RefreshError as e:
            # the refresh token was revoked, or went unused for six months
            sys.exit('youtube_auth.py: the token no longer works (%s); run youtube_auth.py --authorize'
                     % (e.args[0] if e.args else e))
        save(creds)
    _creds = creds
    return creds


def can(scope):
    """whether the token carries a scope (captions need youtube.force-ssl)"""
    return scope in (credentials().scopes or [])


def service():
    from googleapiclient.discovery import build
    return build('youtube', 'v3', credentials=credentials())


def authorize(port):
    from google_auth_oauthlib.flow import InstalledAppFlow
    flow = InstalledAppFlow.from_client_secrets_file(CLIENT_SECRETS_FILE, SCOPES)
    creds = flow.run_local_server(port=port, open_browser=False, prompt='consent',
                                  authorization_prompt_message='Open this URL in a browser:\n\n{url}\n')
    save(creds)
    print('token saved to %s with scopes: %s' % (TOKEN_FILE, ' '.join(creds.scopes or [])))


if __name__ == '__main__':
    import argparse
    p = argparse.ArgumentParser(description='YouTube API credentials for sunsetpi')
    p.add_argument('--authorize', action='store_true', help='get a new token for uploads and captions')
    p.add_argument('--port', type=int, default=8080, help='loopback port for --authorize')
    args = p.parse_args()
    if args.authorize:
        authorize(args.port)
    else:
        creds = credentials()
        print('token ok, scopes: %s' % ' '.join(creds.scopes or []))
        print('captions: %s' % ('yes' if can(SCOPES[1]) else 'no, run --authorize'))
