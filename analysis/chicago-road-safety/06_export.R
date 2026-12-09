# T21: 前端数据合同 §7.4 + claims.csv
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(sf); library(jsonlite)})
sf_use_s2(FALSE)
D <- file.path(P$pub, "data")
B <- readRDS(file.path(P$work, "boundaries_26916.rds"))
m <- readRDS(file.path(P$work, "community_metrics.rds"))
snap <- "Traffic_Crashes_-_Crashes_20251102.csv"
# communities.geojson：展示几何简化 30 m，分析几何不变
g <- st_simplify(B$comm, dTolerance = 30, preserveTopology = TRUE)
stopifnot(!any(st_is_empty(g)), nrow(g) == 77, !anyDuplicated(g$community_id))
g <- st_transform(g[, c("community_id", "community_name")], 4326)
gj <- file.path(D, "communities.geojson"); if (file.exists(gj)) file.remove(gj)
st_write(g, gj, driver = "GeoJSON", layer_options = c("COORDINATE_PRECISION=5"), quiet = TRUE)

# community_metrics.json
rows <- m[, .(community_id, period, crash_count, severe_crash_count, severity_known_count, severity_unknown_count,
              severe_share, share_ci_low, share_ci_high, small_sample)]
cm <- list(schema_version = "1.0", data_snapshot = snap, analysis_version = cfg$analysis_version, rows = rows)
write_json(cm, file.path(D, "community_metrics.json"), dataframe = "rows", na = "null", digits = 6, auto_unbox = TRUE)

# weather_results.json
we <- readRDS(file.path(P$work, "weather_effects.rds")); st <- readRDS(file.path(P$work, "weather_status_pre_bootstrap.rds"))
dg <- fread(file.path(P$evid, "weather_weight_diagnostics.csv")); bal <- fread(file.path(P$evid, "weather_balance.csv"))
mainr <- we[scenario == "main"]
status <- st$status
wr <- list(
  comparison = "RAIN (T=1) minus CLEAR (T=0)", outcome = "severe_flag: fatal or incapacitating injury (share of crashes with known severity)",
  target_sample = "Recorded, geolocated crashes in 2018-2024 with weather RAIN or CLEAR and known severity",
  estimand = "Adjusted difference in severe-crash share in the recorded-crash sample (percentage points), IPW with ATE weights targeting this sample",
  n = mainr$n, n_rain = mainr$n_rain, n_clear = mainr$n_clear, events_rain = mainr$events_rain, events_clear = mainr$events_clear,
  raw_diff_pp = mainr$raw_diff_pp, raw_ci_low = mainr$raw_ci_low, raw_ci_high = mainr$raw_ci_high,
  adj_diff_pp = if (status == "B") NULL else mainr$adj_diff_pp,
  adj_ci_low = if (status == "B") NULL else mainr$adj_ci_low, adj_ci_high = if (status == "B") NULL else mainr$adj_ci_high,
  method = "Logistic propensity model (community, year, month, weekday, hour band, speed band, trafficway group); IPW ATE weights; 95% percentile CI from date-clustered bootstrap re-estimating the propensity model",
  bootstrap = list(requested = mainr$boot_requested, ok = mainr$boot_ok, errors = mainr$boot_errors, nonconverged = mainr$boot_nonconverged, nonfinite = mainr$boot_nonfinite, seed = mainr$seed),
  diagnostics = list(status = if (st$smd_ok && st$ess_ok && st$overlap_ok) "pass" else "fail", max_abs_smd_weighted = st$max_abs_smd_weighted,
                     smd_target = W <- cfg$weather$smd_target, ess_ratio_rain = dg[group == "RAIN", ess_ratio], ess_ratio_clear = dg[group == "CLEAR", ess_ratio]),
  interpretation_status = status,
  interpretation = "Association in recorded crashes after adjusting for observed covariates. Not a causal effect of rain on injury: selection into the crash sample and unobserved traffic exposure and behavior are not identified.",
  sensitivity = if (status == "B") NULL else we[scenario != "main", .(scenario, n, adj_diff_pp, adj_ci_low, adj_ci_high)])
write_json(wr, file.path(D, "weather_results.json"), na = "null", digits = 6, auto_unbox = TRUE, null = "null")

fl <- fread(file.path(P$evid, "sample_flow.csv"))
md <- list(source = "City of Chicago Data Portal, Traffic Crashes - Crashes (snapshot file dated 2025-11-02)",
  source_url = "https://data.cityofchicago.org/Transportation/Traffic-Crashes-Crashes/85ca-t3if", time_window = "2018-01-01 to 2024-12-31 (local crash time)",
  analysis_version = cfg$analysis_version, generated = as.character(Sys.Date()),
  sample_flow = fl, population_note = "Community map and rankings use crashes_spatial (valid coordinates inside the city boundary and in exactly one community area).",
  share_rule = "severe_share = severe crashes / crashes with known severity; period totals recompute the ratio from summed numerators and denominators. NA when the denominator is 0.",
  small_sample_threshold = cfg$metrics$small_sample_threshold,
  software = list(R = R.version.string, sf = as.character(packageVersion("sf")), spdep = as.character(packageVersion("spdep")), WeightIt = as.character(packageVersion("WeightIt"))),
  spatial = list(cell_size_m = 1000, crs = "EPSG:26916", permutations = cfg$spatial$nsim, seed = cfg$spatial$seed))
write_json(md, file.path(D, "metadata.json"), na = "null", auto_unbox = TRUE, pretty = TRUE)

# 校验：无 NaN/Inf，键唯一
for (f in c("community_metrics.json", "weather_results.json", "metadata.json")) { s <- paste(readLines(file.path(D, f), warn = FALSE), collapse = ""); stopifnot(!grepl("NaN|Infinity", s)) }
stopifnot(!anyDuplicated(m[, .(community_id, period)]))
print(file.info(list.files(D, full.names = TRUE))[, "size", drop = FALSE])
log_msg("export done")
