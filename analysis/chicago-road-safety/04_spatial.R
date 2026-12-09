# T12-T14: 网格计数、Gi*、敏感性
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(sf); library(spdep)})
sf_use_s2(FALSE)
core <- readRDS(file.path(P$work, "crashes_core.rds")); sp <- core[in_spatial == TRUE]
B <- readRDS(file.path(P$work, "boundaries_26916.rds")); city <- B$city; comm <- B$comm
S <- cfg$spatial
bb <- st_bbox(city)
origin <- c(floor(bb["xmin"] / 2000) * 2000, floor(bb["ymin"] / 2000) * 2000)  # 与 500/1000/2000 共用原点
names(origin) <- c("x", "y")

make_grid <- function(s) {
  g <- st_make_grid(city, cellsize = s, offset = origin, what = "polygons")
  g <- st_sf(geometry = g, crs = st_crs(city))
  g$col <- round((st_coordinates(st_centroid(st_geometry(g)))[, 1] - s / 2 - origin["x"]) / s)
  g$row <- round((st_coordinates(st_centroid(st_geometry(g)))[, 2] - s / 2 - origin["y"]) / s)
  inter <- suppressWarnings(st_intersection(g, st_geometry(city)))
  a <- tapply(as.numeric(st_area(inter)), paste(inter$col, inter$row), sum)
  g$area_in_city <- as.numeric(a[paste(g$col, g$row)])
  g <- g[!is.na(g$area_in_city) & g$area_in_city > 0, ]
  g$grid_id <- sprintf("s%d_c%d_r%d", s, g$col, g$row)
  g$cell_size_m <- s; g$boundary_cell <- g$area_in_city < 0.999 * s^2
  cc <- st_coordinates(st_centroid(st_geometry(g))); g$cx <- cc[, 1]; g$cy <- cc[, 2]
  g
}
count_cells <- function(g, pts, s) {
  pc <- floor((pts$x_m - origin["x"]) / s); pr <- floor((pts$y_m - origin["y"]) / s)
  id <- sprintf("s%d_c%d_r%d", s, pc, pr)
  m <- match(id, g$grid_id)
  stopifnot(!anyNA(m))   # 每起事故必须落入某个相交格子（点在城市内）
  list(crash = tabulate(m, nrow(g)), severe = tabulate(m[pts$severe_flag %in% 1L], nrow(g)))
}

run_gi <- function(g, cnt, s, run_id, period, subset = NULL) {
  g <- g; g$crash_count <- cnt$crash; g$severe_crash_count <- cnt$severe
  idx <- if (is.null(subset)) seq_len(nrow(g)) else which(subset)
  gg <- g[idx, ]
  xy <- cbind(gg$cx, gg$cy)
  nb <- dnearneigh(xy, 0, S$neighbour_factor * s)
  nn <- card(nb)                                  # 不含自身的邻居数
  lw <- nb2listw(include.self(nb), style = "B", zero.policy = TRUE)
  x <- gg$severe_crash_count
  set.seed(S$seed)
  res <- localG_perm(x, lw, nsim = S$nsim, alternative = "two.sided", iseed = S$seed, zero.policy = TRUE)
  it <- attr(res, "internals")
  cn <- colnames(it)
  psim <- it[, "Pr(z != E(Gi)) Sim"]
  out <- data.table(run_id = run_id, grid_id = gg$grid_id, cell_size_m = s, period = period,
    crash_count = gg$crash_count, severe_crash_count = x, boundary_cell = gg$boundary_cell,
    n_neighbours = nn, gi_star = as.numeric(it[, "Gi"]), expected_gi = as.numeric(it[, "E.Gi"]),
    z_perm = as.numeric(it[, "StdDev.Gi"]),  # 置换均值/方差标准化；as.numeric(res) 是解析值
    p_value = as.numeric(psim))
  # 不可检验: 无其他邻居、或邻域内全为常数(方差为0/NaN)
  out[, testable := n_neighbours > 0 & is.finite(z_perm) & is.finite(p_value)]
  out[, q_value := NA_real_]; out[testable == TRUE, q_value := p.adjust(p_value, "BH")]
  out[, cluster := fcase(!testable, "not_testable",
                         q_value < S$alpha & gi_star > expected_gi, "high",
                         q_value < S$alpha & gi_star < expected_gi, "low", default = "not_significant")]
  out[, cx := gg$cx][, cy := gg$cy]
  out
}

runs <- list(); grids <- list()
spec <- list(
  list(id = "main_1000_2018-2024", s = 1000, yrs = cfg$window$years, per = "2018-2024"),
  list(id = "sens_500_2018-2024",  s = 500,  yrs = cfg$window$years, per = "2018-2024"),
  list(id = "sens_2000_2018-2024", s = 2000, yrs = cfg$window$years, per = "2018-2024"),
  list(id = "sens_1000_2022-2024", s = 1000, yrs = S$recent_years,   per = "2022-2024"),
  list(id = "sens_1000_interior_only", s = 1000, yrs = cfg$window$years, per = "2018-2024", interior = TRUE))
recon <- list()
for (sp_i in spec) {
  s <- sp_i$s
  if (is.null(grids[[as.character(s)]])) grids[[as.character(s)]] <- make_grid(s)
  g <- grids[[as.character(s)]]
  pts <- sp[year %in% sp_i$yrs]
  cnt <- count_cells(g, pts, s)
  stopifnot(sum(cnt$crash) == nrow(pts), sum(cnt$severe) == sum(pts$severe_flag %in% 1L))
  recon[[sp_i$id]] <- data.table(run_id = sp_i$id, n_cells = nrow(g), n_zero_cells = sum(cnt$crash == 0),
     crashes_in_points = nrow(pts), crashes_in_cells = sum(cnt$crash), severe_in_points = sum(pts$severe_flag %in% 1L), severe_in_cells = sum(cnt$severe))
  log_msg("run", sp_i$id, "cells", nrow(g))
  runs[[sp_i$id]] <- run_gi(g, cnt, s, sp_i$id, sp_i$per, subset = if (isTRUE(sp_i$interior)) !g$boundary_cell else NULL)
}
res <- rbindlist(runs)
fwrite(res[, !c("cx", "cy")], file.path(P$pub, "data", "spatial_results.csv"))
rec <- rbindlist(recon); fwrite(rec, file.path(P$evid, "grid_reconciliation.csv")); print(rec)
summ <- res[, .(n_cells = .N, n_testable = sum(testable), high = sum(cluster == "high"), low = sum(cluster == "low"),
                ns = sum(cluster == "not_significant"), not_testable = sum(cluster == "not_testable")), by = run_id]
fwrite(summ, file.path(P$evid, "spatial_run_summary.csv")); print(summ)
saveRDS(list(res = res, grids = grids, origin = origin), file.path(P$work, "spatial_runs.rds"))

# ---- 稳定性：公共 250 m 点叠置 ----
cp <- st_make_grid(city, cellsize = 250, offset = origin, what = "centers"); cp <- cp[lengths(st_intersects(cp, city)) > 0]
cxy <- st_coordinates(cp); cdt <- data.table(x = cxy[, 1], y = cxy[, 2])
ch <- st_intersects(cp, comm); cdt[, community_name := vapply(ch, function(h) if (length(h)) comm$community_name[h[1]] else NA_character_, "")]
for (r in names(runs)) {
  s <- runs[[r]]$cell_size_m[1]
  id <- sprintf("s%d_c%d_r%d", s, floor((cdt$x - origin["x"]) / s), floor((cdt$y - origin["y"]) / s))
  cl <- runs[[r]]$cluster[match(id, runs[[r]]$grid_id)]
  cdt[, (r) := fifelse(is.na(cl), "outside_run", cl)]
}
mainhi <- cdt[["main_1000_2018-2024"]] == "high"
stab <- rbindlist(lapply(names(runs), function(r) {
  hi <- cdt[[r]] == "high"
  data.table(run_id = r, high_area_km2 = sum(hi) * 0.0625, jaccard_with_main = sum(hi & mainhi) / sum(hi | mainhi),
             share_of_main_high_retained = sum(hi & mainhi) / sum(mainhi))
}))
fwrite(stab, file.path(P$evid, "spatial_stability.csv")); print(stab)
comm_hi <- rbindlist(lapply(names(runs), function(r) {
  d <- cdt[!is.na(community_name), .(hi_pts = sum(get(r) == "high"), pts = .N), by = community_name]
  d[, `:=`(run_id = r, share_high = hi_pts / pts)]
  d[hi_pts > 0]
}))
fwrite(comm_hi[order(run_id, -share_high)], file.path(P$evid, "spatial_high_by_community.csv"))
print(comm_hi[run_id == "main_1000_2018-2024"][order(-share_high)][1:10])
log_msg("spatial done")
