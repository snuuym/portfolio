# Data Analysis Portfolio

Quarto website with a first project: **Chicago Road Safety: Spatial Patterns and Weather Analysis** (traffic crashes 2018–2024).

## Layout
| Path | Content |
|---|---|
| `analysis/chicago-road-safety/` | R scripts 00–09 (audit → clean → metrics → spatial → weather → export/figures) |
| `scripts/` | `run_all.R` (staged runner), `check_results.R` (numeric/page/publish checks), tests |
| `projects/`, `index.qmd`, `templates/project.qmd` | Site pages and the reusable project template |
| `assets/` | CSS, Leaflet 1.9.4 (vendored), explorer JS, public summary data and figures |
| `plans/chicago-road-safety/analysis_protocol_public.md` | Weather-study analysis protocol |
| `evidence/chicago-road-safety/` | Audits, source manifest, diagnostics, `claims.csv`, check records (some notes in Chinese) |
| `work/` | Intermediate caches (not tracked, not published) |
| `docs/` | Rendered site (GitHub Pages source: `main` branch `/docs`) |

## Reproduce
1. Download the three datasets and put them in one folder, using the file names in `config/chicago.yml` (or edit the names there; portal shapefile exports get a new random name):
   [crashes](https://data.cityofchicago.org/d/85ca-t3if) (CSV), [city boundary](https://data.cityofchicago.org/d/qqq8-j68g) (GeoJSON), [community areas](https://data.cityofchicago.org/d/igwz-8jzy) (shapefile, in `Boundaries/`).
   Then `cp config/local.example.yml config/local.yml` and point `materials_dir` at that folder.
   The portal updates daily, so a fresh download will not match the 2025-11-02 snapshot; SHA-256 hashes of the snapshot are in `assets/chicago-road-safety/files/source_files.csv`.
   `crashes_clean.csv` (output of the earlier school project) is optional and only used for a comparison audit.
2. `Rscript -e 'renv::restore()'` (system needs GDAL/GEOS/PROJ for `sf`).
3. `Rscript scripts/run_all.R --stage all` (allow about an hour, mostly the bootstrap; stages: audit, clean, metrics, spatial, weather, export). A stage is skipped only if its scripts, config, input contents and upstream stages are unchanged and its outputs exist; `--force` reruns. `sh scripts/test_run_all.sh` checks this behaviour.
4. `Rscript scripts/check_results.R` then `quarto render`; preview with `quarto preview --no-browser`.

## Add another project
Copy `templates/project.qmd` to `projects/<slug>/index.qmd`, fill every field, add the page to `project.render` and `navbar` in `_quarto.yml`, and add a card to `projects/index.qmd`. Put public data and figures under `assets/<slug>/` and list them in `project.resources`.

## Raw data
The 600 MB crash CSV and boundary files are not committed. Source: City of Chicago Data Portal, Traffic Crashes – Crashes.

## Publishing
Site: https://snuuym.github.io/portfolio/ (GitHub Pages, `main` branch, `/docs`). After editing, run `quarto render`, `touch docs/.nojekyll`, then commit and push.
