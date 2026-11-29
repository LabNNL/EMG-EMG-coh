# Exploratory post hoc analyses (2026-11-28)

Four read-only analyses that look past the primary model:
- whether a "disturbed vs not disturbed" surface effect appears;
- whether each participant's own gait disturbance explains their coherence change;
- whether the data form groups of their own instead of the pre-made age groups.

The pipeline and the results were not changed.

- **All post hoc.** None of these analyses was planned before the data were seen. They sit outside the Holm family of the primary analysis (4 pair × band models). Each script applies Holm within its own family, stated in its tables. None of it should be reported as a confirmatory result.
- **Scripts:** `Tools/exploratory/` (`ex1_surface_contrasts`, `ex2_gait_disturbance`, `ex3_age_breakpoint`, `ex4_spectrum_pca_clusters`). Run each from the repo root with `matlab -batch "run('Tools/exploratory/<name>.m')"`. Each takes under a minute; ex4 loads the 2.9 GB `COHERENCE_RESULTS_FULL.mat` on its first run, then reads its own cache.
- **Outputs:** `Results/exploratory/ex1_surface_contrasts/`, `ex2_gait_disturbance/`, `ex3_age_breakpoint/`, `ex4_spectrum_pca_clusters/`.
- **Inputs:** the co-active stage h tables (`Results/tables/h_stats/tables/`, `C.h_stats.io.tables_dir`), the gait tables (`Results/tables/gait/`, `C.gait.io.out_dir`), and for ex4 the co-active FULL coherence results (`mat_data/`, `C.h_stats.io.coh_mat`). These are the outputs after the 20 Hz edge fix (`freq_in_band`, 2026-11-28).
- **Checks:**
  - Each script first reproduces what it builds on and stops if it does not match. ex1 refits the primary table (estimates ≤ 1e-9; actual ≤ 1e-10). ex4 rebuilds the stage h participant spectra (≤ 1e-12; actual 5e-16).
  - Every random step is seeded, and a second run gives byte-identical CSVs.
- **Shared helper:** `Functions/general/lme_contrast.m` (estimate, 95 % CI, Satterthwaite df, p and Cohen's d of a linear contrast). `gait_stats` still uses its own local copy (`contrast_row`), which computes the same thing.
- Not repeated here, because stage h or the gait steps already do it:
  - log and quadratic age;
  - Wilcoxon pairwise comparisons;
  - age-group post hocs;
  - walking-speed adjustment.

## Summary

1. **There is no "disturbed" surface effect.** Medium and High together do not differ from Flat for either pair or band. The one contrast that survives Holm is TA Gamma High − Medium (+0.020, p_Holm 0.024, d = 0.28). It does not survive a correction over all 16 contrasts tested (p ≈ 0.10). It is the source of the borderline TA Gamma surface effect in the primary model.
2. **A participant's gait disturbance does not predict their coherence change.** The gait disturbance score is real (it is larger in younger participants), but no coherence change follows it (p_Holm = 1 everywhere).
3. **Age acts as a gradual, linear decline (TA), with no breakpoint.** No pair × band shows a change in slope between 5 and 25 y. A straight line fits as well as segmented, log or quadratic age. The age-group boundaries (6.0 / 11.8 / 18.0 y) match no change in the data.
4. **The participants do not form groups.** Clustering the coherence spectra, or coherence together with gait, finds no clusters. Apparent clusters are single outlying participants (CTL_26, CTL_14 for SOL–GM) or cuts through the age gradient.
5. **The spectrum PCA mostly restates the primary result, plus two details:**
   - TA spectra of younger participants lean towards HighBeta.
   - The SOL–GM spectral shape may change with age while its overall level does not. This is fragile and depends on 2 outliers.

**For the article:** points 3 and 4 support modelling age as continuous and presenting the age groups for display only. Point 1 says the surface effect, if any, is specific to High and not a graded "disturbance" effect.

## 1. Surface contrasts in the primary model (ex1)

**Question:** does a disturbed surface (Medium + High) differ from Flat? The primary model only tests the 3-level omnibus.

**Method:**
- The primary model `AUC_norm ~ AgeYears_z * condition + (1|subject)` (effects coding, REML) is refitted per pair × band.
- Planned contrasts are taken at mean age with Satterthwaite df: Disturbed − Flat (weights −1, ½, ½), High − Flat, Medium − Flat, High − Medium.
- Holm is applied per contrast across the 4 models.
- The same contrasts are shown at the median age of each age tertile, for description only.
- A linear trend contrast was left out: with 3 equally spaced levels it is identical to High − Flat.

**Results** (difference in AUC_norm, 95 % CI, p, p_Holm):

| Model | Disturbed − Flat | High − Flat | High − Medium |
|---|---|---|---|
| TA HighBeta | −0.009 [−0.025, 0.008], p 0.30 | −0.009, p 0.34 | −0.001, p 0.89 |
| TA Gamma | +0.006 [−0.006, 0.018], p 0.29 | +0.016 [0.002, 0.030], p 0.023, p_Holm 0.093 | **+0.020 [0.006, 0.034], p 0.006, p_Holm 0.024**, d = 0.28 |
| SOL–GM HighBeta | +0.007, p 0.50 | +0.008, p 0.52 | +0.002, p 0.88 |
| SOL–GM Gamma | +0.001, p 0.89 | +0.010, p 0.31 | +0.018, p 0.09 |

- Medium is not between Flat and High. For TA Gamma it sits slightly below Flat (−0.004, p 0.60), so averaging Medium with High cancels the High effect.
- The TA Gamma High − Medium difference grows with age: +0.013 (p 0.20) at 5.9 y, +0.018 (p 0.013) at 12 y, +0.028 (p 0.017) at 24 y. This is descriptive only: the age × condition interaction is not significant in the primary model.

**Outputs:** `EX1_SURFACE_CONTRASTS.csv`, `EX1_SURFACE_CONTRASTS_BY_AGE.csv`, `EX1_REPRODUCTION_CHECK.csv`, `EX1_SURFACE_CONTRASTS.png` (forest plot), `EX1_DISTURBED_ALONG_AGE.png`.

## 2. Disturbance measured by each participant's gait (ex2)

**Question:** the surfaces disturb some participants' gait more than others (`docs/gait_manipulation_check.md`). Does the coherence change follow that individual disturbance?

**Method:**
- **Change per participant:** Δ = mean(Medium, High) − Flat, which needs all three surfaces. High − Flat is a sensitivity.
- **Gait changes:** normalised stride length, step width, stride-time CV and stride-length CV.
  - Speed is left out because `gait_stats` already covers it.
  - Double support is left out because its surface effect flips sign with an independent event detection.
- **Disturbance score:** PC1 of the z-scored gait changes (all gait cycles), oriented so that more stride-time variability = higher score.
- **Models:** per pair × band, `Δcoh ~ x_z + AgeYears_z` (ordinary least squares), where x is the score or each gait change on its own. Holm is applied per predictor across the 4 models.
- **Sensitivities:**
  - the score computed on the cycles kept for coherence (projected on the same PC1);
  - responders against non-responders (median split of the score), adjusted for age.

**Results:**
- **PC1 explains 45 % of the gait changes** (n = 72). It is a coherent "disturbance" pattern:
  - shorter strides (loading −0.58);
  - wider steps (0.37);
  - more variable stride time (0.38) and stride length (0.61).
- **Younger participants are disturbed more** (Spearman −0.38, p = 0.001).
- **Coherence change does not follow the score:**
  - TA HighBeta −0.008 per SD (p 0.37), TA Gamma −0.001 (p 0.85), SOL–GM +0.009 (p 0.42) and +0.001 (p 0.94). p_Holm = 1 for all.
  - n = 50 for TA and 25 for SOL–GM (all three surfaces needed).
- **No single gait change survives Holm.** The smallest p is TA HighBeta against the stride-length change (p 0.034, p_Holm 0.14).
- **Responders do not differ from non-responders** (all p ≥ 0.16, uncorrected).

**Outputs:** `EX2_DISTURBANCE_SCORE.csv`, `EX2_PC1_LOADINGS.csv`, `EX2_MODELS.csv`, `EX2_RESPONDERS.csv`, `EX2_LOADINGS.png`, `EX2_DCOH_VS_DISTURBANCE.png`.

## 3. Data-estimated age breakpoint (ex3)

**Question:** does coherence change with age at a particular age (a developmental step or plateau) rather than gradually? Does any such age match the pre-made group boundaries?

**Method:**
- **Segmented model**, maximum likelihood, per pair × band: `AUC_norm ~ age + max(age − bp, 0) + condition + (1|subject)`.
- **Breakpoint bp** by profile likelihood over 5–25 y in 0.25 y steps, with at least 8 participants on each side.
- **Comparison** by AIC with the linear model (bp counted as a parameter). Log and quadratic AIC are given for reference.
- **Uncertainty**, on participant means over surfaces with ordinary least squares:
  - breakpoint CI from a participant bootstrap (1000 resamples);
  - a sup-F test of "is there a breakpoint at all", with p from a residual bootstrap under the linear model. The usual F or likelihood-ratio test is not valid here, because bp does not exist under the null hypothesis.

**Results:**

| Model | Best bp (y) | Bootstrap 95 % CI | sup-F p | AIC segmented − linear | Lowest AIC |
|---|---|---|---|---|---|
| TA HighBeta | 5.75 | 5.5 – 25 | 0.50 | +1.8 | linear |
| TA Gamma | 23.75 | 5.75 – 24.9 | 0.92 | +3.5 | linear |
| SOL–GM HighBeta | 24.75 | 5.0 – 25 | 0.81 | +2.4 | log (−0.2 vs linear) |
| SOL–GM Gamma | 24.5 | 5.5 – 24.5 | 0.41 | +1.4 | linear (log equal) |

- **The profiles are flat.** Every bp in the range stays within 3.84 deviance of the best one.
- **The CIs span almost the whole range tested.**
- **TA HighBeta has one hint, not supported (p 0.50):** a rise until about 6 y, then a steady decline. The rise comes from the 3–4 youngest participants.
- **Conclusion:** the TA decline is gradual from 3 to 30 y, and no age-group boundary marks a change.

**Outputs:** `EX3_BREAKPOINT.csv`, `EX3_PROFILE.csv`, `EX3_BREAKPOINT_FITS.png` (data, linear and segmented fits, age-group boundaries), `EX3_PROFILE.png`.

## 4. Spectrum PCA and data-driven clustering (ex4)

**Question:** without pre-made categories, do the coherence spectra (or coherence with gait) sort participants into groups, and do those groups follow age?

**Method:**
- **Spectra:** the 20–60 Hz co-active participant spectra are rebuilt as in `h_spectrum_curves_and_spm`:
  - equalized map, mean over the co-active POI instants, legs averaged;
  - 41 frequency bins;
  - one spectrum per participant as the mean over the surfaces they have.
- **Functional PCA** per pair (centred, not scaled). Each PC is reported against age (Spearman). The per-surface spectra are projected on the same PCs and fitted with `score ~ AgeYears_z * condition + (1|subject)`; Holm is applied per PC × term across the 2 pairs.
- **Clustering** on four feature sets:
  - TA spectrum PCs (up to 90 % of the variance);
  - SOL–GM spectrum PCs;
  - the 4 coherence values + 4 size-free gait parameters (dimensionless speed, normalised stride length, step width, stride-time CV);
  - TA coherence + the same 4 gait parameters.
  - Each set is rotated to its principal axes, so a diagonal Gaussian mixture contains the single full Gaussian as k = 1.
- **Cluster methods:**
  - Gaussian mixture, k = 1…5, chosen by BIC (20 replicates);
  - Ward clustering with the mean silhouette, tested against 500 data sets drawn from one Gaussian with the same covariance. Unimodal data also give silhouettes of about 0.3, so a raw silhouette is not evidence of clusters.
  - The 2-cluster solutions are compared with the age groups (adjusted Rand index, ARI) and with age (Kruskal–Wallis).
- **Outliers:** sections 2–3 are also run without outliers, flagged by a rule fixed in advance: modified z > 3.5 (Iglewicz & Hoaglin) of a participant's coherence. Gait is not screened, because high stride-time variability is normal in young children.
  - **CTL_26** (15.8 y; one surface, High, 10 cycles): mean SOL–GM coherence 0.50 against a group mean of 0.16 (SD 0.06), modified z = 9.5.
  - **CTL_14** (4.6 y; one surface): z = 3.9.
  - **CTL_43** (adult): flagged on SOL–GM HighBeta in the coherence + gait set only.
  - No TA participant is flagged.

**PCA results:**

| | Variance | Meaning | Against age |
|---|---|---|---|
| TA PC1 | 80 % | overall level (r = 0.995 with mean coherence) | Spearman −0.35, p 0.004; LMM age p_Holm 0.007 (= the primary TA age effect) |
| TA PC2 | 9 % | tilt: more 20–30 Hz relative to 35–60 Hz | Spearman −0.22, p 0.08; LMM age p 0.021 (p_Holm 0.02–0.04) |
| SOL–GM PC1 | 74 % | overall level | none (Spearman 0.02); matches the primary null |
| SOL–GM PC2 | 11 % | shape: high gamma vs ~30 Hz | Spearman −0.46, p 0.0006; LMM age p_Holm 0.007 |

- **TA PC2:** young participants' TA spectra lean towards HighBeta. This fits the primary age effect being stronger in HighBeta than in Gamma.
  - The TA PC1 surface term (LMM p_Holm 0.033) is a whole-spectrum version of the borderline TA surface effect.
- **SOL–GM PC2 is fragile.** It suggests that SOL–GM spectral shape changes with age while the level does not: weight moves from high gamma (young) to ~30 Hz (adults).
  - Stage h's spectrum SnPM against age finds no SOL–GM cluster. That is expected, because the shape change moves ~30 Hz and high gamma in opposite directions, so no single frequency changes much.
  - Without the 2 outliers, the same axis drops to PC3 (cosine 0.73 with the old PC2) and its age relation weakens to ρ = 0.33 (p 0.02; LMM p_Holm 0.03).
  - Report it as a hint, not a finding.

**Clustering results:**

| Feature set | n | Lowest BIC | Silhouette vs one Gaussian | What the 2-cluster split is |
|---|---|---|---|---|
| TA spectrum (3 PCs) | 65 | k = 2, but only 0.5 below k = 1 | p 0.28 | cut along age (mean 11.7 vs 16.2 y), ARI 0.04 |
| SOL–GM spectrum (3 PCs) | 52 | k = 3 | p 0.002 | **CTL_26 alone** (Ward 51 / 1) |
| — without outliers (4 PCs) | 50 | k = 2 (49 / 1) | p 0.31 | another single participant |
| Coherence (4) + gait (4) | 45 | k = 2 (44 / 1, CTL_26) | p 0.09 | Ward: young vs old (7.9 vs 17.4 y), ARI 0.18 |
| — without outliers | 42 | k = 1 (by 34) | p 0.61 | Ward: young vs old (8.3 vs 17.2 y), ARI 0.13 |
| TA coherence (2) + gait (4) | 65 | k = 1 | p 0.82 | young vs old (11.4 vs 19.4 y), ARI 0.08 |

- **No feature set has clusters** once single participants are set aside.
- Where a forced 2-cluster split follows age, it is a cut through a continuous gradient, not a gap. Agreement with the four age groups stays low (ARI ≤ 0.23).
- The coherence + gait splits follow age more closely (Kruskal p ≤ 2e-4) than the spectrum splits (p 0.03). The gait parameters probably carry most of that age structure, but the script does not test this.

**Outputs:**
- `EX4_REPRODUCTION_CHECK.csv`, `EX4_OUTLIERS.csv`
- `EX4_PCA_VARIANCE.csv`, `EX4_PCA_LOADINGS.csv`, `EX4_PC_SCORES.csv`, `EX4_PC_AGE.csv`, `EX4_PC_LMM.csv`
- `EX4_CLUSTER_SELECTION.csv`, `EX4_CLUSTER_SUMMARY.csv`, `EX4_CLUSTER_CROSSTAB.csv`, `EX4_CLUSTER_ASSIGNMENTS.csv`
- Every table has a `variant` column (`all`, `without_outliers`).
- `EX4_PCA.png` and `EX4_CLUSTERS.png`, each also as `_without_outliers`.
- `EX4_SPECTRA_SUBJECT.mat` (cache of the participant × surface spectra).

## Open points

- CTL_26 and CTL_14 contribute one SOL–GM surface each and are extreme. They are in the primary SOL–GM models, which show no effect. Whether to keep them is a question for the primary analysis, not settled here.
- `gait_stats` could call `lme_contrast` instead of its local `contrast_row`. The gait CSVs would have to stay byte-identical.
