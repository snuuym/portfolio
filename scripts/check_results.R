#!/usr/bin/env Rscript
# 结果校验：数据合同、独立重算、claims 与页面一致、docs 发布内容
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(jsonlite)})
fails <- character(); ok <- function(cond, msg) { cat(if (cond) "PASS " else "FAIL ", msg, "\n"); if (!cond) fails <<- c(fails, msg) }
D <- file.path(P$pub, "data")
# 1. 数据合同
for (f in c("community_metrics.json", "weather_results.json", "metadata.json")) {
  s <- paste(readLines(file.path(D, f), warn = FALSE), collapse = ""); ok(!grepl("NaN|Infinity|\"NA\"", s), paste(f, "无 NaN/Infinity/'NA'"))
}
cm <- as.data.table(fromJSON(file.path(D, "community_metrics.json"))$rows)
ok(uniqueN(cm$community_id) == 77 && !anyDuplicated(cm[, .(community_id, period)]), "77 社区、键唯一")
g <- fromJSON(file.path(D, "communities.geojson")); ok(setequal(g$features$properties$community_id, cm$community_id), "geojson 与指标社区一致")
ok(file.size(file.path(D, "communities.geojson")) + file.size(file.path(D, "community_metrics.json")) < 3e6, "GeoJSON+指标 JSON < 3 MB")
# 2. 独立重算（base R 路径，直接自 crashes_core）
core <- as.data.frame(readRDS(file.path(P$work, "crashes_core.rds"))); sp <- core[core$in_spatial, ]
sev <- function(f, i) ifelse((!is.na(f) & f > 0) | (!is.na(i) & i > 0), 1L, ifelse(!is.na(f) & !is.na(i) & f >= 0 & i >= 0, 0L, NA))
sp$sv <- sev(sp$INJURIES_FATAL_n, sp$INJURIES_INCAPACITATING_n)
set.seed(1); cids <- sample(unique(cm$community_id), 6)
for (cid in cids) for (p in c("2020", "2024", "2018-2024")) {
  x <- sp[sp$community_id == cid & (p == "2018-2024" | sp$year == as.integer(p)), ]
  r <- cm[community_id == cid & period == p]
  ok(nrow(x) == r$crash_count && sum(x$sv, na.rm = TRUE) == r$severe_crash_count && sum(!is.na(x$sv)) == r$severity_known_count &&
     abs((if (sum(!is.na(x$sv)) > 0) sum(x$sv, na.rm = TRUE) / sum(!is.na(x$sv)) else NA_real_) - r$severe_share) < 1e-6, sprintf("独立重算 社区%s 期间%s", cid, p))
}
a <- cm[period == "2018-2024"]; ok(sum(a$crash_count) == nrow(sp), "社区合计 == 空间总体")
ok(isTRUE(all.equal(sum(cm[period != "2018-2024", crash_count]), nrow(sp))), "各年合计 == 空间总体")
# 空间总量
sr <- fread(file.path(D, "spatial_results.csv")); ok(all(sr[, .(s = sum(severe_crash_count)), by = run_id][!run_id %in% c("sens_1000_2022-2024", "sens_1000_interior_only"), s] == sum(sp$sv, na.rm = TRUE)), "各空间运行严重事故总数与总体一致")
# 天气分组独立计数
wc <- sp[sp$WEATHER_CONDITION %in% c("RAIN", "CLEAR") & !is.na(sp$sv), ]; wj <- fromJSON(file.path(D, "weather_results.json"))
ok(sum(wc$WEATHER_CONDITION == "RAIN") == wj$n_rain && sum(wc$sv[wc$WEATHER_CONDITION == "CLEAR"]) == wj$events_clear, "天气分组样本量/事件数独立重算")
ok(is.null(wj$adj_diff_pp) == (wj$interpretation_status == "B"), "状态与估计字段一致")
# 3. claims 与页面：按 data-claim 锚点核对具体位置的值，而非全文找数字
cl <- fread(file.path(P$evid, "claims.csv"), colClasses = list(character = "display"))
pg <- "docs/projects/chicago-road-safety/index.html"
html <- if (file.exists(pg)) paste(readLines(pg, warn = FALSE), collapse = " ") else ""
norm <- function(x) trimws(gsub("\u2212", "-", gsub("<[^>]+>", "", x)))
spans <- regmatches(html, gregexpr('<span[^>]*data-claim="C[0-9]+"[^>]*>.*?</span>', html, perl = TRUE))[[1]]
ids <- sub('.*data-claim="(C[0-9]+)".*', "\\1", spans); vals <- norm(spans)
for (i in seq_len(nrow(cl))) {
  v <- vals[ids == cl$claim_id[i]]
  ok(length(v) >= 1 && all(v == trimws(cl$display[i])), sprintf("页面锚点 %s = %s (%s)", cl$claim_id[i], cl$display[i], cl$text[i]))
}
# 置换标准化值与分类方向一致
sr0 <- fread(file.path(D, "spatial_results.csv"))[testable == TRUE]
ok(all(abs(sr0$z_perm[sr0$cluster == "high"]) > 0) && all(sr0$z_perm[sr0$cluster == "high"] > 0) && all(sr0$z_perm[sr0$cluster == "low"] < 0), "z_perm 符号与高/低聚集一致")
# 4. 发布内容
if (dir.exists("docs")) {
  fl <- list.files("docs", recursive = TRUE, full.names = TRUE)
  ok(!any(grepl("\\.(rds|tsv)$|raw|materials|plans|work|/evidence", fl)), "docs 无中间/任务/原始文件")
  big <- fl[file.size(fl) > 5e6]; ok(length(big) == 0, "docs 无大于 5MB 文件")
  txt <- unlist(lapply(fl[grepl("\\.(html|json|js|css|csv)$", fl)], function(f) paste(readLines(f, warn = FALSE), collapse = " ")))
  ok(!any(grepl("/Users/", txt, fixed = TRUE)), "docs 无本机路径")
  ok(!any(grepl("TODO|待补充|待 T16|待分析|PLACEHOLDER", txt)), "docs 无待办占位")
}
cat(sprintf("\n%d failures\n", length(fails))); if (length(fails)) quit(status = 1)
