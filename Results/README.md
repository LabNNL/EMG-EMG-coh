# Results

Outputs of the current analysis: HighBeta [20 30] and Gamma [31 60] Hz, co-active metric. Paths are set in `config/config_emg.m` (`C.paths`). Older outputs are in `attic/ResultsArchive/` (git-ignored, with `MANIFEST.csv`).

| Folder | Contents | In git |
|---|---|---|
| `tables/` | Tables and model reports of stages f, g, h and the gait analysis | yes |
| `figures/` | The matching figures, one subfolder per stage | yes |
| `checks/` | Read-only checks from `Tools/`, one subfolder per check (CSV, PNG; no `.mat`) | yes |
| `qc_diagnostics/` | Per-burst tables and per-signal figures of stages a–f | no |
| `exploratory/` | `Tools/exploratory` analyses | no |
| `_reference_tables/` | Reference copy for `Tools/check_against_baseline` | no |
| `other_band_sets/` | Outputs of a comparison band set (`C.analysis.band_set`), if one is run | no |

## tables/ and figures/

| Subfolder | Stage | What it holds |
|---|---|---|
| `f_cycle_qc/` | f | Cycle selection, retained signals and cycles, cross-talk screen |
| `g_coherence/` | g | Coherence summary per signal (co-active metric) |
| `g_coherence_wholepoi/` | g | The same with the whole-POI metric (sensitivity analysis) |
| `h_stats/` | h | Primary models, sensitivity models, spectra, coherence along the cycle, pooled coherence (co-active metric). The main tables are in `h_stats/tables/`, for example `CONTINUOUS_AGE_LME_TABLE.csv` |
| `h_stats_wholepoi/` | h | The same with the whole-POI metric (sensitivity analysis) |
| `gait/` | gait | Gait parameters, surface manipulation check, speed sensitivity |

## checks/

| Subfolder | Report |
|---|---|
| `acquisition_audit/` | `docs/acquisition.md`, `docs/delsys_bandwidth_check.md` |
| `artifact_band_audit/` | `docs/artifact_band_audit.md` |
| `crosstalk_controls/` | `docs/crosstalk_controls.md` |
| `validity_checks/` | `docs/validity_checks.md` |
| `gait_checks/` | `docs/gait_manipulation_check.md` §3 |
| `d_b_spectral_qc_full_signal/` | `Tools/check_spectral_qc_full_signal.m` |

The checks in `artifact_band_audit/`, `crosstalk_controls/` and `validity_checks/` were run on the whole-POI metric; see each report.
