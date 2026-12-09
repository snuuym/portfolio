# T19-T20: 按日期 cluster bootstrap（每次重估倾向模型）+ 预设敏感性
source("analysis/chicago-road-safety/helpers.R")
suppressPackageStartupMessages({library(data.table); library(Matrix); library(parallel)})
W <- cfg$weather
d <- readRDS(file.path(P$work, "weather_cohort.rds"))
covs <- c("community", "year_f", "month_f", "dow", "hour_band", "speed_band", "trafficway_group")
X <- sparse.model.matrix(as.formula(paste("~", paste(covs, collapse = "+"))), data = as.data.frame(d))
Tt <- d$T; Y <- d$Y
dates <- as.integer(factor(d$date)); nd <- max(dates)

source("analysis/chicago-road-safety/irls.R")
wquant <- function(x, w, probs) { o <- order(x); cw <- cumsum(w[o]) / sum(w); vapply(probs, function(p) x[o][which(cw >= p)[1]], 0) }
estimate <- function(freq, rows, trim = FALSE) {
  idx <- which(rows & freq > 0)
  Xs <- X[idx, , drop = FALSE]; t <- Tt[idx]; y <- Y[idx]; f <- freq[idx]
  fit <- fit_ps(Xs, t, f); e <- fit$ps
  w <- t / e + (1 - t) / (1 - e)
  if (trim) for (g in 0:1) { q <- wquant(w[t == g], f[t == g], W$trim_quantiles); k <- t == g; w[k] <- pmin(pmax(w[k], q[1]), q[2]) }
  fw <- f * w
  p1 <- sum(fw * y * t) / sum(fw * t); p0 <- sum(fw * y * (1 - t)) / sum(fw * (1 - t))
  r1 <- sum(f * y * t) / sum(f * t); r0 <- sum(f * y * (1 - t)) / sum(f * (1 - t))
  c(adj_pp = 100 * (p1 - p0), raw_pp = 100 * (r1 - r0), n = sum(f), events_rain = sum(f * y * t), events_clear = sum(f * y * (1 - t)), n_rain = sum(f * t), n_clear = sum(f * (1 - t)),
    converged = as.numeric(fit$converged), iterations = fit$iterations)
}
yr <- as.integer(as.character(d$year_f))
scen <- list(
  main = list(rows = rep(TRUE, nrow(d)), trim = FALSE),
  trim_1_99 = list(rows = rep(TRUE, nrow(d)), trim = TRUE),
  complete_records = list(rows = d$complete, trim = FALSE),
  period_2018_2019 = list(rows = yr <= 2019, trim = FALSE),
  period_2022_2024 = list(rows = yr >= 2022, trim = FALSE))
B <- W$bootstrap_reps
# 验证：IRLS 点估计与 WeightIt 点估计一致
ref <- fread(file.path(P$evid, "weather_point_estimates.csv"))[estimate == "ipw_ate", diff_pp]
mine <- estimate(rep(1, nrow(d)), rep(TRUE, nrow(d)))["adj_pp"]
cat("IRLS adj_pp =", mine, " WeightIt adj_pp =", ref, "\n"); stopifnot(abs(mine - ref) < 1e-4)

res <- list(); fails <- list()
for (nm in names(scen)) {
  s <- scen[[nm]]; t0 <- Sys.time()
  pt <- estimate(rep(1, nrow(d)), s$rows, s$trim)
  if (pt["converged"] != 1) stop("全样本倾向模型未收敛: ", nm)
  RNGkind("L'Ecuyer-CMRG"); set.seed(W$seed + match(nm, names(scen)))
  seeds <- sample.int(1e9, B)
  reps <- mclapply(seq_len(B), function(b) {
    set.seed(seeds[b]); cnt <- tabulate(sample.int(nd, nd, replace = TRUE), nd)
    tryCatch(estimate(cnt[dates], s$rows, s$trim), error = function(e) conditionMessage(e))
  }, mc.cores = 8)
  # 三类分开记录：报错、未收敛、非有限估计；只有其余进入区间
  errored <- !vapply(reps, is.numeric, NA)
  M <- do.call(rbind, reps[!errored])
  nonconv <- M[, "converged"] != 1
  nonfinite <- !nonconv & !(is.finite(M[, "adj_pp"]) & is.finite(M[, "raw_pp"]))
  use <- !nonconv & !nonfinite
  fail_log <- data.table(scenario = nm, replicate = c(which(errored), which(!errored)[!use]),
    reason = c(vapply(reps[errored], function(x) paste(as.character(x), collapse = " "), ""), ifelse(nonconv[!use], "not converged", "non-finite estimate")))
  fails[[nm]] <- fail_log
  if (sum(use) < 0.95 * B) stop(nm, ": 有效重复不足 95% (", sum(use), "/", B, ")")
  max_iter <- max(M[use, "iterations"]); M <- M[use, , drop = FALSE]
  ci <- function(v) quantile(v, c(.025, .975), names = FALSE)
  res[[nm]] <- data.table(scenario = nm, n = pt["n"], n_rain = pt["n_rain"], n_clear = pt["n_clear"], events_rain = pt["events_rain"], events_clear = pt["events_clear"],
    raw_diff_pp = pt["raw_pp"], raw_ci_low = ci(M[, "raw_pp"])[1], raw_ci_high = ci(M[, "raw_pp"])[2],
    adj_diff_pp = pt["adj_pp"], adj_ci_low = ci(M[, "adj_pp"])[1], adj_ci_high = ci(M[, "adj_pp"])[2],
    boot_requested = B, boot_ok = sum(use), boot_errors = sum(errored), boot_nonconverged = sum(nonconv),
    boot_nonfinite = sum(nonfinite), boot_failed = B - sum(use), max_iterations = max_iter, seed = W$seed + match(nm, names(scen)))
  log_msg(nm, "done in", round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1), "min"); print(res[[nm]])
}
out <- rbindlist(res)
fwrite(rbindlist(fails), file.path(P$evid, "weather_bootstrap_failures.csv"))
fwrite(out, file.path(P$evid, "weather_effects.csv")); saveRDS(out, file.path(P$work, "weather_effects.rds"))
