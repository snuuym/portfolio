#!/usr/bin/env Rscript
# 用法: Rscript scripts/run_all.R --stage {audit|clean|metrics|spatial|weather|export|all} [--force]
# 指定阶段时先递归检查全部上游。阶段仅在指纹（脚本、配置、输入内容、上游指纹）未变
# 且全部输出仍在时跳过。--force 只强制重跑请求的阶段及其上游。
args <- commandArgs(trailingOnly = TRUE)
stage <- if ("--stage" %in% args) args[which(args == "--stage") + 1] else "all"; force <- "--force" %in% args
A <- "analysis/chicago-road-safety"; W <- "work/chicago-road-safety"
E <- "evidence/chicago-road-safety"; P <- "assets/chicago-road-safety"
S <- list(audit = c("00_manifest.R", "01_audit.R"), clean = "02_clean.R", metrics = c("03_metrics.R", "08_quality.R"),
          spatial = "04_spatial.R", weather = c("05_weather.R", "05b_bootstrap.R", "09_dag.R"),
          export = c("06c_public_files.R", "06_export.R", "06b_claims.R", "07_figures.R"))
extra <- list(weather = "irls.R")   # 被阶段脚本 source 的文件
deps <- list(audit = NULL, clean = "audit", metrics = "clean", spatial = "metrics", weather = "metrics", export = c("spatial", "weather"))
OUT <- list(
  audit = c(file.path(E, c("source_manifest.csv", "audit_raw.csv", "audit_weather_categories.csv")), file.path(W, "crashes_parsed.rds")),
  clean = c(file.path(W, c("crashes_core.rds", "boundaries_26916.rds")), file.path(E, "sample_flow.csv")),
  metrics = c(file.path(W, "community_metrics.rds"), file.path(E, c("metric_dictionary.csv", "data_quality.md"))),
  spatial = c(file.path(W, "spatial_runs.rds"), file.path(P, "data/spatial_results.csv"), file.path(E, c("spatial_run_summary.csv", "spatial_stability.csv"))),
  weather = c(file.path(W, c("weather_cohort.rds", "weather_effects.rds", "love_plot.rds", "overlap_plot.rds")), file.path(E, "weather_effects.csv"), file.path(P, "figures/dag.png")),
  export = c(file.path(P, "data", c("communities.geojson", "community_metrics.json", "weather_results.json", "metadata.json")),
             file.path(P, "files/source_files.csv"), file.path(E, "claims.csv"),
             file.path(P, "figures", c("v02_gistar_main.png", "v03_sensitivity.png", "v07_effects.png"))))
if ("--list-outputs" %in% args) { cat(unlist(OUT), sep = "\n"); quit(save = "no") }
order <- names(S); stopifnot(stage %in% c(order, "all"))
if (!file.exists("config/chicago.yml")) stop("请在仓库根目录运行")
marker <- function(s) file.path(W, paste0(".stage_", s))
hash_text <- function(x) { t <- tempfile(); on.exit(unlink(t)); writeLines(x, t); unname(tools::md5sum(t)) }
input_files <- function() {
  d <- yaml::read_yaml("config/local.yml")$materials_dir; f <- yaml::read_yaml("config/chicago.yml")$files
  shp_set <- if (!is.null(f$community_shp)) list.files(file.path(d, dirname(f$community_shp)), full.names = TRUE) else character()
  all <- unique(c(file.path(d, unlist(f)), shp_set))
  all[file.exists(all)]
}
fingerprint <- function(s, upstream) {
  src <- c(file.path(A, c(S[[s]], extra[[s]], "helpers.R")), "config/chicago.yml", "config/local.yml")
  if (s == "export") src <- c(src, "plans/chicago-road-safety/analysis_protocol_public.md", "renv.lock")
  inp <- if (s == "audit" || s == "clean") input_files() else character()   # 按内容哈希，不只看大小
  hash_text(c(paste(src, unname(tools::md5sum(src[file.exists(src)])[src])), paste(basename(inp), unname(tools::md5sum(inp))), upstream))
}
checked <- new.env()
ensure <- function(s) {
  if (!is.null(checked[[s]])) return(checked[[s]])
  upstream <- vapply(deps[[s]], ensure, "")          # 递归：先核验上游指纹
  h <- fingerprint(s, upstream)
  fresh <- !force && file.exists(marker(s)) && identical(readLines(marker(s), warn = FALSE)[1], h) && all(file.exists(OUT[[s]]))
  if (fresh) cat("== stage", s, ": up to date, skipped\n") else {
    if (file.exists(marker(s))) unlink(marker(s))    # 中途失败时不留下“已完成”标记
    for (x in S[[s]]) { cat("==== stage:", s, "/", x, "====\n"); source(file.path(A, x), local = new.env()) }
    missing <- OUT[[s]][!file.exists(OUT[[s]])]; if (length(missing)) stop("阶段 ", s, " 未生成: ", paste(missing, collapse = ", "))
    dir.create(W, recursive = TRUE, showWarnings = FALSE); writeLines(h, marker(s))
  }
  assign(s, h, envir = checked); h
}
for (s in if (stage == "all") order else stage) invisible(ensure(s))
