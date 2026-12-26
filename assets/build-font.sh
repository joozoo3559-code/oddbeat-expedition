#!/bin/sh
# 게임에 쓰인 글자만 남겨 Jua 글꼴을 줄인다. 사용법: sh assets/build-font.sh Jua-Regular.ttf
# 필요: pip install fonttools brotli. 글자를 새로 썼다면 다시 실행한다.
cd "$(dirname "$0")/.." || exit 1
cat js/*.js index.html > /tmp/guseul-chars.txt
pyftsubset "$1" --text-file=/tmp/guseul-chars.txt --unicodes=U+0020-007E --flavor=woff2 --output-file=assets/jua-subset.woff2
rm /tmp/guseul-chars.txt
