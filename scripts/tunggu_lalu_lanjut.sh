#!/bin/bash
# Jeda proses pelatihan (SIGSTOP) sampai pekerjaan web prodi sepi, lalu SIGCONT.
# "Sepi" = total %CPU proses web prodi (website-prodi-if, wt-pemilik, Playwright, next-server) < AMBANG
# selama SEPI_MENIT menit berturut-turut. Pakai: tunggu_lalu_lanjut.sh <PID>
PID=${1:?PID}; AMBANG=${AMBANG:-15}; SEPI_MENIT=${SEPI_MENIT:-10}
LOG="$(cd "$(dirname "$0")/.." && pwd)/outputs/antrian_status.log"
POLA='website-prodi-if|wt-pemilik|ms-playwright|next-server'
log(){ echo "$(date '+%F %T') | $*" >> "$LOG"; }
log "PANTAU web prodi: PID $PID dijeda, lanjut otomatis setelah sepi ${SEPI_MENIT} menit (CPU < ${AMBANG}%)"
sepi=0
while kill -0 "$PID" 2>/dev/null; do
  cpu=$(ps -Ao pcpu=,command= | grep -E "$POLA" | grep -v grep | awk '{s+=$1} END{printf "%d", s}')
  if [ "${cpu:-0}" -lt "$AMBANG" ]; then sepi=$((sepi+1)); else sepi=0; fi
  if [ "$sepi" -ge "$SEPI_MENIT" ]; then kill -CONT "$PID"; log "LANJUT  PID $PID (SIGCONT): web prodi sepi"; exit 0; fi
  sleep 60
done
log "PANTAU berhenti: PID $PID sudah tidak ada"
