# IRLS 与 glm 对照；强制不收敛能被识别
suppressPackageStartupMessages(library(Matrix)); source("analysis/chicago-road-safety/irls.R")
set.seed(1); n <- 5000; d <- data.frame(a = factor(sample(letters[1:5], n, TRUE)), b = factor(sample(1:3, n, TRUE)))
y <- rbinom(n, 1, plogis(-2 + 0.4 * as.integer(d$a) - 0.2 * as.integer(d$b))); f <- rpois(n, 1)
X <- sparse.model.matrix(~ a + b, d)
r <- fit_ps(X, y, f); g <- suppressWarnings(glm(y ~ a + b, binomial, d, weights = f))
stopifnot(r$converged, max(abs(r$ps - predict(g, d, type = "response"))) < 1e-5)
stopifnot(!fit_ps(X, y, f, iters = 1)$converged)
cat("irls tests passed\n")
