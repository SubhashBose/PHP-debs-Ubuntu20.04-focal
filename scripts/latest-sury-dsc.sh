#!/usr/bin/env bash
#
# latest-sury-dsc.sh <7.4|5.6>
#
# Prints "<revision> <dsc-url>" for the newest php<version> source package,
# preferring the Ubuntu 22.04 build of that revision. Uses the same selection
# rules as build-php-focal.sh. Used by the workflow to decide whether a new
# build is needed before starting one.
#
# Sources are tried in order; if one fails (for example Sury answering 403
# because the IP is rate-limited), the next one is used.
#
# Optional environment variable:
#   SOURCE_BASES="url1 url2 ..."   Pool base URLs (without /php<version>/).
#
# The source actually used is reported on stderr.

set -euo pipefail

PHP_VER="${1:-}"
case "$PHP_VER" in 7.4|5.6) ;; *) echo "Usage: $0 <7.4|5.6>" >&2; exit 1 ;; esac

SOURCE_BASES="${SOURCE_BASES:-https://packages.sury.org/php/pool/main/p https://ftp.mpi-inf.mpg.de/mirrors/linux/mirror/deb.sury.org/repositories/php/pool/main/p}"
UA="php-focal-builds (+https://github.com/; directory listing, at most a few times a day)"

ver_re="${PHP_VER//./\\.}"

pick_newest() {  # reads a directory listing on stdin, prints "rev filename"
  sed 's/%2[Bb]/+/g; s/%7[Ee]/~/g' \
  | grep -oE "php${ver_re}_[0-9.]+-[0-9]+[^\"<> ]*\.dsc" \
  | sort -u \
  | awk '
    {
      if (!match($0, /_[0-9.]+-[0-9]+/)) next
      s = substr($0, RSTART, RLENGTH); sub(/^.*-/, "", s); rev = s + 0
      pref = ($0 ~ /ubuntu22\.04/) ? 3 : (($0 ~ /ubuntu/) ? 2 : (($0 ~ /deb11|debian11/) ? 1 : 0))
      score = rev * 10 + pref
      if (score > best) { best = score; bestrev = rev; name = $0 }
    }
    END { if (name != "") print bestrev, name }'
}

for base in $SOURCE_BASES; do
  pool="${base%/}/php${PHP_VER}/"
  code=0
  listing="$(curl -fsSL -A "$UA" --retry 2 --retry-delay 5 --max-time 60 "$pool")" || code=$?
  if [[ $code -ne 0 ]]; then
    echo "Source unavailable (curl exit $code): $pool" >&2
    continue
  fi
  result="$(printf '%s' "$listing" | pick_newest || true)"
  if [[ -z "$result" ]]; then
    echo "No php${PHP_VER} .dsc files found at: $pool" >&2
    continue
  fi
  read -r rev name <<<"$result"
  echo "Using source: $pool" >&2
  echo "$rev ${pool}${name}"
  exit 0
done

echo "ERROR: no source for php${PHP_VER} could be reached. Tried: $SOURCE_BASES" >&2
exit 1