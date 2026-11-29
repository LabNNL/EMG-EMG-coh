# Cross-talk controls: what the coherence measures (2026-11-27)

`docs/validity_checks.md` found a zero-lag, inverted-polarity component shared by the two electrodes of each pair. It left open whether the age effects reflect:
- **(a)** stronger common synaptic drive in young children, or
- **(b)** the same electrical signal reaching both electrodes (cross-talk, volume conduction), which is larger in small legs where the sensors are closer together.

This report tests (b) in four ways. Everything is read-only: the pipeline, `mat_data/` and the existing `Results/` were not changed.

**Numbers updated 2026-11-28** after the 20 Hz edge fix (`freq_in_band`; HighBeta now includes its 20 Hz bin) and the 0-based spm1d cluster endpoints. HighBeta values rose by about 10 %, Gamma did not change, and no conclusion changed. The values before the fix are in `attic/ResultsArchive/_archive_before_20hz_edge_fix_2026-11/crosstalk_controls/`.

- **Scripts** (`Tools/crosstalk_controls/`):
  - `cc1_silent_phase.m`
  - `cc2_control_pairs.m`
  - `cc3_partial_coherence.m`
  - `cc4_active_only_auc.m`, then `cc4b_figure_along_cycle.m` (figure)
  - `cc5_spm_along_cycle.m` (needs cc4's outputs)
  - `cc6_coactive_instants_figure.m` (methods figure, §6)
  - helpers `cc_fit_primary.m` (the stage h primary model on per-leg values of any metric) and `cc_partial_coherence.m`, with its test `cc_test_partial_coherence.m`.
- **Running them:** from the repo root, `matlab -batch "run('Tools/crosstalk_controls/<name>.m')"`. About 15 min in all.
- **Outputs:** `Results/checks/crosstalk_controls/cc1_silent_phase/` … `cc6_coactive_instants/`.
- **Exactness:** every script rebuilds stage g's coherence with stage g's own functions on the statistics' cycles (band datasets, 10 equalized cycles) and reproduces the stage h table first (≤ 7·10⁻¹⁶). The models are the stage h primary model `AUC_norm ~ AgeYears_z * condition + (1|subject)` (effects coding, REML, Satterthwaite), with Holm across the 4 pair × band models of each variant.

## Answer in short

1. **The TA age effect (HighBeta and Gamma) survives every control:**
   - removing a silent-phase baseline (§1);
   - partialling out the triceps surae signals (§3);
   - restricting the metric to the instants where both TA muscles are active, including a common window that removes any difference in duration or phase composition (§4).
2. **It sits mainly in the swing burst** (60–100 %), where it is significant in both bands.
3. **A leg-wide shared component exists:** TAdist and SOL are as coherent as the two TA electrodes (§2). But it is not what the two TA electrodes share: removing it leaves the TA age effect unchanged (§3).
4. **The TA Gamma surface effect weakens when only active instants count:** p_Holm 0.0006 → 0.004 / 0.058 / 0.23 for activity thresholds 0.3 / 0.5 / 0.7. Part of it is carried by instants where the muscles are inactive; the inactive share of the POI is larger on the High surface (validity checks §3.1).
5. **The SOL–GM HighBeta age effect is not supported.** It disappears with active instants only, and after partialling out the TA. It lives in early stance (0–30 %), where SOL–GM are mostly inactive.
6. **Not excluded:** potentials of the TA's own motor units reaching both TA electrodes (intramuscular volume conduction). It exists only with activity and does not pass through the other muscles, so none of these tests can remove it. It is a standard limitation of two-electrode recordings on one muscle.

## 1. Silent phase (cc1; validity_checks §3.5 option D)

- **Method:** AUC_norm over a silent window fixed beforehand: TA 25–55 %, SOL–GM 70–95 %. Stage c burst masks of the same cycles confirm the windows are silent: a muscle is active at 0.6–4.6 % of their points.
- **Coherence in silence is as high as in the POI or higher:**
  - TA HighBeta 0.20 against 0.20;
  - TA Gamma 0.27 against 0.21;
  - SOL–GM Gamma 0.20 against 0.17.
  - This does not mean a large common signal. Coherence is a ratio, and when both signals are small, any small common content (reference, noise, far field of another muscle) dominates it.
- **For the TA, silent-phase coherence has no age effect** (p_Holm = 1). The TA age effect survives subtracting it (HighBeta p_Holm = 0.018, Gamma 0.023) and adding it as a covariate (0.0007, 0.014).
- **For SOL–GM, Gamma coherence in swing is age-dependent:** young children 0.257, adults 0.144, p_Holm = 0.014. In swing the SOL–GM are silent and the TA is active.

![](../Results/checks/crosstalk_controls/cc1_silent_phase/CC1_PROFILES_POI_VS_SILENT.png)

## 2. Distant pairs: TA against the triceps surae (cc2; option E)

**Method:**
- The cycles kept in both pairs (37–38 participants, 90–92 legs × surfaces).
- All four muscles transformed on one shared set of transform segments.
- 10 evenly spaced cycles.
- Six pairs on the same cycles.

| TA POI | TAprox–TAdist | TAdist–SOL | TAprox–SOL | TAprox–GM | TAdist–GM |
|---|---|---|---|---|---|
| AUC Gamma | 0.224 | **0.293** | 0.151 | 0.127 | 0.171 |
| AUC HighBeta | 0.214 | **0.220** | 0.145 | 0.124 | 0.138 |
| Phase, Gamma | 178° | **16°** (R = 0.68) | 163° | dispersed | 53° |
| Gamma, young children / adults | 0.261 / 0.192 | 0.354 / 0.239 | 0.184 / 0.126 | 0.135 / 0.103 | 0.157 / 0.140 |

- **TAdist and SOL share a zero-lag, same-polarity component** as strongly as the two TA electrodes share theirs, and it is higher in young children. A true common drive between antagonists at zero lag is implausible, so this is volume conduction between the two compartments.
- **Statistics:** in this small subset, no control pair reaches significance after Holm. The smallest uncorrected p are 0.046 for TAdist–SOL Gamma and 0.057 for TAprox–SOL HighBeta. TA–TA itself is at p = 0.07 / 0.10 here, with the full-sample estimate.

![](../Results/checks/crosstalk_controls/cc2_control_pairs/CC2_CONTROL_PAIRS.png)

## 3. Partial coherence (cc3)

**Method:**
- At every frequency and % of the cycle, the part of the TAprox–TAdist cross-spectrum linearly predictable from SOL and/or GM is removed: S_xy|Z = S_xy − S_xZ S_ZZ⁻¹ S_Zy. The same is done for SOL–GM from TAprox and/or TAdist.
- It runs on exactly the statistics' cycles (272–273 TA, 128–131 SOL–GM signals; 22 are dropped where another muscle of the leg is flat or missing).
- The other muscles' stage b signals come from the stage c files; they are checked to be the same samples and cycles.
- The estimation floor rises from 1/N = 0.100 to about 0.111 (one signal removed) and 0.125 (two), equally for everyone.
- **Test of the formulas** (`cc_test_partial_coherence.m`):
  - they match the inverse of the full spectral matrix to 10⁻¹⁵;
  - on simulated data, removing a common source brings the coherence down to the floor, and removing an independent signal leaves it unchanged.

| Age effect on TA (per SD of age), p_Holm | Plain | SOL removed | GM removed | Both removed |
|---|---|---|---|---|
| HighBeta | −0.022, 0.002 | −0.023, 0.001 | −0.021, 0.002 | −0.022, 0.001 |
| Gamma | −0.020, 0.040 | −0.020, 0.020 | −0.019, 0.033 | −0.018, 0.021 |

- **TA:** the age effect does not move. Rule fixed beforehand: if it survives, what the TA electrodes share and what differs with age is not a leg-wide signal.
- **SOL–GM HighBeta:** the age effect does not survive (p_Holm 0.044 → 0.32 / 0.69 / 1). By the same rule this is ambiguous, because removing the TA may also remove real SOL–GM signal.

![](../Results/checks/crosstalk_controls/cc3_partial_coherence/CC3_AGE_EFFECT_PARTIAL.png)

## 4. Coherence over co-active instants only (cc4)

The statistics average the coherence over every POI instant with equal weight, but 19–32 % of the POI has neither muscle active. There, small common content gives high coherence (§1). Here the metric is restricted to instants where both muscles are active.

**Method:**
- **Metric:** the band-integrated profile a(t) = trapz over the band of coh(f, t) / bandwidth. AUC over a set of instants is mean(a(t)), identical to stage g's POI metric for the full POI (7·10⁻¹⁶).
- **Co-active:** burst probability over the 10 cycles ≥ θ in both muscles. Coherence at an instant is estimated across cycles, so it cannot be gated cycle by cycle.
- **Normalisation and duration:**
  - The AUC is a mean over instants, not a sum.
  - Every instant uses the same 10 cycles, so the estimation bias does not depend on how many instants are active; their number changes only the precision.
- **Validity checks:**
  - **Exclusions:** at least 50 co-active instants are required. None are excluded at θ = 0.3 and 0.5, and 1–2 per pair × band at θ = 0.7.
  - **Duration alone:** for each signal, 50 random contiguous POI blocks of its active length give the POI value on average (difference ≤ 0.0012).
  - **Active fraction:** similar across age groups (TA 0.59–0.64, SOL–GM 0.49–0.58). As a covariate it has no effect (p_Holm = 1).
  - **Composition:** the common active window, the same instants for everyone, defined on all data and not per group, removes any difference in duration or phase composition. It is TA 0–16, 67–84 and 96–100 %; SOL–GM 31–58 %.

| Age effect, p_Holm | POI (reference) | Active ≥ 0.3 | ≥ 0.5 | ≥ 0.7 | Common window | Swing (TA 60–100) active | Loading (TA 0–20) active |
|---|---|---|---|---|---|---|---|
| TA HighBeta | 0.0008 | 0.0006 | 0.0014 | 0.0015 | 0.0012 | 0.004 | 0.043 |
| TA Gamma | 0.029 | 0.018 | 0.015 | 0.018 | 0.014 | 0.003 | 0.27 |
| SOL–GM HighBeta | 0.029 | 0.22 | 0.43 | 0.84 | 0.85 | 1 (30–60) | 0.36 (0–30) |
| SOL–GM Gamma | 0.91 | 0.83 | 0.83 | 0.84 | 0.90 | 1 | 0.36 |

- **TA:** the age effect holds in every active-only variant, with the same or a slightly larger estimate (Gamma −0.024 to −0.025 per SD, against −0.021). The rule fixed beforehand (it holds with the common window and at θ = 0.5) is met.
- **TA Gamma surface effect:** p_Holm 0.0006 (POI) → 0.004 (θ 0.3) → 0.058 (θ 0.5) → 0.23 (θ 0.7); 0.073 with the common window. It is part carried by inactive instants.
- **SOL–GM HighBeta age:** it appears only where SOL–GM are mostly inactive (0–30 %, all instants, p_Holm = 0.014) and disappears when only active instants count. In that same sub-window, all instants, the age × surface interaction reaches p_Holm = 0.040 (0.093 before the 20 Hz fix). This window is not a planned test, so the result is exploratory.

![](../Results/checks/crosstalk_controls/cc4_active_only_auc/CC4_AGE_EFFECT_BY_VARIANT.png)
![](../Results/checks/crosstalk_controls/cc4_active_only_auc/CC4_COACTIVATION_PROFILES.png)

## 5. SPM / SnPM along the cycle, co-active part only (cc5)

**Method:**
- **Domain**, fixed before testing and the same for everyone: the common active window of §4. It is the POI instants where at least half of all legs have both muscles in a burst in at least half of their 10 cycles.
  - Segments shorter than 2 % of the cycle are dropped.
  - TA: 96 → 16 % (loading) and 66–83 % (swing). SOL–GM: 31–58 % (plus 20–23 % in Gamma).
- **Data:** per-signal coherence profiles from cc4, legs averaged within subject × surface.
- **Two tests:**
  1. Age group × surface (`anova2onerm`, surface repeated, as the stage h spectrum SPM), on participants with all three surfaces: TA 50, SOL–GM 25.
  2. Continuous age: regression of each participant's mean curve; every participant (TA 65, SOL–GM 52–53).
- **Two inference methods for each test:**
  - parametric SPM with the domain as ROI (spm1d `roi`; the correction covers the ROI only);
  - SnPM on each segment separately (spm1d has no ROI for SnPM), 1000 permutations, Bonferroni over segments.

| Significant clusters | Age groups (SPM / SnPM) | Continuous age (SPM / SnPM) |
|---|---|---|
| TA Gamma | **67–76 %**, p < 10⁻¹¹ / 0.001 | **67–74 %**, p = 4·10⁻⁶ / 0.001; also 78–80 %, p = 0.03 / 0.011 |
| TA HighBeta | none / 80.5–80.8 %, p = 0.001 | 78–80 %, p = 0.04 / 0.013 |
| TA loading (96 → 16 %) | age group × surface, HighBeta only: 14.5–15.8 %, p = 0.041 / 0.001 | none |
| SOL–GM (both bands) | none | none |

- **Surface main effect:** none in any domain, pair or band.
- **Age × surface interaction:** a single short TA HighBeta cluster at 14.5–15.8 % (1.4 % of the cycle, at the end of the loading segment). It appeared with the 20 Hz bin and is too short to interpret on its own: it is reported, not interpreted.
- **Reading:**
  - The TA age effect is located in **early swing** (about 67–76 % of the cycle, just after toe-off, while the TA lifts the foot), with coherence decreasing with age.
  - The parametric and nonparametric results agree.
  - The TA Gamma surface effect of the POI metric is not found in the co-active domain. On the surface figure, the High surface differs mainly around 20–30 % and 60–66 %, outside the co-active part.

![](../Results/checks/crosstalk_controls/cc5_spm_along_cycle/CC5_SPM_BY_AGE.png)
![](../Results/checks/crosstalk_controls/cc5_spm_along_cycle/CC5_SPM_BY_SURFACE.png)

## 6. What the co-active instants are (cc6, methods figure)

`cc6_coactive_instants_figure.m` draws the definition used by the co-active metric from real data (Gamma dataset). It is the article's Supplementary Fig. S4. The figure exists to prevent one misreading: that a single threshold on the group mean picks the instants.
- **A, B:** a young child and an adult on Flat. Each panel shows the bursts of both muscles in the 10 cycles, each muscle's burst probability, and that signal's own co-active instants (both ≥ 0.5, inside the POI).
- **C:** every signal's co-active instants, sorted by age. Each signal has its own set.
- **D:** the share of signals whose metric includes each instant. The common window (≥ 50 % of signals) is drawn here; it is used **only** by the SPM along the cycle (§5, `h_cycle_profile_spm`), never by the AUC.
- **How far the two differ** (`CC6_SUMMARY.csv`, medians per signal):
  - 15 % (TA) and 22 % (SOL–GM) of a signal's co-active instants lie outside the common window;
  - 16 % and 14 % of the common window is not co-active in that signal.
- **Check:** the burst probabilities, recomputed from the stage f bursts, equal those stored by stage g (< 10⁻¹²).

![](../Results/checks/crosstalk_controls/cc6_coactive_instants/CC6_COACTIVE_INSTANTS.png)

## Decision: the co-active metric is primary (2026-11-27)

Following §4–§5, stages g and h now compute the metrics over the co-active POI instants by default (`C.analysis.coherence_metric = "coactive"`, threshold 0.5, at least 50 instants).
- **Code:** `compute_coactive_poi_gating` builds the mask from the stage c bursts stored by stage f. Each metric uses the mask of the cycles that build its map (equalized for the statistics).
- **Downstream:** stage h's POI-averaged spectra and pooled coherence use the same instants.
- **Verification:**
  - the pipeline's co-active values equal cc4's (826 / 826 signals, ≤ 1e-15; identical models);
  - running with `"poi"` reproduces the earlier outputs exactly.
- **Outputs:** in the folders with the suffix `_coactive`. The whole-POI results stay in the folders without suffix and are the sensitivity analysis.
- **Checks in this report:** the read-only checks (artifact audit, cc1–cc5, validity checks) call `config_emg('coherence_metric', "poi")`, because they are checks of the whole-POI results.

## What remains

- **Intramuscular volume conduction of the TA** (its own motor units on both electrodes) cannot be separated from common drive with these data. Lag-sensitive measures (imaginary coherency) would remove it, but they would also remove a genuine near-synchronous drive, so a null result would be ambiguous.
- **TAdist–SOL cross-talk** is real and larger in young children. It does not drive TA–TA coherence (§3), but any TA–SOL analysis would be affected.

## Suggested limitation text

> Surface EMG coherence between two electrodes over the same muscle can include volume-conducted activity of the same motor units. To limit the influence of non-specific common signals, we verified that the age effect on TA coherence (i) was absent from coherence during the silent phase and survived subtracting it, (ii) was unchanged after partialling out the triceps surae signals, which share a zero-lag component with the distal TA electrode, and (iii) held when coherence was computed only over the instants when both TA electrodes recorded bursts, including a fixed window common to all participants. Intramuscular volume conduction, which scales with electrode distance relative to muscle size, cannot be excluded as a contributor to the larger coherence in young children. The surface effect on TA Gamma coherence and the age effect on SOL–GM HighBeta coherence depended on instants without muscle activity and should be interpreted with caution.
