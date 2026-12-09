# 稀疏 IRLS logistic（极小岭项处理重采样中缺失的水平），freq = 频数权重。
# 返回概率与收敛状态：系数或拟合概率的最大变化 < tol，且结果全部有限。
fit_ps <- function(X, y, freq, iters = 50, tol = 1e-8) {
  p <- ncol(X); beta <- numeric(p); eta <- rep(qlogis(sum(freq * y) / sum(freq)), nrow(X))
  beta[1] <- eta[1]; ridge <- Matrix::Diagonal(p, 1e-6)
  converged <- FALSE; it <- 0L
  for (i in seq_len(iters)) {
    it <- i
    mu <- plogis(eta); wv <- freq * mu * (1 - mu); z <- eta + (y - mu) / pmax(mu * (1 - mu), 1e-10)
    A <- Matrix::crossprod(X, X * wv) + ridge; b <- Matrix::crossprod(X, wv * z)
    nb <- as.numeric(Matrix::solve(A, b)); eta <- as.numeric(X %*% nb)
    if (!all(is.finite(nb))) break
    done <- max(abs(nb - beta)) < tol || max(abs(plogis(eta) - mu)) < tol
    beta <- nb
    if (done) { converged <- TRUE; break }
  }
  ps <- plogis(eta)
  list(ps = ps, converged = converged && all(is.finite(ps)) && all(ps > 0 & ps < 1), iterations = it)
}
