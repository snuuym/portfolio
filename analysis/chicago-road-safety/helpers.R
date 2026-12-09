# 共用函数：配置读取、路径、日志
suppressPackageStartupMessages({library(yaml)})

proj_root <- function() {
  r <- normalizePath(".", mustWork = TRUE)
  while (!file.exists(file.path(r, "config", "chicago.yml"))) {
    p <- dirname(r); if (p == r) stop("找不到项目根（config/chicago.yml）"); r <- p
  }
  r
}
ROOT <- proj_root()
cfg <- local({
  c1 <- yaml::read_yaml(file.path(ROOT, "config", "chicago.yml"))
  lp <- file.path(ROOT, "config", "local.yml")
  if (!file.exists(lp)) stop("缺少 config/local.yml，参见 local.example.yml")
  c1$local <- yaml::read_yaml(lp); c1
})
mat <- function(key) file.path(cfg$local$materials_dir, cfg$files[[key]])
P <- list(
  work = file.path(ROOT, "work", "chicago-road-safety"),
  evid = file.path(ROOT, "evidence", "chicago-road-safety"),
  pub  = file.path(ROOT, "assets", "chicago-road-safety"),
  plans= file.path(ROOT, "plans", "chicago-road-safety")
)
for (d in unlist(P)) dir.create(d, recursive = TRUE, showWarnings = FALSE)
log_msg <- function(...) cat(format(Sys.time(), "%H:%M:%S"), "|", ..., "\n")
write_tsv <- function(x, path) data.table::fwrite(x, path, sep = "\t")

# ---- 指标规则（提案 §4.2）----
# 返回 list(severe_flag, severity_known)；无效值(NA/负数)视为缺失
derive_severity <- function(fatal, incap) {
  f <- ifelse(!is.na(fatal) & fatal >= 0, fatal, NA_real_)
  i <- ifelse(!is.na(incap) & incap >= 0, incap, NA_real_)
  pos <- (!is.na(f) & f > 0) | (!is.na(i) & i > 0)
  zero <- !is.na(f) & !is.na(i) & f == 0 & i == 0
  known <- pos | zero
  list(severe_flag = ifelse(known, as.integer(pos), NA_integer_), severity_known = known)
}
wilson <- function(x, n, z = 1.959964) {
  p <- x / n; d <- 1 + z^2 / n
  c0 <- (p + z^2 / (2 * n)) / d; h <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / d
  list(lo = ifelse(n > 0, pmax(0, c0 - h), NA_real_), hi = ifelse(n > 0, pmin(1, c0 + h), NA_real_))
}
