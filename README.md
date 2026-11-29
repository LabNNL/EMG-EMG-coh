# EMG-EMG Coherence During Gait

MATLAB pipeline for intra- and intermuscular (EMG-EMG) wavelet coherence during gait in control participants from early childhood to adulthood, walking in three conditions (`Flat`, `Medium`, `High`). It goes from raw `.c3d` acquisitions to cleaned, cycle-aligned muscle-pair signals, time-frequency coherence over the normalized gait cycle, and mixed-model / SPM statistics on age and surface effects.

Two secondary branches reuse the same cleaned data:

- a **time-domain branch** (activation envelopes + SPM1D), and
- a **kinematics branch**: gait parameters per cycle, as a manipulation check (do the surfaces change gait?) and as a speed control for coherence ([docs/gait_manipulation_check.md](docs/gait_manipulation_check.md)).

## Start here

New to the repository? In this order:

1. [docs/overview.md](docs/overview.md): the pipeline on one page, and a glossary of the terms used everywhere (POI, equalized, N_common, AUC_norm, run, COI...).
2. `scripts/tour_one_pair.m`: follows one muscle pair of one participant through every stage, in one figure (about 30 s, needs the data folder).
3. [docs/data_structures.md](docs/data_structures.md): what is inside the saved `.mat` files, field by field.
4. [docs/reproduce.md](docs/reproduce.md): how to regenerate the results and check them.
5. [docs/acquisition.md](docs/acquisition.md): how the EMG was recorded, why only ≥ 20 Hz is analysed, and the current results.
6. Before changing code: [docs/conventions.md](docs/conventions.md).

This README is the reference for everything else.

---

## Contents

- [Study design encoded in the config](#study-design-encoded-in-the-config)
- [Repository structure](#repository-structure)
- [Setup](#setup)
- [How to run](#how-to-run)
- [Coherence pipeline, stage by stage](#coherence-pipeline-stage-by-stage)
- [Time-domain branch](#time-domain-branch)
- [Kinematics branch](#kinematics-branch)
- [Standalone scripts](#standalone-scripts)
- [Data and output locations](#data-and-output-locations)
- [Dependencies](#dependencies)
- [Known issues](#known-issues)

---

## Study design encoded in the config

Everything below is defined in [config/config_emg.m](config/config_emg.m), which is the single source of truth for paths, cohort, parameters and run switches.

**Participants**: 80 controls (`CTL_01` … `CTL_79`, `CTL_81`), split into four age groups through hard-coded lists in `C.participants.*`, exposed as the `C.groups` map (subject → group):

| Group (code) | In figures | n |
|---|---|---|
| `JeunesEnfants` | Young children | 15 |
| `Enfants` | Children | 24 |
| `Adolescents` | Adolescents | 17 |
| `Adultes` | Adults | 24 |

The French codes are what the data, `.mat` files and tables contain. Figures show the English labels from `C.plotting.labels` (also `Femmes`/`Hommes` → Women/Men), via `display_label`.

Continuous age, sex and anthropometrics come from [Metadata/participants_metadata_EMG.csv](Metadata/participants_metadata_EMG.csv) / `.xlsx`.

**Conditions**: `Flat`, `Medium`, `High` (walking surface).
Raw files and the visual-QC spreadsheet use `Plat` instead of `Flat`; stage a renames `Plat` → `Flat` when it saves its outputs. All downstream code uses `Flat`. Do not rename raw `Plat` files unless `C.a_extract_raw.input.filename_regex` and the visual-QC parser are updated too.

**Legs**: `left`, `right` (averaged per participant at the statistics stage).

**Muscles extracted**: `TAprox`, `TAdist`, `SOL`, `GM`, `VL`, `RF`, `ST`, `GMED` (internally `EMG_<name>_Concat`).

**Muscle pairs analysed for coherence** (`C.f_final_signals.params.pairs`, `C.h_stats.analysis.pairs_to_analyze`):

| Pair | Phase of interest (POI, % gait cycle) |
|---|---|
| `TAprox_TAdist` | 60 → 20 (swing + loading, wraps around 100 %) |
| `SOL_GM` | 0 → 60 (stance) |
| `VL_RF` | 90 → 30 — *defined but currently commented out of the pair lists* |

POI windows live in `C.physio.phase_windows_pct`.

**Coherence metric** (`C.analysis.coherence_metric`, top of `config/config_emg.m`):

| Value | Instants averaged | Outputs of g and h |
|---|---|---|
| `"coactive"` (default) | POI instants where both muscles are in a burst in ≥ 50 % of the cycles of the map (`C.g_coherence.params.poi_gating`) | **the analysis** since 2026-11-27, in folders with the suffix `_coactive` |
| `"poi"` | every POI instant | the metric used until 2026-11-27; sensitivity analysis, in the folders without suffix |

The reasons and the checks are in `docs/crosstalk_controls.md`. Stage f does not depend on the metric. The read-only checks in `Tools/` use `config_emg('coherence_metric', "poi")`.

**Frequency bands**: chosen by `C.analysis.band_set` at the top of `config/config_emg.m`:

| `band_set` | Bands | |
|---|---|---|
| `"highbeta_gamma"` (default) | HighBeta 20–30, Gamma 31–60 Hz | **the analysis** |
| `"beta_gamma"` | Beta 13–30, Gamma 31–60 Hz | comparison only; results archived |
| `"alpha_beta_gamma"` | Alpha 8–12, Beta 13–30, Gamma 31–60 Hz | comparison only; the bands used until 2026-10; results archived |

**The analysis uses HighBeta and Gamma only (≥ 20 Hz).** Below 20 Hz the EMG is dominated by movement artifact:
- it shares 0.22–0.27 coherence with the same sensor's accelerometer at 8–12 Hz, and cycle QC does not remove it;
- the Delsys sensor high-pass may itself sit at 20 Hz.

Sources: [docs/acquisition.md](docs/acquisition.md) and [docs/delsys_bandwidth_check.md](docs/delsys_bandwidth_check.md).

The other two sets can still be run for comparison. Their earlier results (2026-10-25) are archived in `attic/ResultsArchive/_archive_alpha_beta_sets_2026-10/` and `mat_data/_archive_alpha_beta_sets_2026-10/`.

Each set has its own outputs for stages f, g and h (`mat_data/<stage folder>/bands_<set>/`; in `Results/`, the analysed set writes to `tables/` and `figures/`, a comparison set to `other_band_sets/bands_<set>/`) and needs its own run from stage f, because which cycles are kept depends on the lowest band. Morlet wave number 7.

---

## Repository structure

```
EMG-EMG-coh/
├── main_coherence_analysis.m        # entry point: stages a → h
├── main_time_domain_analysis.m      # entry point: j → k → l (+ optional i)
├── main_kinematics_analysis.m       # entry point: kinematics on coherence cycles
├── startup.m                        # puts the project on the MATLAB path
├── config/
│   ├── config_emg.m                 # cohort, parameters, run flags, derived paths
│   ├── local_paths.template.m       # copy to local_paths.m and set your data folder
│   └── local_paths.m                # your data folder (git-ignored)
├── scripts/                         # one-off scripts, not pipeline stages
│   ├── diagnostic_plot_heel_marker_axes.m
│   ├── participant_summary_matlab.m
│   └── tour_one_pair.m              # one pair through every stage, in one figure
├── CLAUDE.md                        # working notes: key decisions, what changed, what is open
├── docs/
│   ├── overview.md                  # start here: the pipeline on one page, glossary
│   ├── data_structures.md           # what is inside the saved .mat files
│   ├── conventions.md               # where code goes, how functions are written, how to change code safely
│   ├── acquisition.md               # recording hardware, filters, why >= 20 Hz, current results
│   └── reproduce.md                 # how to regenerate and check the reported results
├── Tools/
│   ├── check_repo.m                 # static checks over the project code
│   ├── check_against_baseline.m     # are the f/g/h tables still the same numbers?
│   ├── audit_c3d_acquisition.m      # what the .c3d files say about the recording
│   ├── delsys_bandwidth_check/      # Delsys bandwidth mode; is 8-20 Hz EMG or artifact? (docs/delsys_bandwidth_check.md)
│   ├── gait_checks/                 # gait analysis checks: plausibility, kept cycles, event timing (docs/gait_manipulation_check.md §3)
│   ├── check_spectral_qc_full_signal.m  # d_b spectral QC: first 10 s vs whole signal
│   ├── audit_wavelet_transform_scope.m  # coherence under per-trial vs concatenated transforms
│   ├── test_compute_pair_tfr.m      # synthetic checks of the stage-g transform
│   └── baseline/                    # reference check report + output checksums
├── attic/                           # retired code, deliberately off the path
│   └── ResultsArchive/              # outdated results moved out of Results/ (git-ignored)
├── Functions/
│   ├── a_data_extraction/           # .c3d → concatenated raw gait cycles
│   ├── b_preprocessing/             # filtering + envelopes
│   ├── c_burst_extraction/          # envelope-threshold burst detection
│   ├── d_a_clustering_cleaning/     # burst features + k-means + manual keep map
│   ├── d_b_rule_based_cleaning/     # signal- and burst-level artifact rules
│   ├── e_burst_qc/                  # merge of d_a, d_b (+ optional visual QC)
│   ├── f_final_data_qc/             # cycle-level QC, cross-talk QC, paired signal rebuild
│   ├── g_coherence/                 # wavelet coherence over the gait cycle
│   ├── h_stats/                     # LMMs, post hocs, spectrum SPM
│   ├── time_domain_analysis/        # i, j, k, l modules
│   ├── kinematics_analysis/         # gait parameters (gait_*) and the old stride-metric steps
│   ├── general/                     # helpers used by several stages (colors, safe getters, cycle tools, …)
│   └── toolboxes/                   # vendored: BTK bridge, spm1d, wtc-r16
├── Metadata/                        # participant metadata, channel mapping (git-ignored)
└── Results/                         # current results: tables/, figures/, checks/ (tracked); qc_diagnostics/, exploratory/ (git-ignored); see Results/README.md
```

Each stage folder has one entry function named after the folder plus a `*_helpers/` subfolder; stages f, g and h also have a `*_steps/` subfolder with one function per step, called in order by the entry function. Helpers used by several stages live in `Functions/general/`. `config_emg()` adds the whole `Functions/` tree to the MATLAB path. How code is organised: [docs/conventions.md](docs/conventions.md).

---

## Setup

1. **Set your data folder.** Copy [config/local_paths.template.m](config/local_paths.template.m) to `config/local_paths.m` and set `project_data_root` to the folder holding your raw data and intermediate `.mat` files. That file is git-ignored, so your paths stay local. The code directory needs no configuration — `config_emg()` derives it from its own location.
2. **Start MATLAB in the repository root.** [startup.m](startup.m) runs automatically and puts `config/`, `Functions/`, `scripts/` and `Tools/` on the path. If you started MATLAB elsewhere, `cd` here and run `startup` once. Nothing else adds `config/` to the path, so `config_emg()` will not resolve until this has run.
3. **Raw `.c3d` files** go under `<project_data_root>/Reworked_Data/` (`C.paths.data_dir`), searched recursively. Filenames must match
   `^(?<subjID>[^_]+_[^_]+)_(?<cond>Plat|Medium|High)_(?<ess>\d{2})(?:_NEW)?\.c3d$`, for example `CTL_01_Plat_03.c3d`. Duplicate filenames anywhere in the tree raise an error.
4. **Metadata files** go in `Metadata/`:
   - `Association.m`: per-participant sensor → muscle mapping (`sensor_association_left/right`), used by stage a.
   - `participants_metadata_EMG.csv` (`;`-separated) and `.xlsx`: age in months, sex, height, weight, etc. Used by stages f and h.
   - `Mapping-EMG.xlsm` (sheet `Mapping-ALL`): optional visual QC scores, used by stage e only when `use_visual_mapping = true`.

`Metadata/` is git-ignored. Of `Results/`, only the current tables, figures and checks are tracked (no `.mat`); a fresh clone has no per-signal diagnostics (`Results/README.md`).

### How the data was recorded

`docs/acquisition.md` records what the `.c3d` files reveal about the EMG hardware: Vicon Nexus, 16 Delsys Trigno-family sensors, 2000 Hz, +/-11 mV input range and a 2 g accelerometer, with the gyroscope and magnetometer unused. It separates what is written in the files from what was measured off the signals and what is only inferred. Regenerate it all with `audit_c3d_acquisition` (see below).

It also measures how much signal each analysis band carries, reporting both a median and a mean because the two disagree and the disagreement is informative. Which band looks weakest depends on that choice, so `docs/acquisition.md` argues against ranking the bands from raw power at all — judge a band from the coherence results instead.

### Checking the repository

`Tools/check_repo.m` runs static checks over the project code and prints a report:

```matlab
startup
check_repo                                  % full report
check_repo('Checks', {'config_missing'})    % one check
check_repo('Save', 'report.txt')            % also write it to a file
```

It reports config settings read by code but not defined, config fields assigned twice or never read, duplicate `.m` filenames, project function names that also resolve outside the repository, functions called but not resolvable, and Code Analyzer messages.

`Tools/delsys_bandwidth_check/` goes further on the EMG hardware: which Delsys bandwidth mode was used, and whether the 8–20 Hz EMG is muscle activity or movement artifact. Run it with `run_delsys_bandwidth_check.m`, about 30 min; outputs go to `Results/checks/acquisition_audit/delsys_bandwidth_check/`, findings to [docs/delsys_bandwidth_check.md](docs/delsys_bandwidth_check.md).

`Tools/gait_checks/` checks the gait analysis (read-only):
- `gc1_plausibility`: plausibility of each cycle and steady-state walking.
- `gc2_kept_vs_dropped`: whether the cycles kept for coherence are representative; it loads the stage f files.
- `gc1b_events`: Nexus events against an independent detection; it reads every C3D, about 8 min.

Run each with `matlab -batch "run('Tools/gait_checks/<name>.m')"`. Outputs go to `Results/checks/gait_checks/`, findings to [docs/gait_manipulation_check.md](docs/gait_manipulation_check.md) §3.

`Tools/audit_c3d_acquisition.m` is the companion tool for the recordings rather than the code:

```matlab
startup
audit_c3d_acquisition                               % one file per participant x condition
audit_c3d_acquisition('Scope','sample','N',6)       % quick check
```

It writes `Results/checks/acquisition_audit/` and two figures under `Results/checks/acquisition_audit/figures/`.

The `shadowed` check is worth watching: if an older copy of this project is still on your saved MATLAB path, its files sit alongside these ones and which copy runs depends on path order. Remove such copies with `pathtool`. `Tools/baseline/CHECK_REPO_BASELINE.txt` holds the reference output to compare against. It lives outside `Functions/` on purpose, since `config_emg()` genpaths that whole tree.

---

## How to run

All three entry scripts work the same way. Each one loads `C = config_emg()` and defines a short table of steps, one row per step: the on/off switch, the function folder, the function to call and a label. The table goes to [Functions/general/run_pipeline_stages.m](Functions/general/run_pipeline_stages.m), which runs the enabled steps in order, prints a run/skip log with timings, and stops at the first error.

To turn a step on or off, set its switch in `C.parameters_running`.

### 1. Coherence pipeline: `main_coherence_analysis.m`

| Order | Switch | Function |
|---|---|---|
| a | `run_data_extraction` | `a_extract_raw_cycles_concat()` |
| b | `run_preprocessing` | `b_preprocess_emg()` |
| c | `run_burst_extraction` | `c_extract_bursts_from_preproc()` |
| d_a | `run_burst_clustering` | `d_a_clustering_cleaning()` |
| d_b | `run_burst_rule_based` | `d_b_rule_based_cleaning()` |
| e | `run_burst_qc` | `e_final_burst_qc_combination()` |
| f | `run_final_signals_creation` | `f_build_final_paired_signals_from_burst_qc()` |
| g | `run_coherence_extraction` | `g_emg_emg_wavelet_coherence()` |
| h | `run_coherence_stats` | `h_coherence_stats()` |

Every stage reads the previous stage's `.mat` output from disk, so you can rerun any subset as long as the upstream files exist. In the current config only f, g and h are switched on. They run for the band set in `C.analysis.band_set`, and the run log names it.

**Interactive step:** d_a stops at a `pause` after clustering. Inspect the cluster plots, edit `C.d_cluster_manual.keep.<groupVar>` in the config, save it, then press a key. Also note that `C.d_features.params.run_feature_extraction = false` makes d_a reload an existing `BURST_FEATURES.mat` instead of recomputing features.

### 2. Time-domain branch: `main_time_domain_analysis.m`

| Switch | Function |
|---|---|
| `run_build_time_domain_analysis_datasets` | `j_build_time_domain_analysis_datasets()` |
| `run_activation_profiles` | `k_plot_activation_profiles()` |
| `run_spm` | `l_spm_envelope_analysis()` |
| `run_temporal_coherence_link` | `i_temporal_coherence_link()` |

Needs stage e outputs; `i_` also needs stage g outputs. All four switches are currently `false`.

### 3. Kinematics branch: `main_kinematics_analysis.m`

| Switch | Function |
|---|---|
| `run_gait_extract` | `gait_extract_cycles()` (reads every C3D file; about 5 min; band-independent) |
| `run_gait_tables` | `gait_participant_tables()` |
| `run_gait_stats` | `gait_stats()` |
| `run_gait_figures` | `gait_figures()` |
| `run_kinematics_build`, `run_kinematics_analysis` | the old stride-metric steps, replaced by the four above (off) |

Needs the C3D files, stage a and stage f outputs, and stage h for `gait_stats`.

---

## Coherence pipeline, stage by stage

Intermediate files go to `<project_data_root>/mat_data/<subfolder>` (see [Data and output locations](#data-and-output-locations)). Tables of stages f, g, h and the gait analysis go to `Results/tables/<stage>/` and their figures to `Results/figures/<stage>/`. Per-burst tables and per-signal figures of stages a–f go to `Results/qc_diagnostics/{tables,figures}/<stage>/` (see `Results/README.md`).

### a: Raw cycle extraction (`a_extract_raw_cycles_concat`)

- Reads `.c3d` files with BTK and maps analog channels to muscles. The mapping mode is `C.a_extract_raw.mapping.mode`: `association_script` (default, runs `Metadata/Association.m`), `fixed_names` or `auto` (keyword matching).
- Reads heel-strike and toe-off events from the first matching event name in `C.a_extract_raw.events.*`.
  - If toe-off is missing it is placed at 60 % of the cycle (`allow_missing_to`, `to_fallback_ratio`).
  - Legs with fewer than 2 heel strikes are skipped.
- Cuts EMG from heel strike to heel strike for every muscle and concatenates the cycles across trials per subject × condition × leg × muscle. It stores cycle starts and ends, toe-off positions, trial provenance and `fs`.
- Extracts heel and toe marker trajectories (`RAW_MARKERS`) for the kinematics branch.
- **Output:** `mat_raw_EMG_data/<subj>_RAW_CYCLES_CONCAT.mat` (`CYCLES_SIGNAL_RAW`, `RAW_MARKERS`).
- **Recaps** in `Results/qc_diagnostics/tables/a_raw_signal_summary/`: `RAW_SIGNAL_SUMMARY.csv`, `RAW_PARTICIPANT_SUMMARY.csv`, `RAW_RECAP_*.csv`, processing logs, trial recap and marker recap.

### b: Preprocessing (`b_preprocess_emg`)

- Removes the mean, then band-passes at 8–450 Hz (4th-order IIR, zero-phase). Notch, rectification and z-scoring are optional and off by default.
- Also stores a time-domain branch for each signal: band-passed, rectified, and a 10 Hz 2nd-order low-pass envelope.
- **Output:** `mat_preproc_EMG_data/<subj>_EMG_PREPROC.mat`.
- **Figures:** raw vs. preprocessed signals, plus random time/PSD QC plots.

### c: Burst detection (`c_extract_bursts_from_preproc`)

- Envelope: 50 Hz low-pass of the rectified signal.
- Threshold: the 50th percentile of the envelope, recomputed in 1-minute windows. Locally flat stretches are removed.
- Mask cleanup: runs shorter than 100 samples are removed and gaps of 200 samples or less are filled. A second minimum-length pass and a maximum-length pass exist but are off.
- Each burst is linked to its gait cycle(s).
- **Output:** `mat_bursts_data/<subj>_EMG_BURSTS.mat` (`BURSTS_DET`, `BURSTS_SUMMARY`). Burst IDs have the form `subj__cond__leg__muscle__NNNN`.

### d_a: Clustering-based cleaning (`d_a_clustering_cleaning`)

- Computes features for each burst:
  - median frequency (Morlet CWT, 1–400 Hz)
  - amplitude and shape statistics: max, skewness, kurtosis, SD
  - complexity on the z-scored burst: sample entropy, fuzzy entropy, Higuchi FD
  - duration, RMS and derivative measures
- Clusters bursts with k-means, separately for each `groupVar` (currently `muscle`):
  - features used: `MedFreq`, `SampEntr`, `FuzzyEntr`, `HFD`, `duration_s`, `MaxDeriv`, z-scored and weighted
  - k is tried from 2 to 10, with 20 replicates
  - k is selected by `elbow` (silhouette, Calinski-Harabasz, Davies-Bouldin, manual and mixed are also available)
- **Manual step:** you choose which clusters to keep per group in `C.d_cluster_manual.keep`, which produces `cluster_good`.
- **Outputs:**
  - `mat_burst_features/BURST_FEATURES.mat`
  - `mat_clustering_data/CLUSTER_RESULTS.mat`
  - CSVs in `Results/qc_diagnostics/tables/d_a_clustering_cleaning/`
  - histogram, correlation, score and decision plots

### d_b: Rule-based cleaning (`d_b_rule_based_cleaning`)

- **Signal-level checks** (PASS / WARN / FAIL): NaN fraction, flatline blocks, 50/60 Hz line-noise ratio, and spectral shape (250–450 Hz over 10–250 Hz power). Line noise and spectral shape use a Welch spectrum of the whole signal (`spec_window_sec`); before 2026-10-26 they used its first 10 s and the shape rule also had a 0–5 Hz ratio, which could not fail on the band-passed signal (`Tools/check_spectral_qc_full_signal.m`, output in `Results/checks/d_b_spectral_qc_full_signal/`). If a signal FAILs, all of its bursts are rejected.
- **Burst-level rules** currently active:
  - global spike: robust z of the burst peak against the other bursts in the same signal is above 5
  - median frequency below 20 Hz
  - absolute amplitude: peak-to-peak above 8 mV or RMS above 1.5 mV
- Duration, local spike, plateau/rail and spectral-ratio rules are implemented but disabled.
- **Outputs:** `mat_rule_based_data/QC_bursts.mat` and `Results/qc_diagnostics/tables/d_b_rule_based_cleaning/csv_burst_qc/QC_bursts_summary.csv`, plus decision plots and plots of failed signals.

### e: Final burst decision (`e_final_burst_qc_combination`)

- Joins the d_a and d_b decisions on `burst_id` and applies them in this order:
  1. Optional visual score 3: the whole signal is rejected.
  2. d_b signal FAIL: all bursts are rejected.
  3. Per burst: if d_a and d_b agree, their decision is kept. If they disagree, `decision_rule` decides: `"conservative"` (current) rejects the burst, `"inclusive"` keeps it.
- **Outputs:** `mat_final_burst_decision/FINAL_BURST_QC.mat`, `Results/qc_diagnostics/tables/e_final_burst_qc_combination/csv/FINAL_BURST_QC_summary.csv`, random decision plots and per-reason burst examples.

### f: Cycle-level QC and paired-signal rebuild (`f_build_final_paired_signals_from_burst_qc`)

Steps, in `Functions/f_final_data_qc/f_final_data_qc_steps/`: `f_select_cycles_and_rebuild_pairs` → `f_build_qc_tables` → `f_cycle_count_recaps_and_tests` → `f_recoverability_recaps` → `f_analyzable_signal_recaps` → `f_qc_example_plots` → `f_save_outputs`.

- **Per-muscle cycle QC** (`C.f_final_signals.params.cycle_policy`). A cycle is rejected if any of these holds:
  - it has no burst, or no good burst
  - it is flat, or more than 1 % of it is flatline
  - a bad burst, padded by the Morlet cone-of-influence half-width of the lowest analysed frequency, overlaps the pair's POI (`reject_if_in_phase_of_interest_padded_for_wavelet_analysis`)
- **Band-specific cycle masks:** the padding check is repeated with each band's own half-width (from its lowest frequency, e.g. 0.080 s for HighBeta, 0.051 s for Gamma, 0.199 s for Alpha), which gives one cycle mask per band. The overall mask uses the widest, i.e. the lowest band of the set.
- **Pair mask:** a cycle is kept only if it is valid in both muscles. A pair signal needs at least 10 valid cycles (`min_cycles_required`).
- **Cross-talk QC** (currently `TAprox_TAdist`, overall mode). A pair signal is excluded when the cumulant density has a narrow central peak (width ≤ 5 ms, |lag| ≤ 5 ms) **and** either broadband coherence ≥ 0.3 or |zero-lag correlation| ≥ 0.7.
- **Signal rebuild:** the kept cycles are concatenated into synchronised pair signals, with a segment table that maps them back to the original indices. Each cycle also carries its trial and a run id (`cycle_trial_id`, `cycle_run_id`) marking stretches of continuous recording, which stage g uses.
- **Recap and statistics outputs:** cycle-retention tables, recap tables per band, Kruskal-Wallis tests and LMMs on cycle counts, a recoverability score, and a readable summary workbook.
- **Outputs:**
  - `mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS.mat`, `FINAL_PAIRED_SIGNALS_OVERALL.mat` and one `FINAL_PAIRED_SIGNALS_<BAND>.mat` per band (e.g. `_HIGHBETA`, `_GAMMA`)
  - many XLSX tables in `Results/tables/f_cycle_qc/` (including `recap_tables/`, `crosstalk_qc/`, `cycle_count_stat_tests/`)
  - QC figures

### g: Wavelet coherence (`g_emg_emg_wavelet_coherence`)

Runs once per input dataset: `FULL` (all bands of the set, e.g. 20–60 Hz) and one per band (e.g. `HIGHBETA`, `GAMMA`). Each band dataset uses its own band-specific cycle mask from stage f. Steps, in `Functions/g_coherence/g_coherence_steps/`: `g_run_dataset` (one dataset: load, pairs, save, QC plots) calls `g_compute_pair_coherence` for each pair.

1. **Wavelet transform** (Morlet CWT, the `wavelet.m` from `wtc-r16`, modified for a linear 1 Hz grid), via `compute_pair_tfr`. With `transform_scope = "per_trial"` (default) each stretch of continuous recording is transformed on its own, padded by symmetric extension to at least 0.6 s, so the wavelet never runs across the glue point between two kept cycles that were not consecutive. Rejected cycles are kept as real context only if they pass the general QC and have no nearby bad burst (`context_policy = "trial_run_safe"`). `"concatenated"` is the pre-2026-10 behaviour: one transform over the glued signal. `Tools/audit_wavelet_transform_scope` compares the two; the difference was about 1% in TA Alpha and negligible in Beta and Gamma.
2. **Per-cycle spectra.** Each cycle's transform is interpolated to 1000 points. Auto- and cross-spectra are averaged across cycles, and coherence is computed once: `C = |Sxy|² / (Sxx·Syy)`.
3. **Cycle equalization.** This is the primary coherence source, `"equalized"`. Every signal of a pair uses the same number of cycles, `N_common`, which is the minimum across the dataset (`global_min`). The cycles are chosen `evenly_spaced`.
4. **Other coherence variants**, computed on request:
   - `raw`
   - `sig`: Rosenberg threshold `1 − α^(1/(N−1))`
   - `sig_equalized`
   - `sig_common_threshold`
   - `zcoh_bokil`: Fisher z with a DoF correction
   - `cycle_bias_corrected`: `C − a(1/N − 1/Nref)`
   - `surrogate_delta`: shuffled cycle order, 95th percentile; off by default
   - Which variants are summarised is set by `metric_sources_to_save` (currently `equalized`, `raw` and `cycle_bias_corrected`; the last two feed the stage-h sensitivity table).
5. **Scalar metrics** for each band and each scope (full cycle, stance, swing, POI): mean, raw AUC, bandwidth-normalized AUC (`*_AUC_norm`) and peak. POI log power is also computed.
6. **Outputs:**
   - `mat_coherence_data/bands_<set>/COHERENCE_RESULTS_FULL.mat` and one `COHERENCE_RESULTS_<BAND>.mat` per band
   - `Results/tables/g_coherence/COHERENCE_SUMMARY_TABLE_<DS>.csv`
   - edge, padding and COI QC
   - Individual, group and final-comparison plots are made only when `C.g_coherence.plot.enable` is `true` (currently `false`, which is much faster).

### h: Coherence statistics (`h_coherence_stats`)

`h_coherence_stats` runs one function per step, in `Functions/h_stats/h_stats_steps/`: `h_build_tables` → `h_age_correlations` → `h_continuous_age_models` → `h_power_correlations` → `h_sample_recap` → `h_descriptives_and_categorical_models` → `h_power_control_models` → `h_band_triplet_figures` → `h_main_effect_figures` → `h_pooled_coherence` → `h_spectrum_curves_and_spm` → `h_cycle_triplets`, then saves the workspace. Optional steps check their own switch in `C.h_stats`.

- **Primary analysis.** For each pair separately and each band, the DV is the bandwidth-normalized AUC of the `equalized` coherence over the co-active POI instants (`C.analysis.coherence_metric`). Each band's value comes from its own band-specific dataset, and legs are averaged per participant. The model:

  ```
  AUC_norm ~ AgeYears_z * condition + (1|subject)
  ```

  Every mixed model in stage h is fitted through `fit_h_lme` / `get_lme_term_stats` with `C.h_stats.lme`: **effects coding** (the age term is the slope averaged over conditions; MATLAB's default reference coding would make it the Flat-only slope), REML and Satterthwaite degrees of freedom. Age, condition and interaction p-values are **Holm-adjusted** across the pair × band models (`*_holm` columns). The table also gives the age slope per SD and per year with CI, and residual diagnostics, with QQ plots in `models/continuous_age_lmm_diagnostics/`.

  `SENSITIVITY_CONTINUOUS_AGE.csv` refits each model with quadratic age, log(age), Fisher-z coherence, raw coherence + log(n cycles), and cycle-bias-corrected coherence. Current results are summarised in [docs/acquisition.md](docs/acquisition.md#what-the-coherence-results-actually-show).
- **Other analyses** (all off in the current config):
  - categorical-age LMM with post hocs (Wilcoxon / Mann-Whitney, FDR)
  - power-control models
  - age correlations and coherence-power correlations
- **Coherence spectra (SPM1D / SnPM, 5000 iterations).** Spectra are averaged over the POI and tested for:
  - age (`anova1`)
  - condition (`anova1rm`, complete cases)
  - age × condition (`anova2onerm`)
  - follow-up tests of condition within each age group and age within each condition, Bonferroni-corrected over the strata of each figure
- **Outputs:**
  - in `Results/tables/h_stats/`:
    - `tables/`: row- and subject-level tables, descriptives, `CONTINUOUS_AGE_LME_TABLE__<TAG>.csv`, spectrum tables
    - `models/`: text reports of the models
  - figures in `Results/figures/h_stats/`: band triplets, continuous-age LMM plots, spectrum curves, and three main-effect summaries in `main_effects/` (`MAIN_EFFECT_AGE_CONTINUOUS.png`: participant means against age with the model's slope and 95% CI, dashed log(age) model; `MAIN_EFFECT_AGE_GROUPS.png`: the same data by age group, group means with 95% CI; `MAIN_EFFECT_CONDITION.png`: the same layout by condition, participant values with the model estimate at the mean age and 95% CI). The figures print the primary model's Holm-adjusted p-values and never fit a model of their own; age groups in boxplots are for display, and the age post hoc uses one value per participant.
  - tables, models and figures that a run did not rewrite are moved to `attic/ResultsArchive/<same path>/_stale_<time>/` (with a `MANIFEST.csv`), so `Results/` holds only what the last run wrote
  - workspaces in `mat_stats_data/bands_<set>/`
  - `TAG` encodes the source, scope, metric family and covariate, e.g. `equalized_poi_auc_nocyclecov`.

---

## Time-domain branch

Run with [main_time_domain_analysis.m](main_time_domain_analysis.m); the code is in [Functions/time_domain_analysis/](Functions/time_domain_analysis/).

- **`j_build_time_domain_analysis_datasets`**
  - Builds single-muscle and pairwise cycle datasets from `FINAL_BURST_QC` and the stage b envelopes.
  - Applies its own cycle policy (bad-burst fraction ≤ 10 %, flatline checks) and requires at least 7 valid cycles.
  - Stores band-passed, rectified and envelope cycles, plus 1000-point time-normalized versions.
  - Output: `mat_time_domain_data/TIME_DOMAIN_DATA.mat` and CSVs in `Results/qc_diagnostics/tables/j_time_domain_data/`.
- **`k_plot_activation_profiles`**
  - Plots mean ± SEM envelopes per muscle, by age and condition. Envelopes are normalized to each subject's 95th percentile in the Flat condition by default.
  - Output: `Results/qc_diagnostics/figures/k_activation_profiles/`.
- **`l_spm_envelope_analysis`**
  - Normalizes amplitude (`flat_percentile` for condition analyses, `subject_percentile` for age analyses).
  - Excludes cycles with adaptive amplitude QC (median + 8·MAD).
  - Runs SPM1D/SnPM: condition within each age group, age within each condition, pooled analyses, and age × condition interaction, with Bonferroni-corrected post hocs. An optional symmetry index is available.
  - Outputs: figures under `Results/qc_diagnostics/figures/l_spm_envelope_analysis/`, CSVs under `Results/qc_diagnostics/tables/l_spm_envelope_analysis/`.
- **`i_temporal_coherence_link`** (optional)
  - Uses the same cycles as coherence to compute envelope correlation, co-activation IoU, peak lag and amplitude.
  - Relates these to POI coherence with correlations and LMMs (`coh ~ age_group*condition + predictor + amplitude + (1|subject)`).
  - Output: `Results/tables/i_temporal_coherence_link/`.

---

## Kinematics branch

Run with [main_kinematics_analysis.m](main_kinematics_analysis.m); the code is in [Functions/kinematics_analysis/](Functions/kinematics_analysis/). Settings: `C.gait`. Definitions, results and data issues: [docs/gait_manipulation_check.md](docs/gait_manipulation_check.md).

One run of `main_kinematics_analysis.m` makes every table and figure in about 2 min. The C3D extraction runs by itself the first time, or when `run_gait_extract` is set.

- **`gait_extract_cycles`**
  - Reads the C3D files stage a used.
  - For every heel-strike-to-heel-strike cycle it computes:
    - speed: pelvis centroid, or heel where the pelvis markers are missing; also dimensionless (v/√(gL0));
    - cadence, stride and step length, step width;
    - stance % and double support %;
    - minimum foot clearance.
  - Heel strikes are in stage a's sample index, so the cycles kept for coherence match exactly.
  - Output: `mat_data/mat_gait_data/GAIT_CYCLES.mat`.
- **`gait_participant_tables`**
  - Participant × condition means and CVs, on (a) all cycles and (b) the cycles kept for each pair × band.
  - Output: `Results/tables/gait/GAIT_PARAMETERS_*.csv`.
- **`gait_stats`**
  - Runs the coherence models on each gait parameter (continuous and categorical age × condition, FDR), with model-based post hoc contrasts (95% CI, Cohen's d).
  - Refits the 4 primary coherence models with walking speed split into between- and within-participant parts.
  - Checks age–speed collinearity.
- **`gait_figures`**
  - Four layouts:
    - `FIG_GAIT_MAIN`: age group × surface;
    - `FIG_GAIT_SURFACE`: surface only, with post hoc brackets;
    - `FIG_GAIT_AGE`: continuous age, with the model line;
    - `FIG_GAIT_AGE_GROUPS`: by age group.
  - Each layout is made for the 4 main parameters (speed, stride length, step width, stride-time CV), for all 11 (`_ALL`; for the first layout `FIG_GAIT_SUPP_ALL`) and for the supplementary parameters (`_SUPP_OTHER`; for the first layout `FIG_GAIT_SUPP_OTHER`).
  - `_CATEGORICAL` versions of the age group × surface, surface and age figures take their p-values and brackets from the age-group model instead of continuous age (`FIG_GAIT_AGE_CATEGORICAL`: age-group contrasts, FDR).
  - Also `FIG_SPEED_AGE` and `FIG_COHERENCE_SPEED_FOREST`.
  - PNG (300 dpi) and PDF.
  - Written to `Results/figures/gait/`.

Old steps, replaced and switched off:

- **`build_kinematics_for_coherence_cycles`**
  - For exactly the cycles kept by stage f (overall and per band), computes stride length, stride speed, cycle duration, step duration and step length.
  - Uses heel marker displacement along `C.kinematics_coherence.params.forward_dim` (= 2, the Y axis), with units in mm.
  - Output: `Results/tables/kinematics_coherence_cycles/`.
- **`analyze_kinematics_for_coherence_cycles`**
  - Summarizes the metrics per signal, then per leg, then across pairs.
  - Tests condition effects with an LMM against a null model (LRT), a Friedman test, and Holm-corrected paired Wilcoxon tests.
  - Output: `Results/tables/g2_kinematics_coherence_analysis/` (tables and plots).

---

## Standalone scripts

- [scripts/tour_one_pair.m](scripts/tour_one_pair.m)
  - Follows one subject × condition × leg × pair through stages a–h in one figure: raw and filtered EMG, bursts, kept cycles, wavelet power, the coherence map with the phase of interest, and the value that enters the statistics.
  - Set the subject, condition, leg, pair and band at the top of the file. Reads existing outputs, writes nothing.
- [scripts/diagnostic_plot_heel_marker_axes.m](scripts/diagnostic_plot_heel_marker_axes.m)
  - A visual check of which marker axis is the walking direction; this justifies `forward_dim`.
  - Set the subject, leg, pair and band at the top of the file.
  - Writes to `Results/tables/kinematics_coherence_cycles/heel_marker_axis_diagnostics/`.
- [scripts/participant_summary_matlab.m](scripts/participant_summary_matlab.m)
  - Cohort descriptives (overall and by age group) from `participants_metadata_EMG.csv`.
  - Writes to `Results/participant_summary_outputs/` and `Results/qc_diagnostics/figures/participant_summary_plots/`.

---

## Data and output locations

**Intermediate `.mat` files** live outside the repo, in `C.paths.mat_dir = <project_data_root>/mat_data/`:

| Subfolder | Produced by | Main file(s) |
|---|---|---|
| `mat_raw_EMG_data/` | a | `<subj>_RAW_CYCLES_CONCAT.mat` |
| `mat_preproc_EMG_data/` | b | `<subj>_EMG_PREPROC.mat` |
| `mat_bursts_data/` | c | `<subj>_EMG_BURSTS.mat` |
| `mat_burst_features/` | d_a | `BURST_FEATURES.mat` |
| `mat_clustering_data/` | d_a | `CLUSTER_RESULTS.mat` |
| `mat_rule_based_data/` | d_b | `QC_bursts.mat` |
| `mat_final_burst_decision/` | e | `FINAL_BURST_QC.mat` |
| `mat_final_paired_signals/bands_<set>/` | f | `FINAL_PAIRED_SIGNALS.mat`, `_OVERALL.mat`, one `_<BAND>.mat` per band |
| `mat_coherence_data/bands_<set>/` | g | `COHERENCE_RESULTS_FULL.mat`, one `_<BAND>.mat` per band |
| `mat_stats_data/bands_<set>/` | h | `COHERENCE_STATS_PAIR_PHASE_MAIN.mat`, `workspace__<TAG>.mat` |
| `mat_time_domain_data/` | j | `TIME_DOMAIN_DATA.mat` |

**Tables and figures** go to `Results/` inside the repo (`Results/README.md`):
- `tables/<stage>/` and `figures/<stage>/`: stages f (`f_cycle_qc`), g (`g_coherence`), h (`h_stats`), the gait analysis (`gait`), and the temporal-link and kinematics stages. The whole-POI metric writes g and h to `g_coherence_wholepoi/` and `h_stats_wholepoi/`. Tracked in git.
- `checks/<check>/`: the read-only checks of `Tools/`. Tracked, without `.mat`.
- `qc_diagnostics/{tables,figures}/<stage>/`: per-burst tables and per-signal figures of stages a–f. Not tracked.
- A comparison band set writes to `other_band_sets/bands_<set>/` instead of `tables/` and `figures/`.

---

## Dependencies

- MATLAB with the Signal Processing Toolbox (`designfilt`, `filtfilt`, `cpsd`, `mscohere`) and the Statistics and Machine Learning Toolbox (`kmeans`, `fitlme`, `signrank`, `ranksum`, `kruskalwallis`).
- Vendored in [Functions/toolboxes/](Functions/toolboxes/):
  - `moveck_bridge_btk`: BTK for reading `.c3d` files (stage a only).
  - `spm1dmatlab-master`: spm1d, used by h (spectrum SPM) and l (envelope SPM).
  - `wtc-r16`: Grinsted's wavelet toolbox. Only `wavelet.m` (modified), `wave_bases.m` and `reverse.m` are used.

---

## Known issues

- `Results/` holds only current outputs: the analysed band set (`bands_highbeta_gamma/`), stages a–e (run 2026-10-24) and the acquisition audit with the Delsys check. Everything older (pre-correctness and 8–60 Hz runs, the beta_gamma and alpha_beta_gamma comparison sets, July kinematics results, stale outputs, OneDrive conflict copies) is in `attic/ResultsArchive/`, which git ignores, with a `MANIFEST.csv` of where each file came from.
- **OneDrive and `Results/`.** `Results/` is inside the OneDrive-synced repository. Pause syncing during a run, otherwise a table being rewritten can end up empty with its content in a `<name> 2.csv` copy ([docs/reproduce.md](docs/reproduce.md#pause-onedrive-while-it-runs)). Conflict copies from the 2026-10-24/25 reruns are in `attic/ResultsArchive/_onedrive_conflicts/`.
- **Residual of the junction fix.** Stage b band-passes each subject's concatenated cycles, across trial boundaries, so a few tens of ms of filter ringing at trial junctions are already in the signal that stage g transforms. Per-trial transforms keep the wavelet from smearing it, but cannot remove it. Fixing it would mean rerunning stages a–e.
- **N_common = 10.** Equalization uses the smallest cycle count in the dataset, which is set by the 10-cycle inclusion cutoff (`min_cycles_required`). Every signal is therefore analysed with 10 cycles, which keeps signals comparable but discards most of the available cycles for the better recordings.
- **Age is modelled as linear**: one slope from 3 to 30 years (ages are fairly continuous; the only real gap is 17–19 years, between adolescents and adults). Development is often faster in childhood and levels off later, so `SENSITIVITY_CONTINUOUS_AGE.csv` refits each model with a quadratic age term and with log(age): the TAprox_TAdist HighBeta age effect survives both; the SOL_GM HighBeta one survives log(age) but not the quadratic, so it depends on how the age curve is modelled.
- d_a pauses for manual cluster selection. That is the method, not a defect — but it does mean the pipeline cannot be run unattended from end to end.
- Stages a–e were last run on 2026-10-24, after the bug fixes of the cleanup (d_a reloads the burst features computed in July, `run_feature_extraction = false`). The time-domain branch had bugs fixed without being run since; run it before trusting its output. The kinematics branch was rewritten as the `gait_*` steps and run on 2026-10-25 (band set `highbeta_gamma`). Their earlier results (July, older code and bands) are in `attic/ResultsArchive/`.
- `Metadata/ParticipantGroup.m` duplicates the four participant lists in `config_emg.m` exactly, and nothing reads it. It is a second copy that can drift. `Metadata/PhysicalActivity_EMG.csv` (65 participants, PAQ-C / PAQ-A / GPAQ) is unused but is real data, usable as a covariate if you ever want it — note the scores are not comparable across the three instruments, and the Jeunes Enfants have none.
- If an older copy of this project is still on your saved MATLAB path, its files shadow these ones and which copy runs depends on path order. `check_repo`'s `shadowed` check reports this; clear it with `pathtool`.

Checked and found **not** to be problems: the four hard-coded age-group lists in `config_emg.m` agree with `participants_metadata_EMG.csv` for all 80 participants, with clean non-overlapping age bands, so there is no need to derive them from the CSV.
