# T23: 静态图 V02-V07 (SVG+PNG)
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(sf); library(ggplot2); library(patchwork)})
FIG <- file.path(P$pub, "figures")
wr <- function(x, w = 85) paste(strwrap(x, w), collapse = "\n")
save2 <- function(p, name, w, h) { ggsave(file.path(FIG, paste0(name, ".svg")), p, width = w, height = h); ggsave(file.path(FIG, paste0(name, ".png")), p, width = w, height = h, dpi = 150) }
col <- c(high = "#b2182b", low = "#2166ac", not_significant = "#e8e8e8", not_testable = "white")
lab <- c(high = "High-value cluster", low = "Low-value cluster", not_significant = "No significant cluster", not_testable = "Not testable")
th <- theme_void(base_size = 11) + theme(plot.title = element_text(face = "bold", size = 12), legend.position = "bottom")
S <- readRDS(file.path(P$work, "spatial_runs.rds")); B <- readRDS(file.path(P$work, "boundaries_26916.rds"))
city <- B$city; comm <- B$comm
gmap <- function(run, s, title, subtitle = NULL) {
  g <- S$grids[[as.character(s)]]; r <- S$res[run_id == run]
  g <- merge(g, r[, .(grid_id, cluster, severe_crash_count)], by = "grid_id", all.x = TRUE)
  g$cluster[is.na(g$cluster)] <- "not_testable"
  g$cluster <- factor(g$cluster, levels = names(col))
  ggplot() + geom_sf(data = g, aes(fill = cluster), colour = NA) + geom_sf(data = comm, fill = NA, colour = "grey55", linewidth = .15) +
    geom_sf(data = city, fill = NA, colour = "black", linewidth = .4) +
    scale_fill_manual(values = col, labels = lab, name = NULL, drop = FALSE) + labs(title = title, subtitle = subtitle) + th
}
# V01 静态后备图：2024 年事故总数（与交互默认视图相同的色阶）
m <- readRDS(file.path(P$work, "community_metrics.rds"))[period == "2024"]
brk <- c(0, 250, 500, 1000, 2000, 3500, 5000, Inf); pal <- c("#fff7bc", "#fee391", "#fec44f", "#fe9929", "#ec7014", "#cc4c02", "#8c2d04")
cm <- merge(comm, m[, .(community_id, crash_count)], by = "community_id")
cm$bin <- cut(cm$crash_count, brk, right = FALSE, labels = c("0-249", "250-499", "500-999", "1,000-1,999", "2,000-3,499", "3,500-4,999", "5,000+"))
v01 <- ggplot(cm) + geom_sf(aes(fill = bin), colour = "white", linewidth = .2) + scale_fill_manual(values = setNames(pal, levels(cm$bin)), name = "Crashes, 2024", drop = FALSE) +
  labs(title = "Recorded crashes by community area, 2024", subtitle = "Static fallback of the interactive explorer default view", caption = "Unit: crashes. Not exposure-adjusted.") + th + theme(legend.position = "right")
save2(v01, "v01_fallback_2024_crashes", 6.5, 7.5)
# V02
nm <- S$res[run_id == "main_1000_2018-2024", .(h = sum(cluster == "high"), l = sum(cluster == "low"))]
v02 <- gmap("main_1000_2018-2024", 1000, "Severe-crash hot spots: West Side, downtown and a South Side cluster",
  wr(sprintf("Gi* on fatal/incapacitating-injury crash counts, 1 km grid, 2018-2024. %d high / %d low cells; BH q < 0.05, 9,999 permutations. Blue low-value cells sit at the city edges (O'Hare, far southeast).", nm$h, nm$l), 70)) +
  labs(caption = "Counts of crashes, not exposure-adjusted risk. Clusters are not causal.")
save2(v02, "v02_gistar_main", 7, 8.5)
# V03
ng <- function(...) gmap(...) + guides(fill = "none")
v03 <- wrap_plots(ng("sens_500_2018-2024", 500, "500 m grid"), ng("main_1000_2018-2024", 1000, "1 km grid (main)"),
  ng("sens_2000_2018-2024", 2000, "2 km grid"), ng("sens_1000_2022-2024", 1000, "1 km, 2022-2024"),
  gmap("sens_1000_interior_only", 1000, "1 km, boundary cells dropped"), ncol = 2, guides = "collect") +
  plot_annotation(title = "Spatial clusters under alternative grids, windows and boundary handling") & theme(legend.position = "bottom")
ggsave(file.path(FIG, "v03_sensitivity.png"), v03, width = 9, height = 12, dpi = 130)  # SVG 过大(>5MB)，只发 PNG
# V05, V06
ov <- readRDS(file.path(P$work, "overlap_plot.rds"))
coh <- fread(file.path(P$evid, "weather_group_counts.csv"))
ov <- ov + labs(subtitle = wr(sprintf("Both groups share support (rain n = %s, clear n = %s). Unweighted; 200k-row random sample for plotting.", format(coh[group == "RAIN", n], big.mark = ","), format(coh[group == "CLEAR", n], big.mark = ",")), 80))
save2(ov, "v05_overlap", 7, 4.2)
bal <- fread(file.path(P$evid, "weather_balance.csv"))
bal[, var := fcase(covariate == "prop.score", "propensity score", grepl("^community", covariate), "community (77 levels)", grepl("^year_f", covariate), "year",
  grepl("^month_f", covariate), "month", grepl("^dow", covariate), "weekday", grepl("^hour_band", covariate), "hour band",
  grepl("^speed_band", covariate), "speed band", grepl("^trafficway", covariate), "trafficway group")]
bm <- bal[, .(Unweighted = max(abs(Diff.Un), na.rm = TRUE), `IPW weighted` = max(abs(Diff.Adj), na.rm = TRUE)), by = var]
bl <- melt(bm, id.vars = "var", variable.name = "sample", value.name = "smd")
bl[, var := factor(var, levels = bm[order(Unweighted), var])]
v06 <- ggplot(bl, aes(smd, var, colour = sample, shape = sample)) + geom_vline(xintercept = 0.1, linetype = "dashed") +
  geom_point(size = 3) + scale_colour_manual(values = c("#d95f02", "#1b9e77"), name = NULL) + scale_shape_manual(values = c(17, 16), name = NULL) +
  labs(title = "Covariate balance before and after IPW", subtitle = wr("Largest absolute standardized mean difference across levels of each covariate (rain vs clear). Dashed line = 0.1 target. The propensity score is shown as a diagnostic only.", 80),
       x = "Max absolute standardized mean difference", y = NULL) + theme_minimal(base_size = 11) + theme(legend.position = "bottom", plot.title = element_text(face = "bold"))
save2(v06, "v06_balance", 7, 4.6)
# V07：仅状态 A 画估计图；状态 B 删除旧图，避免过期估计留在站点
if (readRDS(file.path(P$work, "weather_status_pre_bootstrap.rds"))$status != "A") {
  unlink(file.path(FIG, c("v07_effects.svg", "v07_effects.png")))
  stop("天气诊断状态不是 A：不生成 V07；需按提案 §6.4 改写页面后再导出")
}
we <- fread(file.path(P$evid, "weather_effects.csv"))
dd <- rbind(we[scenario == "main", .(label = "Raw difference", est = raw_diff_pp, lo = raw_ci_low, hi = raw_ci_high)],
            we[, .(label = c(main = "Adjusted (IPW) - main", trim_1_99 = "Adjusted, weights trimmed 1/99%", complete_records = "Adjusted, complete records",
                             period_2018_2019 = "Adjusted, 2018-2019 only", period_2022_2024 = "Adjusted, 2022-2024 only")[scenario], est = adj_diff_pp, lo = adj_ci_low, hi = adj_ci_high)])
dd[, label := factor(label, levels = rev(label))]
v07 <- ggplot(dd, aes(est, label)) + geom_vline(xintercept = 0, linetype = "dashed", colour = "grey40") +
  geom_pointrange(aes(xmin = lo, xmax = hi, shape = grepl("Raw", label)), colour = "#34495e", size = .5) +
  scale_shape_manual(values = c(16, 17), guide = "none") +
  labs(title = "Rain vs clear: difference in severe-crash share (pp)",
       subtitle = wr("Rain minus clear, recorded Chicago crashes 2018-2024. Point = estimate, bar = 95% CI (date-clustered bootstrap, 500 resamples). Triangle = unadjusted.", 90),
       x = "Percentage points", y = NULL, caption = "Association in recorded crashes; not a causal effect of rain.") + theme_minimal(base_size = 11) + theme(plot.title = element_text(face = "bold"))
save2(v07, "v07_effects", 8, 4.2)
log_msg("figures done")

# 封面 (1200x630)
cv <- gmap("main_1000_2018-2024", 1000, "") + guides(fill = "none") + labs(title = NULL) + theme(plot.margin = margin(10, 10, 10, 10))
txt <- ggplot() + annotate("text", x = 0, y = .62, label = "Chicago Road Safety", hjust = 0, size = 11, fontface = "bold") +
  annotate("text", x = 0, y = .48, label = "Spatial patterns and weather analysis", hjust = 0, size = 6) +
  annotate("text", x = 0, y = .34, label = "762,138 recorded crashes, 2018-2024\nGi* hot spots | IPW rain study | interactive map", hjust = 0, size = 4.6, lineheight = 1.1, colour = "grey30") +
  xlim(0, 1) + ylim(0, 1) + theme_void()
ggsave(file.path(P$pub, "cover.png"), txt + cv + plot_layout(widths = c(1.5, 1)), width = 12, height = 6.3, dpi = 100, bg = "white")
