# Artifact band audit: small artifacts and the analysed band (2026-11-27)

A colleague objected that small artifacts, low in amplitude or short, escape the burst QC, and that if they appear on both electrodes they inflate the coherence. This audit tests that objection on the current `highbeta_gamma` results. It is read-only: the pipeline, `mat_data/` and the existing `Results/` were not changed.

- **Scripts:** `Tools/artifact_band_audit/s1_data_loss_inventory.m` … `s7_sensitivity_models.m`. Run each from the repo root with `matlab -batch "run('Tools/artifact_band_audit/<name>.m')"`, in order:
  - s2 needs s1's output;
  - s3 needs s2's;
  - s4 needs s2 and s3;
  - s7 needs s4, s5 and s6.
- **Run times:** about 13 min in all (s4 3 min, s5 5 min, s6 3.5 min; the others under a minute).
- **Outputs:** `Results/checks/artifact_band_audit/step1_data_loss/` … `step7_sensitivity_models/` (CSV tables, figures, a log per step).
- **Inputs:**
  - stage c burst files, stage e burst QC summary, stage f cycle tables and pair signals;
  - the stage h input tables `T_row_before_leg_average.csv` and `T_subject_after_leg_average.csv`, and `CONTINUOUS_AGE_LME_TABLE.csv`.
- **Every step first reproduces the pipeline exactly**, so its comparisons start from the real numbers:
  - stage f's cycle decisions: 0 differences in 41,774 cycles;
  - stage c's burst masks: 1,659 / 1,659 signals;
  - stage g's AUC_norm: 826 / 826 signals, ≤ 5·10⁻¹⁶;
  - stage h's model p-values: ≤ 10⁻⁹.
- **Revert point:** tag `before-artifact-audit` (`5782d78`).
- **Numbers updated 2026-11-28** after the 20 Hz edge fix (`freq_in_band`; HighBeta now includes its 20 Hz bin, and s7 was rerun after s5). HighBeta values rose by about 10 %; Gamma did not change; s1–s3 are byte-identical. No conclusion changed, but SOL–GM HighBeta age is fragile in one more variant (§7). The values before the fix are in `attic/ResultsArchive/_archive_before_20hz_edge_fix_2026-11/artifact_band_audit/`.

Principle: exclude or correct only what changes the analysed quantity, which is the normalised 20–60 Hz cross-spectrum over the POI of the 10 equalized cycles. That quantity is measured directly rather than assumed.

## Answer in short

1. **The objection is partly right.** Two zones are never checked by the QC, yet stay in the analysed cycles:
   - envelope excursions shorter than 50 ms, which stage c removes from the burst mask (`min_run_1`);
   - everything between bursts.
2. **These zones carry little of what is analysed:**
   - 5–8 % of the 20–60 Hz energy in the analysed window, equal across age groups;
   - their spectral shape is that of muscle activity;
   - their link to how much a cycle changes the coherence is nil (§3, §4).
3. **The burst QC also protects the analysed band.** Within the same signal, cycles rejected by the clustering (d_a) alone have more 20–60 Hz power and a spectrum shifted towards low frequencies (§2). Relaxing d_a would double the SOL–GM data, but these data are not clean (§1, §2).
4. **Leakage from below 20 Hz into HighBeta is about 1.5 %**, and nil in Gamma (§5).
5. **There is no measurable common content locked to the gait cycle**: cycle-shuffled coherence sits at the 1/N floor (§6).
6. **The TA results hold under every variant** (outlier or dominant cycles removed, 18 Hz high-pass, cycle-locked part removed): age in HighBeta and Gamma, and condition in Gamma. **SOL–GM HighBeta age is fragile** (§7).
7. **Not covered:** the zero-lag, inverted-polarity shared component of `docs/validity_checks.md` (probable cross-talk). It lives within each stride, so none of these tests can remove it (see the end of this document).

No pipeline change follows from the audit.

## 1. Where data is lost (s1)

The stage f cycle decision is recomputed with stage f's own overlap function (`check_bad_burst_phase_overlap`) under alternative burst-keep rules. The cycle rules themselves are unchanged:
- a cycle needs a burst and a good burst;
- it must have no bad burst within the wavelet-padded POI (79.6 ms at 20 Hz, 51.3 ms for Gamma);
- it must have no flatline;
- a pair signal needs 10 cycles.

| Pair signals with ≥ 10 cycles | TA | SOL–GM | SOL–GM participants |
|---|---|---|---|
| Current (d_b AND d_a) | 282 / 453 | 136 / 474 | 52 / 80 |
| Without the `medfreq < 20 Hz` rule | 296 | 138 | 53 |
| d_a alone (d_b ignored) | 298 | 138 | 53 |
| d_b alone (d_a ignored) | 330 | 275 | 67 |
| No burst rejection | 453 | 474 | 80 |

- **The burst QC accounts for all of the loss.** Almost every rejected cycle has a bad burst near the POI.
- **The `medfreq` rule costs little.** The clustering d_a costs most, through the conservative rule, and above all for SOL–GM.
- **Whole recordings are often lost.** Many excluded signals have no valid cycle at all; for example, 68 of the 107 excluded adult SOL–GM signals.
- **QC group of every pair cycle** (`S1_PAIR_CYCLE_GROUPS.csv`):

  | | Kept | Rejected by d_a alone | By d_b alone | By both | Other |
  |---|---|---|---|---|---|
  | TA | 5,993 | 1,176 | 359 | 2,565 | 89 |
  | SOL–GM | 2,928 | 2,796 | 105 | 4,743 | 133 |

![](../Results/checks/artifact_band_audit/step1_data_loss/S1_INCLUDED_SIGNALS_BY_SCENARIO.png)

## 2. The 20–60 Hz signal of cycles rejected by d_a alone (s2)

**Method:**
- Signal: stage b, 20–60 Hz band-pass, measured over the POI widened by the wavelet margin.
- Per cycle:
  - 20–60 Hz power relative to the signal's median (the cycle's weight in the averaged spectra);
  - 20–60 / 60–250 Hz power ratio (spectral shape);
  - crest factor;
  - transients shorter than 50 ms;
  - zero-lag correlation between the channels;
  - transients shared by both channels.

**Within-signal difference from the kept cycles** (median; signals that have both groups):

| | TA, d_a alone | TA, both | SOL–GM, d_a alone | SOL–GM, both |
|---|---|---|---|---|
| Relative 20–60 Hz power | +32 % | +56 % | +18 % | +29 % |
| 20–60 / 60–250 Hz ratio | +1.4 dB | +1.9 dB | +0.8 dB | +1.1 dB |

All p < 10⁻⁶ (Wilcoxon signed-rank).

- **Cycles rejected by d_a alone lie between kept and rejected-by-both, closer to the latter for TA.** They carry low-frequency-shifted power into the analysed band.
- **The decision rule, fixed beforehand, therefore says d_a also protects the analysed band.**
- **The rules keep their purpose.** `medfreq` and d_a separate physiological bursts from artifacts; this result adds that they also keep the 20–60 Hz signal clean.

![](../Results/checks/artifact_band_audit/step2_band_quality/S2_DISTRIBUTIONS_BY_QC_GROUP.png)

## 3. What `min_run_1` removes (s3)

Stage c's mask before `min_run_1` was rebuilt with stage c's steps and parameters: envelope above the median of each 1-minute window, flat samples removed. Re-applying `remove_short_runs_local` and `fill_short_zeros_local` gives the stored `burst_mask` exactly (1,659 / 1,659 signals). The short episodes are the samples above threshold that are not in the final mask: 14.7 % of all samples.

**In the analysed window of kept cycles:**
- **Size:** about 11 episodes per cycle, median 15 ms, peak envelope only 1.5–1.7 × the threshold.
- **Share of the 20–60 Hz energy** (median per cycle):
  - bursts, which the QC checks: 91–95 %;
  - short episodes: 3–5 %, reaching 30–35 % in the 5 % of cycles with the most;
  - background: 2–3 %.
  - The shares are the same in every age group.
- **Spectral shape** (20–60 / 60–250 Hz): short episodes −2.9 dB (TA) / −2.2 dB (SOL–GM), like bursts (−3.2 / −4.1 dB). Background is +0.5 / +0.1 dB, and the artifact-laden cycles of §2 are +2 to +6 dB. The episodes look like small fragments of muscle activity.
- **Simultaneity:** 51 % (TA) and 43 % (SOL–GM) of episodes coincide within ±5 ms with one on the other channel. Chance, estimated by shifting the other channel by ±200 ms, is 25 % and 27 %. Twice chance is expected for two electrodes on one muscle or on synergists that share their activation; it is not evidence of artifact.
- **Timing:** episodes occur in the low-activity phases around each muscle's bursts. They do not cluster at heel strike.

![](../Results/checks/artifact_band_audit/step3_short_runs/S3_ENERGY_SHARES.png)
![](../Results/checks/artifact_band_audit/step3_short_runs/S3_EPISODE_TIMING.png)

**A different hole: artifacts inside good bursts.** Step 2 found a few kept cycles with extreme one-channel 20–60 Hz power: CTL_07 Medium left TAprox, up to 3·10⁵ × the signal median. All their energy is inside bursts judged good by d_b and d_a. A likely reason is that d_b's spike rule compares each burst with the other bursts of the same signal, so an artifact repeated in several bursts is not an outlier. That signal is excluded by the cross-talk QC and does not reach the statistics.

## 4. Influence of each cycle on AUC_norm (s4)

Stage g's computation is redone with its own functions (`compute_pair_tfr`, the per-cycle interpolation of `compute_cycle_interpolated_coherence_core`, `compute_pair_poi_coherence_metrics`) on the band-specific datasets used by the statistics. Each of the 10 equalized cycles is then left out in turn (jackknife).

- **Typical change:** leaving out any cycle changes AUC_norm by +0.011 in the median. This is the coherence bias, 1/9 − 1/10.
  - 95th percentile of |Δ|: 0.030–0.039.
  - Per-signal jackknife SE: 0.026–0.052.
- **Outlier cycles:** 167 / 8,260 cycles (2.0 %) are outliers within their signal (|robust z| > 4 and |Δ| ≥ 0.01). They are spread evenly across age groups and go both ways: 46–79 % of them lower the coherence.
- **What drives influence:** |Δ| relates weakly to 20–60 Hz power (Spearman ρ = 0.03–0.14). It does not relate to short episodes, short transients or shared transients (ρ ≈ 0). 10 % of outlier cycles have a shared transient, against 7 % of all cycles.
- **Group means:** removing the outlier cycle of each signal raises every age group's mean by a similar amount (+0.002 to +0.011 in HighBeta, −0.001 to +0.006 in Gamma). The age differences do not change, e.g. young children − adults, TA HighBeta: 0.058 → 0.059.
- **Weakness of the method:** spectra are averaged without normalising each cycle, so one strong cycle can dominate a signal.
  - 129 / 8,260 cycles carry more than 30 % of a channel's band power.
  - Worst case: CTL_14 High right TA HighBeta, where one cycle carries 64 % and leaving it out moves AUC_norm from 0.26 to 0.49.
  - This is tested as a variant in §7.

![](../Results/checks/artifact_band_audit/step4_cycle_influence/S4_INFLUENCE.png)

## 5. Leakage from below 20 Hz (s5)

The Morlet (ω0 = 7) coefficient at 20 Hz still picks up 15 Hz at about −13 dB. The computation of §4 was repeated with an extra high-pass just before the wavelet:
- Butterworth order 4, 18 Hz, `filtfilt`;
- applied to each stretch that stage g transforms (`build_transform_segments`).

The same filter on both channels cancels out of the coherence at a single frequency, so only what reached the 20–30 Hz coefficients from below can change. The value is an upper bound: the filter also reweights 18–20 Hz inside the wavelet's bandwidth.

| | Median change | r, original vs filtered | Young children − adults, original → filtered |
|---|---|---|---|
| HighBeta TA | −0.003 (−1.6 %) | 0.985 | 0.0585 → 0.0577 |
| HighBeta SOL–GM | −0.001 (−1.2 %) | 0.991 | −0.0291 → −0.0292 |
| Gamma TA | 0.0000 (0.0 %) | 0.9996 | 0.0728 → 0.0725 |
| Gamma SOL–GM | +0.0001 (0.0 %) | 0.9998 | 0.0104 → 0.0102 |

The change is small in every age group (median −0.4 to −2.4 % in HighBeta), with no age pattern.

![](../Results/checks/artifact_band_audit/step5_leakage_highpass/S5_ORIGINAL_VS_HIGHPASS.png)

## 6. Common content locked to the gait cycle (s6)

**Method:**
- Surrogates pair cycle k of muscle 1 with cycle π(k) of muscle 2, where π is a random derangement (no cycle paired with itself). There are 100 per signal, on the 10 equalized cycles.
- Coupling within each stride, whose phase is random from stride to stride, is destroyed.
- Content locked to the gait cycle with a consistent phase (an impact or a cable artifact at the same % of every stride) survives.
- Without such content, the surrogate coherence is about 1/N = 0.10.
- The seed rule is that of `compute_surrogate_delta_coherence`.

| | True | Shuffled | Signals above the surrogate P95 | Young children − adults: true → minus shuffled |
|---|---|---|---|---|
| HighBeta TA | 0.202 | 0.100 | 81 % | 0.058 → 0.065 |
| HighBeta SOL–GM | 0.144 | 0.101 | 48 % | −0.029 → −0.020 |
| Gamma TA | 0.211 | 0.095 | 94 % | 0.073 → 0.076 |
| Gamma SOL–GM | 0.171 | 0.098 | 86 % | 0.010 → 0.013 |

- **The shuffled coherence sits at the floor across the POI** in every band, pair and age group.
- **Small exceptions, all in HighBeta, just after heel strike (5–15 % of the cycle):** adult SOL–GM reaches about 0.12–0.13, and adult and adolescent TA about 0.11.
- **No age-dependent cycle-locked content:** none is larger in young children, so it cannot explain the age effects.
- **SOL–GM HighBeta coupling is weak:** only 48 % of signals exceed the surrogate.

![](../Results/checks/artifact_band_audit/step6_cycle_locked_surrogate/S6_TRUE_VS_SURROGATE_PROFILES.png)

## 7. The primary models under the audit's variants (s7)

For each variant, the per-leg AUC_norm is replaced and legs are averaged as in `h_build_tables`. The primary model `AUC_norm ~ AgeYears_z * condition + (1|subject)` is then fitted with `fit_h_lme` and `get_lme_term_stats` (effects coding, REML, Satterthwaite), with Holm per term across the 4 models. The reference reproduces `CONTINUOUS_AGE_LME_TABLE.csv` (p ≤ 10⁻⁹, same n).

Holm-adjusted p, age:

| | Reference | Outlier cycles removed | Dominant cycle removed | 18 Hz high-pass | Minus shuffled mean | Above shuffled P95 |
|---|---|---|---|---|---|---|
| TA HighBeta | 0.0008 | 0.0037 | 0.0005 | 0.0006 | 0.0004 | 0.0001 |
| TA Gamma | 0.029 | 0.028 | 0.037 | 0.023 | 0.028 | 0.019 |
| SOL–GM HighBeta | 0.029 | 0.084 | 0.037 | 0.023 | 0.069 | 0.15 |
| SOL–GM Gamma | 0.91 | 0.99 | 0.88 | 0.93 | 0.69 | 0.59 |

- **TA Gamma condition:** p_Holm 0.0001–0.0006 in every variant.
- **Interactions:** none in any variant.
- **The two surrogate variants are on another scale**, coupling above the floor, so their estimates are not comparable in size; their p-values are. The thresholded one sets many weak signals to 0, which makes it a poor fit for SOL–GM HighBeta.
- **SOL–GM HighBeta age** (positive slope, unlike TA) holds in 3 of the 6 columns, the reference included. It fails without outlier cycles (0.084) and in both surrogate variants. Before the 20 Hz fix it also held without outlier cycles (0.040). It holds with log(age) but not with quadratic age. It is best reported as a secondary, fragile result; with the co-active metric it disappears (`docs/crosstalk_controls.md` §4).

![](../Results/checks/artifact_band_audit/step7_sensitivity_models/S7_AGE_EFFECT_BY_VARIANT.png)

## What this does not cover

- **The zero-lag, inverted-polarity shared component** (`docs/validity_checks.md` §1–3) is the open threat to interpretation.
  - It is present in the raw recordings, strongest in young children's TA, and stronger in kept than in rejected cycles (§2: zero-lag r = −0.16 against −0.05).
  - It lives within each stride, so the cycle shuffle removes it like real coupling. It is broadband and sits inside bursts, so neither the band checks nor the jackknife single it out.
  - It needs its own controls: the silent-phase control, and a TA–SOL / TA–GM cross-talk pair (`docs/validity_checks.md` §3.5, options D and E).
- **The acquisition sampling rate and the Delsys high-pass** remain unconfirmed (`docs/acquisition.md`).

## Possible refinements (not implemented)

None is needed for the current results. If wanted, each would be an addition behind a switch, with a before/after comparison, and the d_a + d_b QC would stay the method:
- **Report the jackknife SE** of each signal's AUC_norm, or use a robust (per-cycle normalised) average of the spectra, against single dominant cycles (§4).
- **A within-burst artifact check against the other signals of the same muscle**, for repeated artifacts inside good bursts (§3).
- **Re-admitting bursts rejected by d_a alone** is not supported by §2.

## Suggested wording for the Methods / Results

> The robustness of the coherence estimates to undetected artifacts was assessed with read-only sensitivity analyses. Within the same recordings, cycles rejected by the burst QC had a 20–60/60–250 Hz power ratio 1–2 dB higher than retained cycles, indicating that the QC also protected the analysed band. Envelope excursions too short to be classified as bursts (< 50 ms) and the inter-burst background carried 5–8 % of the analysed 20–60 Hz energy, with a muscle-like spectral shape and no relation to the influence of a cycle on coherence. An additional 18 Hz high-pass filter changed HighBeta coherence by about −1.5 % and Gamma coherence by 0 %. Cycle-shuffled surrogates sat at the estimation floor (1/N), indicating no common content locked to the gait cycle. The age effects on TA coherence (HighBeta and Gamma) and the condition effect on TA Gamma coherence held when outlier or dominant cycles were removed, after the high-pass filter, and after subtracting the surrogate level (all p_Holm < 0.04). The age effect on SOL–GM HighBeta coherence did not hold after subtracting the surrogate level (p_Holm = 0.07) or after removing outlier cycles (p_Holm = 0.08).
