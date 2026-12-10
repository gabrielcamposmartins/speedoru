#!/bin/bash
# Instala o desligamento automático na VM (rode como root, nesta pasta):
#   sudo bash install.sh            limite padrão de 60 min
#   sudo bash install.sh 90         outro limite, em minutos
set -e
cd "$(dirname "$0")"
install -m 755 speedoru-idle-check /usr/local/bin/speedoru-idle-check
install -m 644 speedoru-idle.service speedoru-idle.timer /etc/systemd/system/
echo "IDLE_MIN=${1:-60}" > /etc/default/speedoru-idle
systemctl daemon-reload
systemctl enable --now speedoru-idle.timer
systemctl list-timers speedoru-idle.timer --no-pager
