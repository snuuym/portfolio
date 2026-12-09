# 指标规则代表性测试
source("analysis/chicago-road-safety/helpers.R")
s <- derive_severity(c(0,1,0,NA,NA,0,-1,0), c(0,0,2,3,NA,NA,0,NA))
stopifnot(identical(s$severe_flag, c(0L,1L,1L,1L,NA,NA,NA,NA)))
stopifnot(identical(s$severity_known, c(TRUE,TRUE,TRUE,TRUE,FALSE,FALSE,FALSE,FALSE)))
w <- wilson(0, 0); stopifnot(is.na(w$lo))
w <- wilson(5, 100); stopifnot(w$lo > 0.01, w$hi < 0.12)
cat("metric tests passed\n")
