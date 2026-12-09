# 把可公开的证据文件复制到 assets（站点链接用）
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages(library(data.table))
F <- file.path(P$pub, "files"); dir.create(F, recursive = TRUE, showWarnings = FALSE)
file.copy(file.path(P$plans, "analysis_protocol_public.md"), file.path(F, "analysis_protocol.txt"), overwrite = TRUE)
file.copy(file.path(ROOT, "renv.lock"), file.path(F, "renv-lock.json"), overwrite = TRUE)
m <- fread(file.path(P$evid, "source_manifest.csv"))
m <- m[file != cfg$files$crashes_clean_legacy]   # 旧作业派生文件不是数据来源
m[, dataset_url := fcase(grepl("^Traffic_Crashes", file), "https://data.cityofchicago.org/d/85ca-t3if",
                         file == "City_Boundary.geojson", "https://data.cityofchicago.org/d/qqq8-j68g",
                         default = "https://data.cityofchicago.org/d/igwz-8jzy")]
m[, snapshot := "2025-11-02 (from the export file names; not independently verifiable for files without a date)"]
fwrite(m[, .(file, bytes, sha256, dataset_url, snapshot)], file.path(F, "source_files.csv"))
