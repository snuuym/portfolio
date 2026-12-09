# claims.csv：页面中的定量断言 -> 来源产物与过滤条件
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages(library(data.table))
fl <- fread(file.path(P$evid, "sample_flow.csv")); we <- fread(file.path(P$evid, "weather_effects.csv"))
sm <- fread(file.path(P$evid, "spatial_run_summary.csv")); stb <- fread(file.path(P$evid, "spatial_stability.csv"))
m <- readRDS(file.path(P$work, "community_metrics.rds")); a <- m[period == "2018-2024"]
wc <- fread(file.path(P$evid, "weather_group_counts.csv")); dg <- fread(file.path(P$evid, "weather_weight_diagnostics.csv"))
w1 <- we[scenario == "main"]; fm <- function(x) format(round(x), big.mark = ",")
cl <- function(id, text, src, filt, val, disp) data.table(claim_id = id, text = text, source = src, filter = filt, value = val, display = disp)
claims <- rbind(
 cl("C01", "crashes in 2018-2024 window", "evidence/sample_flow.csv", "crashes_core", fl[2, n], fm(fl[2, n])),
 cl("C02", "crashes in spatial population", "evidence/sample_flow.csv", "crashes_spatial", fl[5, n], fm(fl[5, n])),
 cl("C03", "severe crashes (spatial pop.)", "community_metrics 2018-2024", "sum severe_crash_count", sum(a$severe_crash_count), fm(sum(a$severe_crash_count))),
 cl("C04", "known-severity crashes", "community_metrics 2018-2024", "sum severity_known_count", sum(a$severity_known_count), fm(sum(a$severity_known_count))),
 cl("C05", "unknown-severity crashes", "community_metrics 2018-2024", "sum severity_unknown_count", sum(a$severity_unknown_count), fm(sum(a$severity_unknown_count))),
 cl("C06", "Austin crash count", "community_metrics 2018-2024", "AUSTIN", a[community_name == "AUSTIN", crash_count], fm(a[community_name == "AUSTIN", crash_count])),
 cl("C07", "Austin severe crashes", "community_metrics 2018-2024", "AUSTIN", a[community_name == "AUSTIN", severe_crash_count], fm(a[community_name == "AUSTIN", severe_crash_count])),
 cl("C08", "Burnside severe share", "community_metrics 2018-2024", "BURNSIDE, known>=100", a[community_name == "BURNSIDE", severe_share], sprintf("%.1f%%", 100 * a[community_name == "BURNSIDE", severe_share])),
 cl("C09", "Beverly severe share", "community_metrics 2018-2024", "BEVERLY", a[community_name == "BEVERLY", severe_share], sprintf("%.1f%%", 100 * a[community_name == "BEVERLY", severe_share])),
 cl("C10", "high-value Gi* cells (1 km main)", "spatial_run_summary.csv", "main_1000_2018-2024", sm[run_id == "main_1000_2018-2024", high], as.character(sm[run_id == "main_1000_2018-2024", high])),
 cl("C11", "recent window retains main high area", "spatial_stability.csv", "sens_1000_2022-2024", stb[run_id == "sens_1000_2022-2024", share_of_main_high_retained], sprintf("%.0f%%", 100 * stb[run_id == "sens_1000_2022-2024", share_of_main_high_retained])),
 cl("C12", "500 m retains main high area", "spatial_stability.csv", "sens_500_2018-2024", stb[run_id == "sens_500_2018-2024", share_of_main_high_retained], sprintf("%.0f%%", 100 * stb[run_id == "sens_500_2018-2024", share_of_main_high_retained])),
 cl("C13", "rain severe share %", "weather_group_counts.csv", "RAIN", wc[group == "RAIN", severe_share], sprintf("%.2f", 100 * wc[group == "RAIN", severe_share])),
 cl("C14", "clear severe share %", "weather_group_counts.csv", "CLEAR", wc[group == "CLEAR", severe_share], sprintf("%.2f", 100 * wc[group == "CLEAR", severe_share])),
 cl("C15", "raw diff pp", "weather_effects.csv", "main", w1$raw_diff_pp, sprintf("%+.2f", w1$raw_diff_pp)),
 cl("C16", "adjusted diff pp", "weather_effects.csv", "main", w1$adj_diff_pp, sprintf("%+.2f", w1$adj_diff_pp)),
 cl("C17", "adjusted CI low", "weather_effects.csv", "main", w1$adj_ci_low, sprintf("%+.2f", w1$adj_ci_low)),
 cl("C18", "adjusted CI high", "weather_effects.csv", "main", w1$adj_ci_high, sprintf("%+.2f", w1$adj_ci_high)),
 cl("C19", "2018-2019 adjusted diff pp", "weather_effects.csv", "period_2018_2019", we[scenario == "period_2018_2019", adj_diff_pp], sprintf("%+.2f", we[scenario == "period_2018_2019", adj_diff_pp])),
 cl("C20", "2022-2024 adjusted diff pp", "weather_effects.csv", "period_2022_2024", we[scenario == "period_2022_2024", adj_diff_pp], sprintf("%+.2f", we[scenario == "period_2022_2024", adj_diff_pp])),
 cl("C21", "max weighted |SMD|", "weather_balance.csv", "all covariates", readRDS(file.path(P$work, "weather_status_pre_bootstrap.rds"))$max_abs_smd_weighted, sprintf("%.3f", readRDS(file.path(P$work, "weather_status_pre_bootstrap.rds"))$max_abs_smd_weighted)),
 cl("C22", "ESS ratio rain %", "weather_weight_diagnostics.csv", "RAIN", dg[group == "RAIN", ess_ratio], sprintf("%.0f", 100 * dg[group == "RAIN", ess_ratio])))
fwrite(claims, file.path(P$evid, "claims.csv")); print(claims[, .(claim_id, display)])
