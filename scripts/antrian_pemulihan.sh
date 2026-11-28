#!/usr/bin/env bash
# Antrean pemulihan (dapat dijalankan ulang). Latar: mesin reboot 2026-11-28 05:05 di tengah k1_eye, dan proyek
# dipindah ke ~/Proyek/AdekAhmad sehingga path absolut di data/splits harus ditulis ulang.
# - Langkah yang sukses dicatat di outputs/antrian_selesai.txt dan dilewati saat skrip dijalankan lagi.
# - Lock (mkdir) mencegah dua antrean berjalan bersamaan.
# - Dipanggil otomatis saat login oleh LaunchAgent (scripts/launchd/), atau manual:
#     nohup scripts/antrian_pemulihan.sh &
set -u
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:$HOME/.local/bin:$PATH"
LOG=outputs/antrian_status.log
DONE=outputs/antrian_selesai.txt
LOCK=outputs/.antrian.lock
log() { echo "$(date '+%F %T') | $*" | tee -a "$LOG"; }
touch "$DONE"
if ! mkdir "$LOCK" 2>/dev/null; then
  pid=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then echo "antrean sudah berjalan (PID $pid)"; exit 0; fi
  rm -rf "$LOCK"; mkdir "$LOCK"
fi
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT
trap 'log "ANTREAN PEMULIHAN DIHENTIKAN (sinyal)"; exit 1' INT TERM HUP
GAGAL=0
run() { local name=$1; shift; local f="outputs/log_${name}.txt"
  if grep -qx "$name" "$DONE"; then return 0; fi
  log "MULAI  $name :: $*"
  if caffeinate -i "$@" >>"$f" 2>&1; then log "SELESAI $name"; echo "$name" >> "$DONE"
  else log "GAGAL  $name (lihat $f)"; GAGAL=$((GAGAL+1)); fi; }
EYE=configs/eye_mask.yaml
log "antrean pemulihan mulai/lanjut (PID $$)"

# K1 eye_mask (per seed)
run k1_eye_123     uv run fishfresh all -c $EYE --seeds 123
run k1_eye_2026    uv run fishfresh all -c $EYE --seeds 2026
[ -f outputs/eye_mask/seed2026/inceptionv3/metrics_ffe.json ] && \
run k1_eye_sum     uv run fishfresh summarize -c $EYE --seeds 42 123 2026

# Ablasi (seed 42)
run k2_fe          uv run fishfresh all -c configs/skenario/k2_feature_extraction.yaml
run k4_noaug       uv run fishfresh all -c configs/skenario/k4_tanpa_augmentasi.yaml
run k3_inc299      uv run fishfresh all -c configs/skenario/k3_inception299.yaml --archs inceptionv3
run k6_ft60        uv run fishfresh all -c configs/skenario/k6_finetune_dalam.yaml
run k5_cw_ls       uv run fishfresh all -c configs/skenario/k5_class_weight.yaml

# K7 skala thread inferensi (model baseline seed 42)
for t in 1 2 8; do run "k7_thread$t" uv run fishfresh benchmark --set efficiency.threads=$t; done
log "ANTREAN PEMULIHAN SELESAI (gagal: $GAGAL)"
