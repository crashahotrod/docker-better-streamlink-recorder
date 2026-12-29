"""Startup validation for content and cloud configuration."""
import os
import sys

from .cloud_sync import validate_config
from .content import thumbnail_offset

def main():
    try:
        validate_config()
        thumbnail_offset(os.environ.get('YOUTUBE_THUMBNAIL_TIMESTAMP', '20%'), 3600)
    except ValueError as error:
        print(str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
