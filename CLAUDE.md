# CLAUDE.md

MATLAB pipeline for EMG-EMG wavelet coherence during gait (stages a→h; see README.md, docs/reproduce.md). Work directly on `main`, with no branches: Lio works alone on the repo (decided 2026-11-27, when all branches were merged into `main` and deleted). Lio commits from their own terminal, so give the `git add` / `git commit` commands rather than committing. Nothing is pushed without the user's say-so.

## Working rules

- Repo path (since 2026-10-24, OneDrive renamed the mount): `~/Library/CloudStorage/OneDrive-UniversitedeMontreal–YosraCherni-LioGrienenberger-MScepfl/Codes/EMG-EMG-coh`. Data and `mat_data/` live outside OneDrive, set in the git-ignored `config/local_paths.m`.
- `core.fileMode` is `false` in this repo: OneDrive flips permission bits.
- Run MATLAB with `/Applications/MATLAB_R2025b.app/bin/matlab -batch`, using script files (multi-line `-batch` strings get mangled). Start MATLAB from the repo root, or run `startup`.
- Cleanup work must not change which cycles are analysed unless that change is the point of the work. Archive outputs (move, never delete) before a rerun, and verify against the archive.
- One commit per phase, ending with the `Co-Authored-By` line.
- d_a has an interactive `pause`, so stages a–e are not rerun unattended.

## Key decisions

- **HighBeta + Gamma only (decided 2026-10-26).** No Alpha and no Beta 13–30: below 20 Hz the EMG is dominated by movement artifact (`docs/delsys_bandwidth_check.md`).
  - The band-set toggle `C.analysis.band_set` stays, with `highbeta_gamma` as the analysis; `beta_gamma` and `alpha_beta_gamma` are comparison only.
  - Their 2026-10-25 results are archived in `attic/ResultsArchive/_archive_alpha_beta_sets_2026-10/` and `mat_data/_archive_alpha_beta_sets_2026-10/`; the comparison is recorded in `docs/acquisition.md` ("Earlier comparison with lower bands").
- **The primary analysis uses only ≥ 20 Hz**: bands HighBeta [20 30] and Gamma [31 60] Hz, decided 2026-10-24. The Delsys high-pass (10 or 20 Hz) cannot be confirmed for every participant, and below 20 Hz cycle-locked movement artifact inflates coherence. Every stage loops over the band list; band names have no underscore (they prefix columns such as `HighBeta_AUC_norm`). Stage b's 8–450 Hz band-pass stays.
- Primary model: `AUC_norm ~ AgeYears_z * condition + (1|subject)` per pair (TAprox_TAdist, SOL_GM) and band, POI scope, `equalized` source, legs averaged.
- **Co-active metric (decided 2026-11-27).** The metrics average only the POI instants where both muscles are in a burst in ≥ 50 % of the cycles that build the map (`C.analysis.coherence_metric = "coactive"`, `C.g_coherence.params.poi_gating`, `compute_coactive_poi_gating`). Coherence means common drive only while both pools fire (`docs/crosstalk_controls.md`).
  - `"poi"` (the whole POI, used until then) stays as a sensitivity analysis.
  - Folders: `mat_coherence_data/bands_<set>_coactive/` and `mat_stats_data/…_coactive/`; in `Results/`, `tables/{g_coherence,h_stats}/` (co-active) and `…_wholepoi/` (whole POI). Stage f is shared.
  - Verified: `"coactive"` reproduces cc4 (per signal ≤ 1e-15, models identical); `"poi"` reproduces the earlier outputs exactly (0 difference).
  - The read-only checks in `Tools/` (audit, controls, validity checks) call `config_emg('coherence_metric', "poi")`: they check the whole-POI results.
  - Results (Holm):
    - TA HighBeta age 0.0014 (0.0008 before the 20 Hz edge fix; holds in every stage h sensitivity variant, ≤ 0.010);
    - TA Gamma age 0.015 (borderline with quadratic age 0.06, raw + log cycles 0.05, cycle-bias-corrected 0.06; it was already borderline in the last two with the whole POI);
    - TA Gamma condition 0.058;
    - SOL_GM: no effect;
    - no interactions.
  - The TA age effect lies in early swing (67–76 %, cc5).
  - Stage h also runs SnPM on the spectrum against age in years and `h_cycle_profile_spm` (coherence along the cycle on the common co-active window; `C.h_stats.cycle_profile`), added 2026-11-28; see `docs/reproduce.md`.
- Effects coding, REML and Satterthwaite DF for every stage-h model (`C.h_stats.lme`, `fit_h_lme`, `get_lme_term_stats`). The interaction is kept.
- Holm correction per term across the pair × band models (currently 4).
- Wavelet transforms run per trial run (`C.g_coherence.params.transform_scope = "per_trial"`, `context_policy = "trial_run_safe"`, `min_pad_sec = 0.6`), not over the glued kept cycles.
- Vendored toolboxes stay as they are (BTK, spm1d, wtc-r16).

## What each phase changed

Repo cleanup (tag `results-final-2026-10` → `5851876`; results unchanged):

| Phase | Change |
|---|---|
| 1 | Made the repo runnable on a clean MATLAB; added `Tools/check_repo` |
| 2 | Retired dead code and tidied the layout (`attic/`) |
| 3 | Removed debug leftovers and global side effects |
| 4 | Resolved duplicate filenames; added detection of shadowing copies |
| 5a, 5b | Deleted overridden and unread config settings (the `C` struct is identical) |
| 6 | Fixed latent bugs in switched-off stages |

Follow-ups:
- `ae69497`: SPM spectrum tests, stale metadata, plot guards.
- `c61ccbb`: cluster p-values (were all NaN).
- `b5fcf1d`, `27cf7fd`, `b88268b`: acquisition audit and docs. The native sampling rate is unknown; the 963 Hz feature is a harmonic of the sensors' 74 Hz auxiliary-channel comb.
- Branch `qc-spectral-fullsignal` (2026-10-26): d_b line-noise and spectral-shape checks use a Welch spectrum of the whole signal (were: first 10 s), and the 0–5 Hz rule is gone (it could not fail on the band-passed signal). Only d_b rerun: `QC_bursts_summary.csv` byte-identical, same 39 failed signals (all-zero channels; analysed: CTL_65 right SOL), so e–h unchanged. Check: `Tools/check_spectral_qc_full_signal.m` → `Results/checks/d_b_spectral_qc_full_signal/`. Archive: `_archive_before_fullsignal_specqc_2026-10/`.
- `54a6eef`, `23edfa5` (2026-11-28), two fixes, then g → h and the Tools checks rerun:
  - **20 Hz edge:** the wavelet grid comes from 1./period and stores 20 Hz as 19.99999996 Hz. `freq >= 20` therefore dropped the lower HighBeta bin, while the AUC still divided by 10 Hz. Every band mask in g, h and Tools now uses `freq_in_band` (tolerance 1e-6 Hz); stage f and the Welch-based audits use exact frequencies and are unchanged.
  - **spm1d cluster endpoints** are 0-based node coordinates and were read as 1-based. Spectrum clusters had been shifted by −1 Hz, cycle clusters by −0.1 %.
  - **Verified:** same 415 rows; Gamma values and cycle counts identical; HighBeta AUC ×1.12 in the median (1.03–1.32). TA HighBeta age p_Holm went from 0.0008 to 0.0014 (co-active) and from 0.0005 to 0.0008 (whole POI). No conclusion changed, in h or in the Tools checks.
  - **Archive:** `_archive_before_20hz_edge_fix_2026-11/` (mat_data and attic/ResultsArchive).
  - New in cc5 / `h_cycle_profile_spm`: a short TA HighBeta age group × surface cluster at 14.5–15.8 % (1.4 % of the cycle). It is reported, not interpreted.

Correctness round, 2026-10-24 (plan: `~/.claude/plans/ok-good-now-to-melodic-puffin.md`):

| Commit | Change |
|---|---|
| `6fb92c9` | Stage f stores `cycle_trial_id` / `cycle_run_id` (masks identical; 927/927 pairs have run ids) |
| `bc1cc4d` | Stage g per-trial transforms. Audit: old scope reproduces old g exactly; fix shifts TA Alpha by about −1%, Beta and Gamma by nothing measurable |
| `ce113d5` | Stage h statistics: effects coding, REML, Satterthwaite, Holm, figures read the primary table, age post hoc per subject, Bonferroni SPM follow-ups, sensitivity table, `_stale_*/` archiving |
| `515d7b0` | ≥ 20 Hz bands; Alpha/Beta/Gamma hard-coding removed from f, g, h, i |
| (docs) | `docs/acquisition.md` results and rationale, README, `docs/reproduce.md`, this file, baselines |

Rerun f → g → h (21 min) verified:
- Gamma cycle masks and analysed cycles are identical.
- FULL and HighBeta only gained cycles (+395 cycles, 394 → 411 signals).
- N_common is still 10.
- A hand refit reproduces the table (≤ 1e-13), as does Holm recomputed by hand.
- The mean of the per-condition slopes equals the age estimate.

Results (Holm):
- TA HighBeta age p = 0.0005.
- TA Gamma age p = 0.028 and condition p = 0.0006.
- SOL_GM HighBeta age p = 0.028: holds with log(age) (0.025), not with quadratic age (0.08).
- No interactions.

Gait (2026-10-25, `gait_*` steps, `docs/gait_manipulation_check.md`):
- The surfaces slow and shorten gait and make it more variable at every age; young children are the most affected.
- Adjusting for walking speed leaves the coherence age effects in place. Co-active metric, after the 20 Hz edge fix (2026-11-28): TA HighBeta age p_Holm = 0.010 (dimensionless speed) / 4.8e-5 (m/s); TA Gamma age 0.042 / 0.010. Whole POI (before): TA Gamma age 0.050 with dimensionless speed, SOL_GM HighBeta age 0.094 with m/s.
- 9 participants have no pelvis markers (heel speed used). CTL_72 is an outlier at 2 m/s, kept in.
- Checks (2026-11, `Tools/gait_checks/` → `Results/checks/gait_checks/`, doc §3):
  - The parameters recompute exactly from the C3D files.
  - Kept coherence cycles are like the dropped ones of the same leg, but fewer are kept on High.
  - On the 4 reduced datasets the surface effect holds pooled over ages; per age group it holds for TA but loses power for SOL–GM.
  - Nexus events are the ground truth. Against an independent detection (Zeni), the sign of the stance and double-support surface effect flips, so both are supplementary only.
  - The main gait figures show 4 parameters: speed, stride length, step width, stride-time CV.

`Results/` holds only current outputs (layout since 2026-11-28, `Results/README.md`):
- `tables/` and `figures/`, one folder per stage (`f_cycle_qc`, `g_coherence`, `h_stats`, `gait`, plus `*_wholepoi` for the sensitivity metric);
- `checks/` for the Tools checks;
- `qc_diagnostics/` for the per-burst and per-signal outputs of a–f;
- `exploratory/`.

Only `tables/`, `figures/`, `checks/` and `Results/README.md` are tracked, without `.mat` and `.log`. A comparison band set writes to `other_band_sets/`. Everything older is in `attic/ResultsArchive/` (git-ignored, with MANIFEST.csv). The latest previous outputs are in `_archive_before_20hz_edge_fix_2026-11/` (2026-11-28). Older outputs are in `mat_data/_archive_before_20hz_2026-10/` and `attic/ResultsArchive/_archive_before_20hz_2026-10/` (and the older `_archive_before_junction_fix_2026-10/`, `_archive_before_correctness_round/`).

Added 2026-10-26:
- **Pooled coherence** per age group × surface × pair (Amjad 1997) is the stage-h step `h_pooled_coherence` (`C.h_stats.pooled`); see `docs/pooled_coherence.md`.
- **Delsys bandwidth check:** `Tools/delsys_bandwidth_check/` → `Results/checks/acquisition_audit/delsys_bandwidth_check/`; see `docs/delsys_bandwidth_check.md`.
- **No `analysis/` folder any more:** checks of the data live in `Tools/`, outputs in `Results/checks/`, reports in `docs/`.

Added 2026-10-27 and 2026-11-27 (both read-only; pipeline and results unchanged):
- **Validity checks** (`Tools/validity_checks/`, `docs/validity_checks.md`):
  - Both pairs share a zero-lag, inverted-polarity component (probable cross-talk), strongest in young children's TA.
  - Coherence does not follow muscle activity inside the POI.
  - Pooled coherence magnifies the age differences through phase consistency.
- **Artifact band audit** (`Tools/artifact_band_audit/s1…s7`, `docs/artifact_band_audit.md`; revert tag `before-artifact-audit`). It answers a colleague's objection that small artifacts escape the QC.
  - Envelope runs < 50 ms (`min_run_1`) and the inter-burst background are never checked, but carry 5–8 % of the analysed 20–60 Hz energy and look like muscle activity.
  - The d_b + d_a QC also protects the 20–60 Hz band; relaxing d_a is not supported.
  - An extra 18 Hz high-pass changes HighBeta by about −1.5 % and Gamma by 0 %.
  - Cycle-shuffled coherence sits at the 1/N floor.
  - The TA age and TA Gamma condition effects hold in every variant. SOL_GM HighBeta age is fragile: p_Holm is 0.07 without the cycle-locked part and 0.08 without outlier cycles.
  - The burst QC rules (`medfreq`, d_a) separate physiological from artifact bursts. Band-specific checks go beside them, not instead, and the QC stays the method.
- **Cross-talk controls** (`Tools/crosstalk_controls/cc1…cc6`, `docs/crosstalk_controls.md`). The question is common drive (a) against shared signal on both electrodes (b).
  - The TA age effect (HighBeta, Gamma) survives three tests: subtracting a silent-phase baseline, partialling out SOL/GM, and restricting the metric to co-active instants (also with a common window that equalises duration and phase composition). It sits mainly in the swing burst.
  - TAdist–SOL share a zero-lag component as strongly as TAprox–TAdist, but it does not drive TA–TA coherence.
  - With active instants only, the TA Gamma surface effect weakens (p_Holm 0.06 at θ 0.5) and the SOL_GM HighBeta age effect disappears; the latter lives in early stance where SOL–GM are inactive.
  - Intramuscular volume conduction of the TA cannot be excluded.
  - The partial-coherence formulas are tested in `cc_test_partial_coherence.m`.
  - cc6 (2026-11-28) is a methods figure, the article's Supplementary Fig. S4. It shows that the AUC uses each signal's own co-active instants, and that the common window serves only the SPM along the cycle.

## Open

1. Stages a–e were all rerun on 2026-10-24 between 08:05 and 08:52, probably from all-on switches. Not yet confirmed with the user that this was intended; the archives and every result since build on that run.
2. Interpretation of the zero-lag shared component: the leg-wide and silent-phase explanations are ruled out for the TA age effect (`docs/crosstalk_controls.md`). Intramuscular volume conduction of the TA remains possible and goes in the article's limitations. The co-active metric is now primary (see Key decisions). Not yet done:
   - stage i reads the stage h / g folders of the current metric and has not been rerun on the co-active outputs. The gait steps were rerun on 2026-11-28: only the speed sensitivity changed (TA age effects hold with either speed measure; `docs/gait_manipulation_check.md` §2);
   - Lio still has to confirm the switch with their supervisors.
3. Junction residual: stage b filters across trial boundaries (would need a rerun of a–e to fix).
4. 55 cycles start at sample 1: a Nexus heel strike before the recording start is mapped to sample 1 by `get_event_indices`. This affects 34 of 7,792 kept Gamma cycles; a fix needs a rerun of a–e (`docs/gait_manipulation_check.md` §4, item 9).
5. Stage l (`Functions/time_domain_analysis/l_spm_envelope_analysis.m`, switched off) still reads spm1d cluster endpoints as 1-based (`endpoints - 1`), the error fixed in g/h on 2026-11-28. It needs fixing before stage l is used.
