#!/usr/bin/env bash
# Penjaga CPU: pelatihan fishfresh mengalah pada pekerjaan lain di mesin ini (mis. web prodi).
# - Jeda (SIGSTOP) bila CPU proses LAIN > TINGGI % selama JEDA_MENIT menit berturut-turut.
# - Lanjut (SIGCONT) bila CPU proses lain < RENDAH % selama LANJUT_MENIT menit berturut-turut.
# Satuan % seperti `ps` (8 core = 800 %). Berhenti bersama antrean induknya dan selalu melepas jeda saat keluar.
#   scripts/penjaga_cpu.sh <PID_antrean>
set -u
cd "$(dirname "$0")/.."
INDUK=${1:?PID antrean}
TINGGI=${TINGGI:-300}; RENDAH=${RENDAH:-150}; JEDA_MENIT=${JEDA_MENIT:-3}; LANJUT_MENIT=${LANJUT_MENIT:-10}
LOG=outputs/antrian_status.log
log() { echo "$(date '+%F %T') | $*" >> "$LOG"; }
latih() { pgrep -f "/bin/fishfresh " | tr '\n' ' '; }
lepas() { local p; p=$(latih); [ -n "$p" ] && kill -CONT $p 2>/dev/null; }
trap 'lepas; exit 0' EXIT INT TERM HUP
log "PENJAGA CPU aktif (antrean $INDUK): jeda bila CPU lain > ${TINGGI}% selama ${JEDA_MENIT} menit, lanjut bila < ${RENDAH}% selama ${LANJUT_MENIT} menit"
dijeda=0; tinggi=0; rendah=0
while kill -0 "$INDUK" 2>/dev/null; do
  sleep 60
  p=$(latih); [ -z "$p" ] && { tinggi=0; continue; }
  milik=$(ps -o pcpu= -p "$(echo $p | tr ' ' ',')" | awk '{s+=$1} END{printf "%d", s}')
  semua=$(ps -Ao pcpu= | awk '{s+=$1} END{printf "%d", s}')
  lain=$((semua - milik))
  if [ "$dijeda" = 0 ]; then
    if [ "$lain" -gt "$TINGGI" ]; then tinggi=$((tinggi+1)); else tinggi=0; fi
    if [ "$tinggi" -ge "$JEDA_MENIT" ]; then
      kill -STOP $p; dijeda=1; rendah=0; log "JEDA   pelatihan (PID $p): CPU lain ${lain}%"
    fi
  else
    if [ "$lain" -lt "$RENDAH" ]; then rendah=$((rendah+1)); else rendah=0; fi
    if [ "$rendah" -ge "$LANJUT_MENIT" ]; then
      kill -CONT $p; dijeda=0; tinggi=0; log "LANJUT pelatihan (PID $p): CPU lain ${lain}%"
    fi
  fi
done
