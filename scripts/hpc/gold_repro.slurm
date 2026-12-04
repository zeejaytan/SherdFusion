#!/bin/bash
#SBATCH --job-name=sherdfusion-gold
#SBATCH --partition=gpu-a100-short
#SBATCH --gres=gpu:1
#SBATCH --cpus-per-task=8
#SBATCH --mem=48G
#SBATCH --time=04:00:00
# Ticket 02 (pr-workspace .scratch/sherdfusion-check): rerun the release's own gold-set tests
# unchanged -- `run.sh stage1-gold` and `run.sh end-to-end` (5/10/15/20 poses, release defaults:
# seed 3407, Top-K 10, 256 steps) -- and compare with the release README / paper Tables 4 and 6.
# The release tree is mirrored into the run directory as symlinks (cp -rs). The scripts locate
# themselves with Path(__file__).resolve(), so code files and the shipped feature cache are made
# real copies in the run directory: every output and cache write lands in $RUN_DIR, and the
# unpacked release stays untouched (large data and weights stay symlinks, read only).
set -euo pipefail
A=/data/gpfs/projects/punim2657/SherdFusion
OUT=${RUN_DIR:?run through new_run.sh}/out
W=$RUN_DIR/work
cp -rs "$A/release/SherdFusion_code" "$W"
find "$W" -type l \( -name '*.py' -o -name '*.sh' \) -exec sh -c 'cp --remove-destination "$(readlink "$1")" "$1"' _ {} \;
C=dataset_gold_standard/stage1_retrieval_dinov3_cache_v1
cp -r --dereference "$A/release/SherdFusion_code/$C" "$W/${C}_run"
module purge; module load Anaconda3/2024.02-1
eval "$(conda shell.bash hook)"; conda activate "$A/envs/sherdfusion"
nvidia-smi --query-gpu=name,memory.total --format=csv | tee "$OUT/gpu.txt"
python -c "import torch;print('cuda',torch.cuda.is_available(),torch.version.cuda)" | tee -a "$OUT/gpu.txt"
cd "$W"
/usr/bin/time -v bash scripts/run.sh stage1-gold --cache-root "$W/${C}_run" --output-dir "$OUT/stage1_gold_results" --visualization-dir "$OUT/stage1_gold_vis" > "$OUT/stage1_gold.log" 2>&1
/usr/bin/time -v bash scripts/run.sh end-to-end --cache-root "$W/${C}_run" --output-dir "$OUT/end_to_end" > "$OUT/end_to_end.log" 2>&1
tail -n 40 "$OUT/stage1_gold.log" "$OUT/end_to_end.log"
cat "$OUT/end_to_end/end_to_end_metrics.csv" "$OUT/end_to_end/stage1/stage1_gold_metrics.csv"
