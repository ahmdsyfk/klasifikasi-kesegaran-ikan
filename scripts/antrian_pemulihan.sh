#!/usr/bin/env bash
# Antrean pemulihan: mesin reboot 2026-11-28 05:05 saat k1_eye (VGG16 eye_mask seed 123, fase 1 epoch 26)
# sehingga antrian_sisa.sh mati. Skrip ini menjalankan sisanya; K1 eye_mask dipecah per seed
# supaya gangguan berikutnya tidak menghapus seluruh progres K1.
#   nohup scripts/antrian_pemulihan.sh &
set -u
cd "$(dirname "$0")/.."
LOG=outputs/antrian_status.log
log() { echo "$(date '+%F %T') | $*" | tee -a "$LOG"; }
run() { local name=$1; shift; local f="outputs/log_${name}.txt"; log "MULAI  $name :: $*"
  if caffeinate -i "$@" >>"$f" 2>&1; then log "SELESAI $name"; else log "GAGAL  $name (lihat $f)"; fi; }
trap 'log "ANTREAN PEMULIHAN DIHENTIKAN (sinyal)"; exit 1' INT TERM HUP
EYE=configs/eye_mask.yaml
log "CATATAN antrian_sisa.sh mati karena reboot 05:05 di tengah k1_eye; dilanjutkan antrian_pemulihan.sh"

# K1 eye_mask
run k1_eye_123     uv run fishfresh all -c $EYE --seeds 123
run k1_eye_2026    uv run fishfresh all -c $EYE --seeds 2026
run k1_eye_sum     uv run fishfresh summarize -c $EYE --seeds 42 123 2026

# Ablasi (seed 42)
run k2_fe          uv run fishfresh all -c configs/skenario/k2_feature_extraction.yaml
run k4_noaug       uv run fishfresh all -c configs/skenario/k4_tanpa_augmentasi.yaml
run k3_inc299      uv run fishfresh all -c configs/skenario/k3_inception299.yaml --archs inceptionv3
run k6_ft60        uv run fishfresh all -c configs/skenario/k6_finetune_dalam.yaml
run k5_cw_ls       uv run fishfresh all -c configs/skenario/k5_class_weight.yaml

# K7 skala thread inferensi (model baseline seed 42)
for t in 1 2 8; do run "k7_thread$t" uv run fishfresh benchmark --set efficiency.threads=$t; done
log "ANTREAN PEMULIHAN SELESAI"
