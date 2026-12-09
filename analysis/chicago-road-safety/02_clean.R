# T06: 空间匹配与分层总体 (crashes_core -> crashes_spatial)
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(sf)})
sf_use_s2(FALSE)  # 在 EPSG:26916 平面坐标中做相交，不用球面
crs_p <- cfg$crs$projected
cr <- readRDS(file.path(P$work, "crashes_parsed.rds"))
core <- cr[in_window == TRUE & !is.na(CRASH_RECORD_ID)]
stopifnot(!anyDuplicated(core$CRASH_RECORD_ID))
log_msg("crashes_core:", nrow(core))

# 边界：验证并转投影
comm <- st_read(mat("community_shp"), quiet = TRUE)
comm <- comm[, c("area_numbe", "community")]
names(comm)[1:2] <- c("community_id", "community_name")
comm$community_id <- as.character(as.integer(comm$community_id))
stopifnot(all(st_is_valid(comm)), nrow(comm) == 77, !anyDuplicated(comm$community_id))
city <- st_read(mat("city_boundary"), quiet = TRUE)
stopifnot(all(st_is_valid(city)))
comm_p <- st_transform(comm, crs_p); city_p <- st_transform(city, crs_p)
# 边界一致性：社区并集与城市边界
u <- st_union(comm_p); a_city <- as.numeric(st_area(city_p)); a_comm <- as.numeric(st_area(u))
a_diff <- as.numeric(st_area(st_difference(city_p, u))); a_diff2 <- as.numeric(st_area(st_difference(u, city_p)))
ix <- suppressWarnings(st_intersection(comm_p)); n_overlap <- sum(ix$n.overlaps > 1)
bnd <- data.table(item = c("city_area_km2","community_union_area_km2","city_minus_union_km2","union_minus_city_km2","overlap_pieces","crs_epsg","crs_units"),
  value = c(a_city/1e6, a_comm/1e6, a_diff/1e6, a_diff2/1e6, n_overlap, crs_p, st_crs(comm_p)$units_gdal))
fwrite(bnd, file.path(P$evid, "boundary_audit.csv")); print(bnd)

# 坐标状态
core[, coord_status := fcase(is.na(LATITUDE_n) | is.na(LONGITUDE_n), "coord_missing",
                             LATITUDE_n == 0 | LONGITUDE_n == 0, "coord_zero",
                             default = "coord_ok")]
ok <- core[coord_status == "coord_ok"]
pts <- st_as_sf(ok[, .(CRASH_RECORD_ID, LONGITUDE_n, LATITUDE_n)], coords = c("LONGITUDE_n", "LATITUDE_n"), crs = 4326)
pts <- st_transform(pts, crs_p)
in_city <- lengths(st_intersects(pts, city_p)) > 0
hit <- st_intersects(pts, comm_p)
nhit <- lengths(hit)
ok[, `:=`(in_city = in_city, n_comm_hits = nhit)]
# 多重命中：取 community_id 数值最小者（稳定、公开规则）并记录
ok[, community_id := vapply(hit, function(h) if (length(h)) comm_p$community_id[h[which.min(as.integer(comm_p$community_id[h]))]] else NA_character_, "")]
xy <- st_coordinates(pts); ok[, `:=`(x_m = xy[, 1], y_m = xy[, 2])]
core <- merge(core, ok[, .(CRASH_RECORD_ID, in_city, n_comm_hits, community_id, x_m, y_m)], by = "CRASH_RECORD_ID", all.x = TRUE, sort = FALSE)
core[, exclusion := fcase(coord_status != "coord_ok", coord_status,
                          in_city == FALSE, "outside_city",
                          is.na(community_id), "no_community_match",
                          default = NA_character_)]
core[, in_spatial := is.na(exclusion)]
stopifnot(!anyDuplicated(core$CRASH_RECORD_ID))
excl <- core[, .(n = .N), by = .(stage_result = fifelse(in_spatial, "crashes_spatial", exclusion))][order(-n)]
excl[, pct := round(100 * n / nrow(core), 3)]
fwrite(excl, file.path(P$evid, "exclusions_spatial.csv")); print(excl)
cat("多社区命中:", sum(core$n_comm_hits > 1, na.rm = TRUE), " 城市内未命中社区:", sum(core$in_city %in% TRUE & is.na(core$community_id)), "\n")

flow <- rbind(
  data.table(step = "raw_file_rows", n = nrow(cr)),
  data.table(step = "in_window_2018_2024 (crashes_core)", n = nrow(core)),
  data.table(step = "coord_ok", n = sum(core$coord_status == "coord_ok")),
  data.table(step = "in_city", n = sum(core$in_city %in% TRUE)),
  data.table(step = "unique_community (crashes_spatial)", n = sum(core$in_spatial)))
fwrite(flow, file.path(P$evid, "sample_flow.csv")); print(flow)
flow_year <- core[, .(core = .N, spatial = sum(in_spatial)), by = year][order(year)]
fwrite(flow_year, file.path(P$evid, "sample_flow_by_year.csv"))

# 与旧清洗表按 ID 对照（可选审计：文件不存在时跳过，不影响分析）
if (file.exists(mat("crashes_clean_legacy"))) {
  old <- fread(mat("crashes_clean_legacy"), select = c("CRASH_RECORD_ID", "community"))
  old[, old_comm := toupper(trimws(community))]
  cmp <- merge(core[, .(CRASH_RECORD_ID, in_spatial, community_id, exclusion)], old[, .(CRASH_RECORD_ID, old_comm)], by = "CRASH_RECORD_ID", all.x = TRUE)
  cn <- as.data.table(st_drop_geometry(comm_p))[, .(community_id, new_comm = toupper(community_name))]
  cmp <- merge(cmp, cn, by = "community_id", all.x = TRUE)
  lg <- cmp[, .(n = .N), by = .(new_in_spatial = in_spatial, in_legacy_table = !is.na(old_comm) | CRASH_RECORD_ID %in% old$CRASH_RECORD_ID,
                                same_community = fifelse(is.na(old_comm) | is.na(new_comm), NA, old_comm == new_comm))]
  fwrite(lg, file.path(P$evid, "legacy_diff.csv")); print(lg)
  leg_ids <- old$CRASH_RECORD_ID
  cat("旧表(全期)行数:", nrow(old), " 其中落在 2018-2024 core:", sum(core$CRASH_RECORD_ID %in% leg_ids), "\n")
} else log_msg("legacy file not provided; comparison skipped")

saveRDS(core, file.path(P$work, "crashes_core.rds"))
saveRDS(list(comm = comm_p, city = city_p), file.path(P$work, "boundaries_26916.rds"))
log_msg("clean done")
