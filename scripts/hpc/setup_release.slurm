#!/bin/bash
#SBATCH --job-name=sherdfusion-setup
#SBATCH --partition=sapphire,cascade
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=06:00:00
# Ticket 01 (pr-workspace .scratch/sherdfusion-check): download the Zenodo code release
# (10.5281/zenodo.22115723, Apache-2.0) and data (10.5281/zenodo.21553799, CC BY 4.0) into the
# working area, check every md5 against Zenodo's API, unpack, and build envs/sherdfusion from the
# release's own environment.yml. Skips the 8 simulated-pair zips and the GUI zip (not needed yet).
# Refuses to overwrite: a folder that already holds an unpacked release stops the job.
set -euo pipefail
A=/data/gpfs/projects/punim2657/SherdFusion
OUT=${RUN_DIR:-$A}/out; mkdir -p "$OUT"
fetch() {  # <record> <dest> <regex of keys to take>
  curl -sfL "https://zenodo.org/api/records/$1" -o "$OUT/record_$1.json"
  python3 - "$OUT/record_$1.json" "$3" > "$OUT/files_$1.tsv" <<'PY'
import json,re,sys
for f in json.load(open(sys.argv[1]))["files"]:
    if re.search(sys.argv[2], f["key"]): print(f["key"], f["checksum"].split(":")[1], f["links"]["self"], sep="\t")
PY
  while IFS=$'\t' read -r key md5 url; do
    [ -e "$2/$key" ] || curl -sfL --retry 4 "$url" -o "$2/$key"
    got=$(md5sum "$2/$key" | cut -d' ' -f1)
    printf '%s\t%s\t%s\n' "$key" "$md5" "$got" >> "$2/MANIFEST.tsv"
    [ "$got" = "$md5" ] || { echo "md5 mismatch: $key" >&2; exit 3; }
  done < "$OUT/files_$1.tsv"
}
[ -e "$A/release/SherdFusion_code" ] && { echo "release already unpacked; refusing" >&2; exit 2; }
fetch 22115723 "$A/release" '^SherdFusion_code\.zip$'
fetch 21553799 "$A/data" '^(Daxinzhuang-18K\.zip|dataset_gold_standard\.zip|.*\.xlsx)$'
(cd "$A/release" && unzip -q SherdFusion_code.zip)
(cd "$A/data" && unzip -q Daxinzhuang-18K.zip)
module purge; module load Anaconda3/2024.02-1
eval "$(conda shell.bash hook)"
[ -d "$A/envs/sherdfusion" ] || conda env create -q -p "$A/envs/sherdfusion" -f "$A/release/SherdFusion_code/environment.yml"
conda activate "$A/envs/sherdfusion"
python -c "import torch,torch_geometric,timm,cv2,shapely;print('torch',torch.__version__,'pyg',torch_geometric.__version__,'timm',timm.__version__)" | tee "$OUT/env_check.txt"
conda list --explicit > "$OUT/env_explicit.txt"
find "$A/data" -maxdepth 2 | head -50 > "$OUT/data_top.txt"
find "$A/data" -type f | wc -l >> "$OUT/data_top.txt"
du -sh "$A/release" "$A/data" "$A/envs/sherdfusion" | tee "$OUT/sizes.txt"
