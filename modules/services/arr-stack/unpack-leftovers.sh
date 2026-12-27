# sabnzbd post-processing script. sabnzbd passes the job as SAB_* environment variables
# and shows this output in the job's history entry
#
# sabnzbd picks archives to unpack by extension and only corrects an obfuscated extension
# afterwards, so a 7z posted under a scrambled name reaches complete_dir still packed and
# the arrs refuse to import it

# a failed job has nothing worth unpacking
[[ "${SAB_PP_STATUS:?not run by sabnzbd}" == 0 ]] || exit 0
dir="${SAB_COMPLETE_DIR:?not run by sabnzbd}"

# temp file instead of process substitution so find's exit status is checkable
archives=$(mktemp)
trap 'rm -f "$archives"' EXIT
find "$dir" -type f -iname '*.7z' -print0 >"$archives"

fail=0
while IFS= read -r -d '' archive; do
  echo "unpacking $(basename "$archive")"
  # -p with no value: an encrypted archive fails instead of asking stdin for a password
  if 7zz x -y -p -bso0 -bsp0 -o"$(dirname "$archive")" "$archive" </dev/null; then
    rm "$archive"
  else
    echo "failed to unpack $(basename "$archive")"
    fail=1
  fi
done <"$archives"

exit "$fail"
