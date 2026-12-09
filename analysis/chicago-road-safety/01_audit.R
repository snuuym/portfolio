# T05: 原始字段与时间总体审计（原始数据只读）
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(lubridate)})
cr <- fread(mat("crashes"), colClasses = "character", na.strings = c("", "NA"))
log_msg("rows:", nrow(cr), "cols:", ncol(cr))

# CRASH_DATE 是本地墙钟时间；以 UTC 标签解析仅为避免春季 DST 不存在时刻产生 NA，
# 不做时区换算，窗口按墙钟比较（America/Chicago 本地记录）。
cr[, crash_wall := mdy_hms(CRASH_DATE, tz = "UTC", quiet = TRUE)]
cr[, year := year(crash_wall)]
for (v in c("POSTED_SPEED_LIMIT","INJURIES_TOTAL","INJURIES_FATAL","INJURIES_INCAPACITATING",
            "LATITUDE","LONGITUDE","CRASH_HOUR","CRASH_DAY_OF_WEEK","CRASH_MONTH"))
  set(cr, j = paste0(v, "_n"), value = suppressWarnings(as.numeric(cr[[v]])))
w0 <- ymd_hms(cfg$window$start, tz = "UTC"); w1 <- ymd_hms(cfg$window$end_exclusive, tz = "UTC")
cr[, in_window := !is.na(crash_wall) & crash_wall >= w0 & crash_wall < w1]

sev <- cr[, derive_severity(INJURIES_FATAL_n, INJURIES_INCAPACITATING_n)]
cr[, `:=`(severe_flag = sev$severe_flag, severity_known = sev$severity_known)]

nonnum <- function(raw, num) sum(!is.na(raw) & is.na(num))
aud <- data.table(
  item = c("n_rows","n_unique_id","n_id_na","n_duplicate_id_rows","n_date_unparsed","date_min","date_max",
           "n_in_window","n_window_coord_na","n_window_coord_zero","n_window_severity_unknown",
           "n_fatal_negative","n_incap_negative","n_fatal_nonnumeric","n_incap_nonnumeric",
           "n_total_inj_less_than_fatal_plus_incap","n_speed_gt_80_or_eq0"),
  value = as.character(c(
    nrow(cr), uniqueN(cr$CRASH_RECORD_ID), sum(is.na(cr$CRASH_RECORD_ID)),
    nrow(cr) - uniqueN(cr$CRASH_RECORD_ID), sum(is.na(cr$crash_wall)),
    format(min(cr$crash_wall, na.rm=TRUE)), format(max(cr$crash_wall, na.rm=TRUE)),
    sum(cr$in_window),
    cr[in_window == TRUE, sum(is.na(LATITUDE_n) | is.na(LONGITUDE_n))],
    cr[in_window == TRUE, sum(LATITUDE_n %in% 0 | LONGITUDE_n %in% 0)],
    cr[in_window == TRUE, sum(!severity_known)],
    sum(cr$INJURIES_FATAL_n < 0, na.rm=TRUE), sum(cr$INJURIES_INCAPACITATING_n < 0, na.rm=TRUE),
    nonnum(cr$INJURIES_FATAL, cr$INJURIES_FATAL_n), nonnum(cr$INJURIES_INCAPACITATING, cr$INJURIES_INCAPACITATING_n),
    sum(cr$INJURIES_TOTAL_n < cr$INJURIES_FATAL_n + cr$INJURIES_INCAPACITATING_n, na.rm=TRUE),
    sum(cr$POSTED_SPEED_LIMIT_n > 80 | cr$POSTED_SPEED_LIMIT_n == 0, na.rm=TRUE))))
fwrite(aud, file.path(P$evid, "audit_raw.csv")); print(aud)

yr <- cr[, .(n = .N, n_severity_unknown = sum(!severity_known), n_coord_na = sum(is.na(LATITUDE_n))), by = year][order(year)]
fwrite(yr, file.path(P$evid, "audit_by_year.csv")); print(yr)

wx <- cr[in_window == TRUE, .(n = .N, severe_share_known = mean(severe_flag, na.rm = TRUE),
                              n_unknown = sum(!severity_known)), by = WEATHER_CONDITION][order(-n)]
fwrite(wx, file.path(P$evid, "audit_weather_categories.csv")); print(wx)

# 字段字典：类型、缺失
fd <- data.table(field = names(cr)[seq_len(ncol(fread(mat("crashes"), nrows = 0)))])
fd[, `:=`(missing_n = vapply(field, function(f) sum(is.na(cr[[f]])), 0L),
          n_distinct = vapply(field, function(f) uniqueN(cr[[f]]), 0L),
          example = vapply(field, function(f) { x <- cr[[f]][!is.na(cr[[f]])]; if (length(x)) substr(x[1], 1, 40) else NA_character_ }, ""))]
fd[, missing_pct := round(100 * missing_n / nrow(cr), 2)]
fwrite(fd, file.path(P$evid, "field_dictionary_raw.csv"))

# 缓存：全部行，保留派生与解析字段（work/ 不发布）
keep <- c("CRASH_RECORD_ID","crash_wall","year","in_window","CRASH_DATE","POSTED_SPEED_LIMIT_n","TRAFFICWAY_TYPE","WEATHER_CONDITION",
          "LIGHTING_CONDITION","ROADWAY_SURFACE_COND","FIRST_CRASH_TYPE","CRASH_TYPE","STREET_NAME",
          "INJURIES_FATAL_n","INJURIES_INCAPACITATING_n","severe_flag","severity_known",
          "CRASH_HOUR_n","CRASH_DAY_OF_WEEK_n","CRASH_MONTH_n","LATITUDE_n","LONGITUDE_n")
saveRDS(cr[, ..keep], file.path(P$work, "crashes_parsed.rds"))
log_msg("audit done")
