# Runs on the MPC: sh -s [install|check]. Payload files are embedded below by build.py.
MODE="${1:-install}"
fail() { echo "ОШИБКА: $1"; exit "${2:-1}"; }

VFILE=$(ls /usr/share/Akai/*/VERSION 2>/dev/null | sed -n 1p)
[ -n "$VFILE" ] || fail "это не похоже на автономный MPC: версия прошивки не найдена" 2
VER=$(sed -n 1p "$VFILE" | tr -d '\r ' | sed 's/^[^0-9]*//')
MAJOR=${VER%%.*}; MINOR=0
case "$VER" in *.*) REST=${VER#*.}; MINOR=${REST%%.*};; esac
[ -n "$MINOR" ] || MINOR=0
case "$MAJOR" in ''|*[!0-9]*) fail "не удалось разобрать версию прошивки: '$VER'" 2;; esac
case "$MINOR" in *[!0-9]*) fail "не удалось разобрать версию прошивки: '$VER'" 2;; esac
echo "Прошивка MPC: $VER"
if [ "$MAJOR" -lt 3 ] || { [ "$MAJOR" -eq 3 ] && [ "$MINOR" -lt 11 ]; }; then
    fail "нужна прошивка 3.11 или новее. Ничего не изменено." 3
fi

# Where to install: an existing copy wins, then the internal SSD, then other drives.
DOCS=""
for d in "/sdcard/Force Documents" /media/*/"Force Documents" "/nvme/MPC Documents" "/sdcard/MPC Documents" /media/*/"MPC Documents"; do
    [ -d "$d/Devices/Launchpad X" ] && { DOCS="$d"; break; }
done
if [ -z "$DOCS" ]; then
    for d in "/sdcard/Force Documents" /media/*/"Force Documents" "/nvme/MPC Documents" "/sdcard/MPC Documents" /media/*/"MPC Documents"; do
        [ -d "$d" ] && { DOCS="$d"; break; }
    done
fi
[ -n "$DOCS" ] || fail "папка 'MPC Documents' не найдена" 4
DEST="$DOCS/Devices/Launchpad X"
echo "Папка установки: $DEST"

if [ "$MODE" = "check" ]; then
    echo "Проверка пройдена. Ничего не изменено."
    exit 0
fi

if [ -d "$DEST" ]; then
    BACKUP="$DOCS/Device Profile Backups/Launchpad X.$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$DOCS/Device Profile Backups" && cp -a "$DEST" "$BACKUP" || fail "не удалось сделать копию старого профиля" 5
    echo "Старый профиль сохранён: $BACKUP"
fi
mkdir -p "$DEST" || fail "не удалось создать папку" 5

#@FILES@

sync
echo "Профиль установлен."
if grep -q 'UnverifiedControllerScripts" val="1"' /data/Settings/MPC/MPC.settings 2>/dev/null; then
    echo "Unverified Controller Scripts уже включены."
else
    echo "ВАЖНО: включите на MPC Preferences > Enhancements > Unverified Controller Scripts."
fi
