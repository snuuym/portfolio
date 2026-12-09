Rain versus clear: analysis protocol (English summary of the working document)

Status of this document
Written on 2026-12-06, before any adjusted estimate was computed. It is NOT a pre-registration:
the unadjusted severe-crash share by weather category had already been printed during the data
audit, and there is no time-stamped record that a third party could verify.

Comparison
Exposure: officer-recorded weather RAIN (1) vs CLEAR (0). Other categories are excluded.
Outcome: at least one fatal or incapacitating injury. Unknown severity is excluded.
Population: recorded, geolocated crashes, 2018-2024. Estimate: rain minus clear, percentage points.

Interpretation limit
Only recorded crashes are observed. Weather may affect whether a crash happens or is recorded,
and traffic volume and behaviour are unmeasured. Results are an adjusted association, not a
causal effect of rain.

Covariates
Community area, year, month, weekday, hour band (00-05, 06-09, 10-15, 16-19, 20-23),
speed-limit band (<=25, 30, 35, 40+, unknown; 0 or >80 counts as unknown), trafficway group
(not divided, divided, one-way, four way, parking lot, other intersection, other, unknown).
Excluded because weather can affect them or they are outcomes: road surface, lighting,
crash type, damage, tow and injury fields.

Method
Logistic propensity model; inverse-probability (ATE) weights T/e + (1-T)/(1-e).
Bootstrap over calendar dates, 500 resamples, propensity model re-fitted each time.

Pre-set diagnostic rule
Report an adjusted estimate only if every weighted |standardized mean difference| < 0.1,
effective sample size is at least 50% in each group, and the propensity scores overlap.

Pre-set sensitivity analyses
Weights trimmed at the 1st/99th percentile within group; complete records only;
2018-2019 and 2022-2024 separately.
