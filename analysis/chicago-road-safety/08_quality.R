# T08: 数据质量说明（天气队列部分由 T16 追加）
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table)})
core <- readRDS(file.path(P$work, "crashes_core.rds"))
core[, grp := fifelse(in_spatial, "included (crashes_spatial)", "excluded (no valid location)")]
by_year <- core[, .(n = .N), by = .(year, grp)][, share := n / sum(n), by = grp][order(grp, year)]
sev <- core[, .(n = .N, severe_share_known = round(mean(severe_flag, na.rm = TRUE), 4), unknown_share = round(mean(!severity_known), 4)), by = grp]
wx <- core[WEATHER_CONDITION %in% c("RAIN","CLEAR"), .(n = .N), by = .(grp, WEATHER_CONDITION)][, share := round(n / sum(n), 4), by = grp]
fwrite(by_year, file.path(P$evid, "quality_excluded_by_year.csv")); fwrite(sev, file.path(P$evid, "quality_excluded_severity.csv"))
flow <- fread(file.path(P$evid, "sample_flow.csv")); ex <- fread(file.path(P$evid, "exclusions_spatial.csv"))
md <- c("# 数据质量说明（T08）", "", "## 样本流转 (原始 -> crashes_core -> crashes_spatial)",
 knitr::kable(flow, format = "pipe"), "", "## 排除原因", knitr::kable(ex, format = "pipe"), "",
 "## 被排除与被纳入记录的比较", knitr::kable(sev, format = "pipe"), "",
 "按年份占比见 `quality_excluded_by_year.csv`。", "",
 "### RAIN/CLEAR 构成（仅这两类）", knitr::kable(wx, format = "pipe"), "",
 "## 解读与局限",
 "- 坐标缺失的记录占 crashes_core 的约 0.8%，主要原因是记录缺失而非随机已验证；被排除记录的严重伤亡占比、未知占比见上表，**偏差方向未解决**，社区地图仅描述有位置记录。",
 "- 严重伤亡结局未知的记录单独计数，不计为安全事故。",
 "- 与旧清洗表按 ID 对照：新空间总体与旧表社区一致（见 legacy_diff.csv）；旧表另有 270 条因落在城市边界外被本次排除，320 条旧表无社区。",
 "- 社区多边形存在微小重叠片段（见 boundary_audit.csv），但无事故落入多社区交叠处（n_comm_hits>1 为 0）。",
 "", "## 天气分析队列", "_待 T16 补充。_")
writeLines(md, file.path(P$evid, "data_quality.md"))
print(sev); print(wx)
