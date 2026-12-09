# T16-T20 主脚本：队列、WeightIt 倾向得分与诊断（bootstrap 在 05b_bootstrap.R）
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(WeightIt); library(cobalt); library(ggplot2)})
W <- cfg$weather
core <- readRDS(file.path(P$work, "crashes_core.rds")); sp <- core[in_spatial == TRUE]

# ---- T16 队列 ----
flow <- data.table(step = "crashes_spatial", n = nrow(sp))
wx_ex <- sp[!WEATHER_CONDITION %in% c(W$treated, W$control), .N, by = WEATHER_CONDITION][order(-N)]
c1 <- sp[WEATHER_CONDITION %in% c(W$treated, W$control)]
flow <- rbind(flow, data.table(step = "RAIN or CLEAR", n = nrow(c1)))
c2 <- c1[severity_known == TRUE]
flow <- rbind(flow, data.table(step = "severity known (analysis cohort)", n = nrow(c2)))
d <- copy(c2)
d[, `:=`(T = as.integer(WEATHER_CONDITION == W$treated), Y = as.integer(severe_flag), date = as.Date(crash_wall))]
d[, speed_band := fcase(is.na(POSTED_SPEED_LIMIT_n) | POSTED_SPEED_LIMIT_n == 0 | POSTED_SPEED_LIMIT_n > 80, "unknown",
                        POSTED_SPEED_LIMIT_n <= 25, "<=25", POSTED_SPEED_LIMIT_n <= 30, "30", POSTED_SPEED_LIMIT_n <= 35, "35", default = "40+")]
d[, trafficway_group := fcase(
  TRAFFICWAY_TYPE == "NOT DIVIDED", "NOT DIVIDED", grepl("^DIVIDED", TRAFFICWAY_TYPE), "DIVIDED", TRAFFICWAY_TYPE == "ONE-WAY", "ONE-WAY",
  TRAFFICWAY_TYPE == "FOUR WAY", "FOUR WAY", TRAFFICWAY_TYPE == "PARKING LOT", "PARKING LOT",
  TRAFFICWAY_TYPE %in% c("T-INTERSECTION","Y-INTERSECTION","L-INTERSECTION","FIVE POINT, OR MORE","UNKNOWN INTERSECTION TYPE","ROUNDABOUT"), "INTERSECTION_OTHER",
  TRAFFICWAY_TYPE %in% c("ALLEY","DRIVEWAY","CENTER TURN LANE","RAMP","TRAFFIC ROUTE","OTHER"), "OTHER",
  default = "UNKNOWN")]
d[, hour_band := cut(CRASH_HOUR_n, c(-1, 5, 9, 15, 19, 23), labels = c("00-05","06-09","10-15","16-19","20-23"))]
d[, `:=`(community = factor(community_id, levels = sort(unique(community_id))), year_f = factor(year), month_f = factor(CRASH_MONTH_n),
         dow = factor(CRASH_DAY_OF_WEEK_n), speed_band = factor(speed_band), trafficway_group = factor(trafficway_group))]
d[, complete := speed_band != "unknown" & trafficway_group != "UNKNOWN"]
stopifnot(!anyNA(d[, .(T, Y, community, year_f, month_f, dow, hour_band, speed_band, trafficway_group, date)]))
coh <- d[, .(n = .N, severe_events = sum(Y), severe_share = mean(Y)), by = .(group = fifelse(T == 1, "RAIN", "CLEAR"))]
fwrite(flow, file.path(P$evid, "weather_cohort_flow.csv")); fwrite(wx_ex, file.path(P$evid, "weather_excluded_categories.csv"))
fwrite(coh, file.path(P$evid, "weather_group_counts.csv")); print(flow); print(coh)
saveRDS(d, file.path(P$work, "weather_cohort.rds"))

covs <- c("community", "year_f", "month_f", "dow", "hour_band", "speed_band", "trafficway_group")
fml <- as.formula(paste("T ~", paste(covs, collapse = " + ")))

# ---- T17 倾向得分与权重 ----
wt <- weightit(fml, data = as.data.frame(d), method = "glm", estimand = "ATE")
d[, `:=`(ps = wt$ps, w = wt$weights)]
stopifnot(all(is.finite(d$w)), all(d$ps > 0 & d$ps < 1))
# 校验：权重 = T/e + (1-T)/(1-e)
stopifnot(max(abs(d$w - (d$T / d$ps + (1 - d$T) / (1 - d$ps)))) < 1e-8)
saveRDS(list(formula = deparse(fml), converged = TRUE, n = nrow(d)), file.path(P$work, "ps_model_summary.rds"))

# ---- T18 诊断 ----
ess <- function(w) sum(w)^2 / sum(w^2)
diag_tab <- d[, .(n = .N, events = sum(Y), ess = ess(w), ess_ratio = ess(w) / .N, w_p50 = quantile(w, .5), w_p99 = quantile(w, .99),
                  w_max = max(w), ps_min = min(ps), ps_max = max(ps)), by = .(group = fifelse(T == 1, "RAIN", "CLEAR"))]
diag_tab[, extreme_w_share := c(d[T == 0, mean(w > 10)], d[T == 1, mean(w > 10)])[match(group, c("CLEAR", "RAIN"))]]
fwrite(diag_tab, file.path(P$evid, "weather_weight_diagnostics.csv")); print(diag_tab)
bt <- bal.tab(wt, stats = "mean.diffs", un = TRUE, abs = TRUE, thresholds = c(m = W$smd_target), binary = "std")
bdf <- as.data.table(bt$Balance, keep.rownames = "covariate")
fwrite(bdf, file.path(P$evid, "weather_balance.csv"))
# 每个原始变量最大 |SMD|（含各哑变量水平）
setnames(bdf, c("Diff.Un", "Diff.Adj"), c("smd_unweighted", "smd_weighted"))
maxsmd <- bdf[, .(max_abs_smd_unweighted = max(abs(smd_unweighted), na.rm = TRUE), max_abs_smd_weighted = max(abs(smd_weighted), na.rm = TRUE))]
print(maxsmd)
lp <- love.plot(wt, binary = "std", abs = TRUE, thresholds = c(m = W$smd_target), var.order = "unadjusted", stars = "none",
                colors = c("#d95f02", "#1b9e77"), shapes = c(17, 16), sample.names = c("Unweighted", "IPW (ATE)")) +
  labs(title = "Covariate balance before and after IPW (rain vs clear)", x = "Absolute standardized mean difference") + theme_minimal(base_size = 10)
saveRDS(lp, file.path(P$work, "love_plot.rds"))
ov <- ggplot(d[sample(.N, min(.N, 200000))], aes(ps, fill = factor(T, labels = c("Clear", "Rain")))) +
  geom_density(alpha = .5, colour = NA) + scale_fill_manual(values = c("#1b9e77", "#7570b3"), name = NULL) +
  labs(title = "Propensity score overlap: rain vs clear", x = "Estimated P(rain | covariates)", y = "Density") + theme_minimal(base_size = 11)
saveRDS(ov, file.path(P$work, "overlap_plot.rds"))
ps_q <- d[, .(q01 = quantile(ps, .01), q50 = quantile(ps, .5), q99 = quantile(ps, .99)), by = T]; print(ps_q)

# ---- 点估计（概率差，百分点）----
est <- function(dd, w) { p1 <- sum(w * dd$Y * dd$T) / sum(w * dd$T); p0 <- sum(w * dd$Y * (1 - dd$T)) / sum(w * (1 - dd$T)); c(p1 = p1, p0 = p0, diff_pp = 100 * (p1 - p0)) }
raw <- est(d, rep(1, nrow(d))); adj <- est(d, d$w)
pt <- data.table(estimate = c("raw", "ipw_ate"), p_rain = c(raw[1], adj[1]), p_clear = c(raw[2], adj[2]), diff_pp = c(raw[3], adj[3]))
fwrite(pt, file.path(P$evid, "weather_point_estimates.csv")); print(pt)
smd_ok <- maxsmd$max_abs_smd_weighted < W$smd_target
ess_ok <- all(diag_tab$ess_ratio >= 0.5)
overlap_ok <- all(ps_q$q01 > 0.001 & ps_q$q99 < 0.999) && (ps_q[T == 1, q01] < ps_q[T == 0, q99])
status <- if (smd_ok && ess_ok && overlap_ok) "A" else "B"
st <- list(status = status, smd_ok = smd_ok, ess_ok = ess_ok, overlap_ok = overlap_ok, max_abs_smd_weighted = maxsmd$max_abs_smd_weighted)
saveRDS(st, file.path(P$work, "weather_status_pre_bootstrap.rds")); print(st)
log_msg("weather diagnostics done")
