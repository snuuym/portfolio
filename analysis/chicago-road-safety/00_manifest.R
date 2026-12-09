# T04: 数据快照与来源清单
source("analysis/chicago-road-safety/helpers.R")
library(data.table)
files <- c(mat("crashes"), mat("city_boundary"), list.files(dirname(mat("community_shp")), full.names = TRUE))
# 可选文件：旧作业清洗结果（仅用于对照）与社区边界 CSV（分析用 shapefile）
opt <- c(mat("crashes_clean_legacy"), mat("community_csv")); files <- c(files, opt[file.exists(opt)])
sha <- function(f) strsplit(system2("shasum", c("-a","256", shQuote(f)), stdout = TRUE), " ")[[1]][1]
src <- function(f) {
  b <- basename(f)
  if (grepl("^Traffic_Crashes", b)) "https://data.cityofchicago.org/Transportation/Traffic-Crashes-Crashes/85ca-t3if" else
  if (grepl("^crashes_clean", b)) "旧作业 Data-Preprocesssing.ipynb 生成（派生文件，非官方来源）" else
  if (grepl("City_Boundary", b)) "Chicago Data Portal 城市边界导出（用户提供；具体数据集页未记录）" else
  if (grepl("Boundaries|geo_export", b)) "Chicago Data Portal Boundaries - Community Areas（用户提供，2025-11-02 导出）" else "unknown"
}
m <- data.table(file = basename(files), bytes = file.size(files), sha256 = vapply(files, sha, ""),
  source = vapply(files, src, ""), mtime = format(file.mtime(files), "%Y-%m-%d"),
  snapshot_basis = "文件名含 20251102；事故数据最大 CRASH_DATE=2025-11-01（见审计）",
  read_date = as.character(Sys.Date()),
  usage_note = "按 Chicago Data Portal 公开数据使用；未核实许可文本，发布前复核")
fwrite(m, file.path(P$evid, "source_manifest.csv"))
print(m[, .(file, bytes)])
