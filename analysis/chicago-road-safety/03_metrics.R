# T07: 社区×期间指标（提案 §4.2）
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(sf)})
core <- readRDS(file.path(P$work, "crashes_core.rds"))
sp <- core[in_spatial == TRUE]
comm <- readRDS(file.path(P$work, "boundaries_26916.rds"))$comm
cn <- as.data.table(st_drop_geometry(comm))

metrics_by <- function(dt, by) {
  dt[, .(crash_count = .N,
         severe_crash_count = sum(severe_flag == 1L, na.rm = TRUE),
         severity_known_count = sum(severity_known),
         severity_unknown_count = sum(!severity_known)), by = by]
}
finish <- function(m, thr = cfg$metrics$small_sample_threshold) {
  m[, severe_share := fifelse(severity_known_count > 0, severe_crash_count / severity_known_count, NA_real_)]
  w <- wilson(m$severe_crash_count, m$severity_known_count)
  m[, `:=`(share_ci_low = w$lo, share_ci_high = w$hi, small_sample = severity_known_count < thr)]
  m
}
yrs <- cfg$window$years
per <- rbindlist(c(lapply(yrs, function(y) { x <- metrics_by(sp[year == y], "community_id"); x[, period := as.character(y)] }),
                   list({ x <- metrics_by(sp, "community_id"); x[, period := "2018-2024"] })))
# 补全零事故的社区×期间（零计数而非缺失）
grid <- CJ(community_id = cn$community_id, period = c(as.character(yrs), "2018-2024"))
m <- merge(grid, per, by = c("community_id", "period"), all.x = TRUE)
for (v in c("crash_count","severe_crash_count","severity_known_count","severity_unknown_count")) set(m, which(is.na(m[[v]])), v, 0L)
m <- finish(m)
m <- merge(m, cn[, .(community_id, community_name)], by = "community_id")
setorder(m, period, community_id)
saveRDS(m, file.path(P$work, "community_metrics.rds"))
fwrite(m, file.path(P$work, "community_metrics.csv"))

# 对账：全部社区合计 == 空间总体
chk <- m[period != "2018-2024", .(crash = sum(crash_count), severe = sum(severe_crash_count)), by = period]
stopifnot(sum(chk$crash) == nrow(sp), m[period == "2018-2024", sum(crash_count)] == nrow(sp),
          m[period == "2018-2024", sum(severe_crash_count)] == sum(sp$severe_flag == 1L, na.rm = TRUE))
print(m[period == "2024"][order(-crash_count)][1:5, .(community_name, crash_count, severe_crash_count, severe_share, small_sample)])
print(m[period == "2018-2024", .(total = sum(crash_count), severe = sum(severe_crash_count), known = sum(severity_known_count), unknown = sum(severity_unknown_count))])
print(m[small_sample == TRUE & period == "2024", .N])

dict <- data.table(metric_key = c("crash_count","severe_flag","severity_known","severe_crash_count","severity_known_count","severe_share","severity_unknown_count","recorded_severe_coverage"),
  definition = c("唯一 CRASH_RECORD_ID 数（起）","INJURIES_FATAL>0 或 INJURIES_INCAPACITATING>0","任一字段有效且>0，或两者有效且均为0；否则未知",
                 "severe_flag==1 的事故数（事故数，非人数）","严重伤亡结局已知的事故数（占比分母）","severe_crash_count/severity_known_count，分母0时 NA",
                 "结局无法判定的事故数，不计作安全事故","P1 才使用，首版未实现"))
fwrite(dict, file.path(P$evid, "metric_dictionary.csv"))
log_msg("metrics done")
