# 重跑验证（T29）

## 评审修改后的全量重跑（2026-12-08）
- `Rscript scripts/run_all.R --stage all --force`，退出码 0，约 18 分钟（19:28–19:47）。
- 与重跑前基线（`work/.../baseline_before_rerun.md5`）比对 `evidence/*.csv` 与公开数据：变化的只有 `spatial_results.csv`（仅 `z_perm` 列）、`weather_results.json`（仅 bootstrap 记录字段）、`metadata.json`（仅生成日期）、`weather_effects.csv`（新增记录列；原有数值最大差 1.4e-13）、`claims.csv` 与 `source_manifest.csv`（校验和变化，未做逐列比对；claims 已由页面锚点核对），新增 `weather_bootstrap_failures.csv`（空）。其余逐位一致。
- Bootstrap：5 场景 × 500 次全部收敛（最多 7 次迭代），报错/未收敛/非有限均为 0。
- 重跑后再次执行 `run_all.R --stage all`：六阶段全部判定为最新并跳过。
- 无旧清洗文件的情形：临时副本中跑 audit+clean 成功，`sample_flow.csv` 与项目一致（仅验证到 clean 阶段）。

- 阶段依赖与指纹缓存：`work/chicago-road-safety/.stage_*`；脚本、配置、输入文件大小或上游阶段变化时重跑。
- `renv.lock` 已快照（114+ 包）。注意：`renv::status()` 仍提示与项目不同步，原因是未用 DESCRIPTION，脚本里的包通过 `packages.R` 记录；未影响运行。
- 系统依赖：sf 需要 GDAL/GEOS/PROJ（本机用 CRAN 二进制）。R 4.4.3、Quarto 1.7.34。
- 局限：未在另一台机器或干净克隆上执行 `renv::restore()` 验证；原始 600 MB 数据不在仓库中。
- 渲染：`quarto render` 成功；`docs/` 50 个文件、5.5 MB。
