#!/bin/sh
# Runs the firmware-version check from installer/src/remote.sh against sample versions.
# Expected: below 3.11 refused (3), unparsable refused (2), 3.11 and anything newer accepted.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^VER=/,/^fi$/p' installer/src/remote.sh > "$T/body.sh"
printf 'fail(){ echo "refused($2)"; exit "${2:-1}"; }\nVFILE="$1"\n. "%s/body.sh"\necho accepted\n' "$T" > "$T/run.sh"
bad=0
check() {  # version expected
    printf '%s\n' "$1" > "$T/V"
    got=$(sh "$T/run.sh" "$T/V" 2>&1 | tail -1)
    [ "$got" = "$2" ] || { echo "WRONG: [$1] expected $2, got $got"; bad=1; }
}
for v in 3.10.1.12 3.10.99 3.9.0 2.9 3 3.; do check "$v" "refused(3)"; done
for v in 3.11 3.11.0.14 "3.11.0.14 beta" v3.11.2 3.12.0 3.100 4.0 4.0.1 4 10.2; do check "$v" accepted; done
for v in "" abc x.y; do check "$v" "refused(2)"; done
[ "$bad" = 0 ] && echo "version check: all cases passed"
exit "$bad"
