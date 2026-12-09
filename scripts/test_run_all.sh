#!/bin/sh
# 用桩阶段脚本检查缓存行为。在项目根目录运行: sh scripts/test_run_all.sh
set -e
ROOT=$(pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
LIB=$(Rscript -e 'cat("LIB=", .libPaths()[1], "\n", sep="")' 2>/dev/null | sed -n 's/^LIB=//p'); export R_LIBS="$LIB"
mkdir -p "$T/scripts" "$T/config" "$T/analysis/chicago-road-safety" "$T/mat"
cp scripts/run_all.R "$T/scripts/"; cd "$T"
for f in 00_manifest 01_audit 02_clean 03_metrics 08_quality 04_spatial 05_weather 05b_bootstrap 09_dag 06c_public_files 06_export 06b_claims 07_figures helpers irls; do : > analysis/chicago-road-safety/$f.R; done
# 末尾脚本生成全部声明输出
echo 'for (f in system2("Rscript", c("scripts/run_all.R","--list-outputs"), stdout=TRUE)) { dir.create(dirname(f), recursive=TRUE, showWarnings=FALSE); file.create(f) }' > analysis/chicago-road-safety/00_manifest.R
printf 'files:\n  crashes: "a.csv"\n' > config/chicago.yml; echo "materials_dir: \"$T/mat\"" > config/local.yml; echo 'x,1' > mat/a.csv
run() { Rscript scripts/run_all.R --stage "$1" 2>&1; }
check() { if echo "$2" | grep -q "$3"; then echo "PASS $1"; else echo "FAIL $1"; echo "$2"; exit 1; fi; }
run all >/dev/null
check "unchanged -> skipped" "$(run all)" "stage export : up to date"
echo 'x,2' > mat/a.csv
check "same-size input change -> rerun" "$(run all)" "stage: audit / 01_audit.R"
echo 'invisible(2)' > analysis/chicago-road-safety/03_metrics.R
OUT=$(run export)
check "upstream script change, export only -> metrics rerun" "$OUT" "stage: metrics / 03_metrics.R"
check "upstream script change, export only -> export rerun" "$OUT" "stage: export / 06_export.R"
rm assets/chicago-road-safety/data/spatial_results.csv
echo 'file.create("assets/chicago-road-safety/data/spatial_results.csv")' > analysis/chicago-road-safety/04_spatial.R; run all >/dev/null
rm assets/chicago-road-safety/data/spatial_results.csv
check "missing output -> rerun" "$(run all)" "stage: spatial / 04_spatial.R"
