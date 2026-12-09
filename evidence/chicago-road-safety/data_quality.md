# 数据质量说明（T08）

## 样本流转 (原始 -> crashes_core -> crashes_spatial)
|step                               |      n|
|:----------------------------------|------:|
|raw_file_rows                      | 998397|
|in_window_2018_2024 (crashes_core) | 768789|
|coord_ok                           | 762728|
|in_city                            | 762238|
|unique_community (crashes_spatial) | 762138|

## 排除原因
|stage_result       |      n|    pct|
|:------------------|------:|------:|
|crashes_spatial    | 762138| 99.135|
|coord_missing      |   6017|  0.783|
|outside_city       |    490|  0.064|
|no_community_match |    100|  0.013|
|coord_zero         |     44|  0.006|

## 被排除与被纳入记录的比较
|grp                          |      n| severe_share_known| unknown_share|
|:----------------------------|------:|------------------:|-------------:|
|included (crashes_spatial)   | 762138|             0.0189|        0.0023|
|excluded (no valid location) |   6651|             0.0157|        0.0023|

按年份占比见 `quality_excluded_by_year.csv`。

### RAIN/CLEAR 构成（仅这两类）
|grp                          |WEATHER_CONDITION |      n|  share|
|:----------------------------|:-----------------|------:|------:|
|included (crashes_spatial)   |CLEAR             | 596757| 0.9012|
|included (crashes_spatial)   |RAIN              |  65391| 0.0988|
|excluded (no valid location) |RAIN              |    687| 0.1180|
|excluded (no valid location) |CLEAR             |   5133| 0.8820|

## 解读与局限
- 坐标缺失的记录占 crashes_core 的约 0.8%，主要原因是记录缺失而非随机已验证；被排除记录的严重伤亡占比、未知占比见上表，**偏差方向未解决**，社区地图仅描述有位置记录。
- 严重伤亡结局未知的记录单独计数，不计为安全事故。
- 与旧清洗表按 ID 对照：新空间总体与旧表社区一致（见 legacy_diff.csv）；旧表另有 270 条因落在城市边界外被本次排除，320 条旧表无社区。
- 社区多边形存在微小重叠片段（见 boundary_audit.csv），但无事故落入多社区交叠处（n_comm_hits>1 为 0）。

## 天气分析队列
_待 T16 补充。_
