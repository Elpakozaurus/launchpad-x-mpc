#!/bin/bash
# Launchpad X profile installer for Akai MPC (firmware 3.11+). Double-click to run.
echo "=== Установка профиля Launchpad X на MPC (прошивка 3.11 и новее) ==="
echo "На MPC должен быть включён Developer Mode (доступ по SSH), MPC и компьютер в одной сети."
read -r -p "IP-адрес MPC: " IP
case "$IP" in ''|-*|*[!0-9A-Za-z.-]*) echo "Неверный адрес."; read -r -p "Enter для выхода"; exit 1;; esac
payload() { sed -n '/^#__PAYLOAD__$/,$p' "$0"; }
SSH=(ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new "root@$IP")
payload | "${SSH[@]}" 'sh -s install'
RC=$?
if [ $RC -eq 0 ]; then
    echo
    echo "Чтобы MPC загрузил профиль, нужно перезапустить программу MPC."
    echo "Несохранённые изменения проекта пропадут."
    read -r -p "Перезапустить сейчас? (y/N): " ANSWER
    if [ "$ANSWER" = "y" ] || [ "$ANSWER" = "Y" ]; then
        "${SSH[@]}" 'systemctl restart acvs' && echo "MPC перезапускается. Подключите Launchpad X."
    else
        echo "Перезапустите MPC позже."
    fi
elif [ $RC -eq 255 ]; then
    echo "Не удалось подключиться по SSH."
fi
echo
read -r -p "Enter для выхода"
exit $RC
#__PAYLOAD__
