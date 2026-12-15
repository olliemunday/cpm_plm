#!/bin/sh
# Usage: plmc.sh file.plm [outdir]   -> outdir/<name>.hex, .lst (pass1+pass2 listing)
# Builds the FORTRAN PL/M-80 v2.0 cross compiler with gfortran on first use (bin/ next to this script).
# Unit map (from PLM82.FOR header): p1 reads 2, writes 12 (list), 16, 17 (intermediate);
# p2 reads 4 (=p1's 16), 7 (=p1's 17), 1 (control records), writes 12 (list), 17 (HEX).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/plm_compiler_src
BIN=$HERE/bin
if [ ! -x "$BIN/plm81" ] || [ ! -x "$BIN/plm82" ]; then
  mkdir -p "$BIN"
  for p in PLM81 PLM82; do
    n=$(echo $p | tr A-Z a-z)
    # strip CRs and the trailing ^Z; gfortran needs -std=legacy for the FORTRAN IV source
    # PLM81 only: enlarge the macro table (500 -> 4000); BDOS.PLM has too many LITERALLY decls for 500 (error 20)
    LC_ALL=C tr -d '\r\032\000' < "$SRC/$p.FOR" |
      sed -e 's/MACROS(500)/MACROS(4000)/' -e 's|DATA MACROS /500\*0/, CURMAC /501/, MAXMAC /500/|DATA MACROS /4000*0/, CURMAC /4001/, MAXMAC /4000/|' > "$BIN/$n.f"
    gfortran -std=legacy -w -O1 -o "$BIN/$n" "$BIN/$n.f"
  done
fi
IN=$1
OUT=${2:-.}
NAME=$(basename "$IN" | sed 's/\.[^.]*$//')
mkdir -p "$OUT"
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
LC_ALL=C tr -d '\r\032' < "$IN" > "$W/fort.2"
( cd "$W" && "$BIN/plm81" </dev/null >p1.out 2>&1 ) || { cat "$W/p1.out"; cp "$W/fort.12" "$OUT/$NAME.lst" 2>/dev/null; echo "pass 1 failed" >&2; exit 1; }
mv "$W/fort.12" "$W/p1.lst"
mv "$W/fort.16" "$W/fort.4"
mv "$W/fort.17" "$W/fort.7"
rm -f "$W/fort.11"
printf '\n' > "$W/fort.1"
( cd "$W" && "$BIN/plm82" </dev/null >p2.out 2>&1 ) || { cat "$W/p2.out"; cp "$W/p1.lst" "$OUT/$NAME.lst"; echo "pass 2 failed" >&2; exit 1; }
cat "$W/p1.lst" "$W/fort.12" > "$OUT/$NAME.lst"
cp "$W/fort.17" "$OUT/$NAME.hex"
[ -s "$W/fort.11" ] && cat "$W/fort.11" >&2
grep -c -E '^ *[0-9]+ *\*\*\*|ERROR' "$OUT/$NAME.lst" | sed 's/^/listing lines mentioning errors: /' >&2 || true
echo "wrote $OUT/$NAME.hex"
