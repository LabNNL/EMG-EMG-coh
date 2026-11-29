# Gait parameters: manipulation check and walking speed

Run on 2026-10-25 with band set `highbeta_gamma`, for 80 participants and 10,675 gait cycles. Rerun on 2026-11-27: the tables are byte-identical, and the post hoc tests and figures for the reduced datasets were added (§3.3).

Rerun on 2026-11-28 on the **co-active** stage h outputs (the coherence analysis since 2026-11-27):
- Only `COHERENCE_SPEED_SENSITIVITY.csv` changed (§2). Every gait table is byte-identical, because the gait analysis depends only on stage f, which both coherence metrics share.
- The figures lost their embedded titles (the legends go in the article). Panel headers use S (surface), A (age) and A×S (interaction), and give exact FDR p-values.
- Archive: `attic/ResultsArchive/_archive_before_gait_coactive_2026-11/`, `mat_data/_archive_before_gait_coactive_2026-11/`.
- Rerun again the same day after the 20 Hz edge fix of stages g and h (`freq_in_band`; HighBeta now includes its 20 Hz bin). Only the HighBeta rows of `COHERENCE_SPEED_SENSITIVITY.csv` changed. Gamma estimates and raw p-values are identical; three Gamma Holm p-values of non-significant speed terms moved, because Holm runs across the four models. Archive: `_archive_before_gait_20hz_edge_fix_2026-11/` (same two places).

- **Code:** `main_kinematics_analysis.m`, which runs `gait_extract_cycles` → `gait_participant_tables` → `gait_stats` → `gait_figures`.
- **Tables:** `Results/tables/gait/`.
- **Figures:** `Results/figures/gait/`, PNG at 300 dpi (PDF on request: `formats` in the settings block of `gait_figures.m`).

## What was computed

Gait cycles run from heel strike to the next heel strike of the same leg. They come from the Vicon foot-strike and foot-off events of the C3D files that stage a used. Heel strikes are converted to EMG samples exactly as stage a does, so every cycle kept for coherence is matched to its gait cycle. All 15,481 kept pair × band cycles matched.

| Parameter | Definition |
|---|---|
| Speed (m/s) | Horizontal displacement of the pelvis centroid (LASI, RASI, LPSI, RPSI) over the cycle ÷ stride time. Heel displacement is used instead for the 9 participants recorded without pelvis markers (see data issues). |
| Dimensionless speed | v / √(g · L0) (Hof 1996). L0 = `L0_m` from the metadata: L0/height has a median of 0.53 (0.46–0.57), as expected for leg length. |
| Cadence | 120 / stride time (steps/min) |
| Stride length / L0 | Heel displacement along the direction of progression ÷ L0 |
| Step length | Along the direction of progression, between each heel at its own heel strike. The two steps add up to the stride, so mean step length is stride/2 and is not analysed separately. |
| Step width | Perpendicular to progression, between the two heels at their heel strikes; mean of the two steps |
| Stance %, double support % | From the foot-off events of both legs |
| CV of stride time, stride length, step width | Per participant × leg × condition (at least 5 cycles), then averaged over legs |
| Minimum foot clearance | Lowest toe height in mid-swing minus the median toe height in the preceding stance. Analysed **on Flat only**: on uneven surfaces the floor height varies. |

**Two datasets**
- (a) All cycles that pass the gait QC.
- (b) Only the cycles kept for each coherence model (pair × band mask).

In both, cycles are averaged within each leg, then the legs are averaged, as for coherence.

**Models**
- The same models as for coherence: `param ~ AgeYears_z * condition + (1|subject)`, and the same with `age_group` instead of continuous age. Effects coding, REML, Satterthwaite DF.
- p-values are BH-FDR adjusted across the 11 parameters, per term.
- Post hoc tests are contrasts of model-estimated means (95% CI; Cohen's d = difference / √(σ²_subject + σ²_residual)), FDR-adjusted within each family.

## 1. Do the uneven surfaces disrupt gait?

**Yes, at every age, and in a dose-dependent way: Flat < Medium < High.**

- The surface effect is significant for all 10 parameters measured on every surface (p_FDR < 0.001).
- Foot clearance is analysed on Flat only, so it has no surface effect to test.

Flat vs High, pooled over age groups (difference, Cohen's d):

| Parameter | Flat − High | d |
|---|---|---|
| Dimensionless speed | 0.042 slower on High | 0.63 |
| Cadence | 6.7 steps/min lower | 0.71 |
| Stride length / L0 | 0.065 shorter | 0.39 |
| Step width | 1.0 cm wider | 0.44 |
| Stance | 0.9 % of cycle **shorter** on High (see note) | 0.55 |
| Double support | 1.9 % of cycle **shorter** on High (see note) | 0.58 |
| Stride-time CV | 2.0 points higher | 1.19 |

**Note on stance and double support (corrected 2026-11-25, updated 2026-11-27):**
- An earlier version of this table said they were *longer* on High.
- The model contrasts (`GAIT_POSTHOC.csv`) and the raw means show they are **shorter** with the Nexus events:
  - stance 64.1 / 63.5 / 63.2 % on Flat / Medium / High;
  - double support 28.3 / 27.0 / 26.3 %.
- With an independent event detection the sign reverses (§3.4). Their surface effect is therefore not interpreted, and they appear only in the supplementary figures.

Medium vs Flat goes the same way with smaller effects (d 0.2–0.5). Stride length is the exception: it does not differ between Flat and Medium.

**By age group**
- **Flat vs High** is significant in all four age groups for speed, cadence and stride-time variability (p_FDR ≤ 0.004), and for stance (p_FDR ≤ 0.043). Double support is significant in every group except the young children (p_FDR = 0.050). For stance and double support, see the note above and §3.4.
- **Young children are the most sensitive.**
  - They already slow down on Medium (dimensionless speed, d = 0.75; children d = 0.33; adolescents and adults n.s.).
  - Their strides shorten most on High (stride length / L0, d = 0.85; n.s. in the other groups).
- **Adults widen their steps most on High** (d = 0.69).
- **Interactions:** stride-length variability is the only parameter with a significant age × surface interaction (p_FDR < 0.001). It rises most on High in the youngest children. Stride length and dimensionless speed have interaction p_FDR of 0.056 and 0.069.

**Age (continuous)**
- Absolute speed rises with age: +0.12 m/s per 10 years, p_FDR < 0.001.
- Dimensionless speed does not change with age (p_FDR = 0.27). Once scaled to leg length, all groups walk at a similar relative speed.
- Cadence, normalised stride length and every variability measure decrease with age (p_FDR < 0.001).

**Figures** (since 2026-11-28; PNG, the 4 main parameters: dimensionless speed, stride length / L0, step width, stride-time CV)
- `FIG_GAIT_AGE`: continuous age. Participant means over surfaces, with the model's age line and 95% CI. Header: A.
- `FIG_GAIT_SURFACE`: surface only. Participants pooled over ages, mean ± 95% CI, and brackets for the FDR-significant model contrasts. Header: S.
- `FIG_GAIT_AGE_X_SURFACE` (main text candidate): age group × surface, mean ± SD. Headers: S, A, A×S.
- The same three for each reduced dataset (§3.3), with that dataset's own models, in `reduced_datasets/<PAIR>_<BAND>/` (suffix `_REDUCED_<PAIR>_<BAND>`).
- `FIG_GAIT_EFFECT_SIZES_DATASETS`: Cohen's d of Medium − Flat and High − Flat, all cycles against each reduced dataset.
- `FIG_COHERENCE_SPEED_FOREST`: see §2.
- Panel headers are the continuous-age model's p_FDR. The parameters, layouts, reduced datasets and formats are set in the settings block at the top of `gait_figures.m`.
- Stance and double support are left out of the figures. An independent event detection (`Tools/gait_checks/gc1b_events.m`) gives the opposite sign for their surface effect, so it depends on how heel strike is defined on uneven ground.
- The age-group model (`param ~ age_group * condition + (1|subject)`, `GAIT_LME_CATEGORICAL_AGE.csv`, age-group contrasts in `GAIT_POSTHOC.csv` family `age_all_conditions`) gives the same picture as continuous age.
  - One exception: the age × surface interaction for stride length / L0 reaches p_FDR = 0.035 with age groups, against 0.056 with continuous age. The youngest group shortens its stride most on High.
- Until 2026-11-28 the step also drew `_ALL`, `_SUPP_OTHER` and `_CATEGORICAL` versions, `FIG_GAIT_AGE_GROUPS` and `FIG_SPEED_AGE` (archived in `attic/ResultsArchive/_archive_before_gait_figures_simplified_2026-11/`; code in git before that date).

**Supplementary parameters** (their own FDR family, so the main p-values above are unchanged): stride time, absolute stride and step length, step-length asymmetry (|left − right step| / mean step) and heel-based speed. - All change with age (p_FDR < 0.001).
- Asymmetry falls from about 11% in young children to about 5% in adults. It also rises on the uneven surfaces (p_FDR < 0.001), more so in the young (age × surface p_FDR < 0.001).
- Absolute step length is half the stride length by construction, so its statistics are those of stride length. Tables: `GAIT_LME_CONTINUOUS_AGE.csv`, `GAIT_LME_CATEGORICAL_AGE.csv`, `GAIT_POSTHOC.csv`.

## 2. Does accounting for speed change the coherence conclusions?

**Method**
- Each of the 4 primary coherence models was refitted with walking speed added, from the same cycles as that model (dataset b).
- Speed was split into two terms:
  - a **between-participant** term: the participant's mean speed, z-scored;
  - a **within-participant** term: the condition's deviation from that mean.
- This was done twice: with dimensionless speed and with absolute speed.
- Holm correction across the 4 models, as in the primary analysis.
- The refit without speed reproduces the published table exactly. Every model row had a speed value, so no rows were lost.

**Age effect on coherence, co-active metric** (estimate per SD of age [95% CI], p_Holm; rerun 2026-11-28):

| Model | Primary | + dimensionless speed | + speed (m/s) |
|---|---|---|---|
| TA HighBeta | −0.023 [−0.035, −0.011], 0.0014 | −0.018 [−0.029, −0.007], 0.010 | −0.029 [−0.041, −0.017], 4.8 × 10⁻⁵ |
| TA Gamma | −0.025 [−0.042, −0.008], 0.015 | −0.022 [−0.039, −0.005], 0.042 | −0.028 [−0.046, −0.010], 0.010 |
| SOL–GM HighBeta | +0.007 [−0.004, 0.018], 0.43 | +0.007 [−0.004, 0.017], 0.42 | +0.004 [−0.008, 0.016], 1.00 |
| SOL–GM Gamma | +0.002, 0.83 | +0.003, 0.73 | −0.005, 1.00 |

- **TA age effects (HighBeta, Gamma):** remain significant with either speed measure. With dimensionless speed the estimate shrinks by 22% (HighBeta) and 12% (Gamma).
- **SOL–GM:** no age effect with or without speed (with the co-active metric there is none to begin with).
- **TA Gamma surface effect:** p_Holm = 0.058 in the primary model; 0.031 with dimensionless speed and 0.026 with m/s. Adjusting for speed does not remove it.
- **Within-participant speed** is never significant (p ≥ 0.12). The surface effects on coherence are therefore not explained by walking more slowly.
- **Interactions:** none appears in any model.
- **Between-participant speed** predicts TA HighBeta coherence: +0.021 per SD of dimensionless speed, p = 0.0003 (m/s: +0.018, p = 0.004). Faster walkers have higher coherence, independently of age. It predicts none of the other three models (p ≥ 0.10).

Whole-POI metric (before 2026-11-27, now a sensitivity analysis), for reference: TA HighBeta age 0.0005 → 0.003 (dimensionless speed) → < 0.001 (m/s); TA Gamma age 0.028 → 0.050 → 0.033; SOL–GM HighBeta age 0.028 → 0.024 → 0.094; TA Gamma surface unchanged (0.0005, 0.0003). Archived tables: `attic/ResultsArchive/_archive_before_gait_coactive_2026-11/`.

**Collinearity**
- Age vs dimensionless speed: r = −0.12 (Spearman −0.15).
- Age vs absolute speed: r = 0.47 (Spearman 0.56).
- All VIFs ≤ 1.8, so collinearity does not limit the adjusted models.

**Conclusion (co-active metric):** speed does not account for the coherence findings. Both TA age effects stay significant with either speed measure, and within-participant speed never predicts coherence.

Figure: `FIG_COHERENCE_SPEED_FOREST` (primary model, + dimensionless speed, + m/s; the same-rows refit equals the primary model and is only in the CSV). Tables: `COHERENCE_SPEED_SENSITIVITY.csv`, `AGE_SPEED_COLLINEARITY.csv`.

## 3. Checks of the gait analysis (2026-11, read-only)

- **Scripts:** `Tools/gait_checks/`.
- **Outputs:** `Results/gait_checks/`.
- **Inputs:** the gait cycles, stage f, the C3D files.
- None of the checks changes the pipeline. Step 3.3 adds tables and figures to `gait_stats` and `gait_figures` without changing the existing ones.

### 3.1 Per-cycle plausibility (`gc1_plausibility`)

**Correct computation**
- Recomputing two trials (a young child, an adult) directly from the C3D event times gives identical stride time, stance and speed.
- Internal consistency:
  - double support = 2·stance − 100 (median difference 0);
  - the two steps add up to the stride;
  - left and right stance never differ by more than 5 points (240 participant × condition).

**Flagged cycles**
- 294 of 10,675 cycles fall outside plausibility ranges or more than 5 MAD from their leg's median.
- Most are young children (3.5–5.5 years) with strides longer than 2.2 × L0. That is plausible, and nothing was removed.

**Steady-state walking**
- A trial has a median of 2 cycles per leg.
- In trials with at least 3 cycles, the last cycle is about 2 % slower than the middle ones (ratio 0.975 / 0.99 / 0.986 on Flat / Medium / High).
- The first cycles do not differ, and neither do stride time or stance.

**Variability between trials**
- Per leg and surface, 47–70 % of the stride-time variance lies between trials, so the pooled CVs include trial-to-trial differences.
- The within-trial CV still rises with the surface: 2.0 / 3.2 / 5.1 % (medians).

### 3.2 Are the cycles kept for coherence representative? (`gc2_kept_vs_dropped`)

**Kept vs dropped cycles of the same leg signal, in all 4 datasets**
- No difference in speed, stride time, stride length or step width (< 1.5 % or 0.4 cm), and no dependence on the surface (p ≥ 0.13).
- Stride-time CV is the same on the kept cycles as on all cycles of the leg (difference ≤ 0.1 point).
- On High, kept cycles lie slightly *further* from the leg's median stride time (+0.5 to +0.7 point). The selection does not favour the steadier strides.

**Fewer cycles are kept on the uneven surfaces**
- Example: TA, children: 53 % of cycles kept on Flat against 35 % on High.
- Logistic mixed model: surface p < 10⁻³⁵, age group × surface p < 10⁻¹⁰.
- Most of the loss is whole leg signals excluded (TA: 276 included of about 480).
- The reduced datasets therefore differ in composition across surfaces, which §3.3 checks.

### 3.3 Manipulation check on the reduced datasets (`gait_stats`, `gait_figures`)

The dataset (a) models and post hoc tests were run on each dataset (b).
- Tables: `GAIT_LME_CATEGORICAL_AGE_COHERENCE_CYCLES.csv`, `GAIT_POSTHOC_COHERENCE_CYCLES.csv`.
- Figures: the three layouts per dataset in `Results/figures/gait/reduced_datasets/<PAIR>_<BAND>/`, and `FIG_GAIT_EFFECT_SIZES_DATASETS` (Cohen's d, all cycles against each reduced dataset).
- One contrast refitted by hand (TA Gamma, speed Flat − High) matches the table to 10⁻¹⁰.

**All ages pooled:** the surface effect is significant for all 10 parameters in all 4 datasets (p_FDR ≤ 0.012). The direction is the same as on all cycles, and the effect sizes overlap.

**Within age groups** (Flat vs High; parameters with p_FDR < 0.05, out of 10):

| | All cycles | TA HighBeta, Gamma | SOL–GM HighBeta, Gamma |
|---|---|---|---|
| Young children | 9 | 8, 8 | 8, 8 |
| Children | 8 | 8, 8 | 4, 4 |
| Adolescents | 8 | 6, 6 | 1, 1 |
| Adults | 9 | 8, 8 | 5, 5 |

- **TA:** the per-age-group surface effects hold.
- **SOL–GM:** fewer contrasts are significant, but this is a loss of power, not a weaker disturbance (see below). Gait claims on the SOL–GM data should stay at the pooled level.
- **The young children's sensitivity holds in every dataset:**
  - slowdown on Medium, d = 0.53–0.74 (all cycles: 0.75);
  - stride shortening on High, d = 0.87–1.15 (0.85).

Participants per age group (in brackets: those with both Flat and High, on which the Flat − High contrast rests):

| | All cycles | TA Gamma | SOL–GM Gamma |
|---|---|---|---|
| Young children | 15 (15) | 10 (9) | 13 (8) |
| Children | 24 (24) | 20 (16) | 17 (8) |
| Adolescents | 17 (17) | 16 (12) | 10 (6) |
| Adults | 24 (24) | 19 (14) | 13 (6) |

**Why the SOL–GM age-group contrasts are weaker.** Many SOL–GM legs are excluded on High, so only 6–8 participants per age group have both Flat and High, against 15–24 on all cycles. The effect sizes are mostly preserved. Cohen's d, High − Flat, all cycles → SOL–GM Gamma:

| | Young children | Children | Adolescents | Adults |
|---|---|---|---|---|
| Dimensionless speed | −0.99 → −1.20 | −0.54 → −0.35 | −0.57 → −0.43 | −0.42 → −0.81 |
| Step width | 0.60 → 1.15 | 0.00 → −0.39 | 0.48 → 0.61 | 0.69 → 1.20 |
| Stride-time CV | 0.99 → 1.85 | 1.01 → 0.56 | 1.31 → 1.22 | 1.46 → 1.46 |

- Cadence and stride length follow the same pattern.
- The stride-length and step-width CVs shrink more in some groups (e.g. stride-length CV in adults, 0.63 → 0.37). These CVs are computed from fewer cycles in the reduced dataset and are noisier.
- A non-significant SOL–GM contrast in one age group (e.g. adolescents, n = 6 paired) is therefore not evidence that gait is undisturbed in that group. For per-age-group statements, cite all cycles or TA.

### 3.4 Event timing: Nexus events vs an independent detection (`gc1b_events`)

The Nexus events (placed by hand) remain the ground truth of the pipeline. The independent detection (Zeni et al. 2008: heel and toe position relative to the pelvis, along the direction of progression) is only a check, and it has its own limits on uneven ground. The 267 trials of the 9 participants without pelvis markers are left out, so 73 participants are compared.

**Event by event**

| | Matched within ±100 ms | Zeni − Nexus, Flat / Medium / High (median) | Change with the surface |
|---|---|---|---|
| Toe-off | 99 % | −14 / −14 / −13 ms | none (p ≥ 0.4) |
| Heel strike | 90–92 % | −12 / −21 / −28 ms | −16 ms on High (p < 10⁻²⁹); spread doubles |

**Consequences**
- **Stride time is unaffected** (median difference 0.1 ms), and so are speed, cadence and stride length.
- **Stance and double support:** the sign of the surface effect depends on the event set.

| High − Flat | Nexus | Zeni |
|---|---|---|
| Stance | −1.1 points | +0.6 points |
| Double support | −2.1 points | +1.1 points |

  - The 16 ms heel-strike shift accounts for the whole difference.
  - Without force plates it cannot be said which is right, so these two parameters are not interpreted.
- **Stride-time CV rises with the surface with both event sets:**
  - High − Flat: +1.9 points with Nexus, +1.0 with Zeni (both p < 10⁻⁴);
  - participant-level r = 0.98 between the two.
  - The direction is robust. Part of the Nexus increase may come from how heel strike is placed on High.

## 4. Data issues found

1. **No pelvis markers for 9 participants:** CTL_08, 30, 32, 33, 35, 68, 69, 72 and 76 were recorded with a reduced, lower-limb marker set. Their speed is heel stride length ÷ stride time.
   - Where both measures exist, heel and pelvis speed agree: median difference −0.1%, IQR ±1.5%.
   - `speed_source` (per cycle) and `pct_speed_from_heel` (per participant) record which measure was used.
2. **CTL_72 is an outlier** in all three conditions: 2.0 m/s and a stride of 2.1 m (2.2 × leg length) at a normal cadence. Heel and toe markers agree, so this is not one bad marker. The toe marker sits unusually high (17–21 cm at heel strike). It could be a calibration or labelling problem; worth checking in Vicon.
   - Leaving CTL_72 out (`C.gait.params.exclude_subjects`) changes no conclusion. The coherence age effects with dimensionless speed have p_Holm of 0.006, 0.068, 0.029 and 0.99.
   - CTL_72 is kept in the reported results.
3. **Gait QC dropped 183 of 10,858 cycles:**
   - 135 had a missing heel marker;
   - 46 had pelvis and heel speeds differing by more than 15%, mostly on High;
   - 2 had a stride time outside 0.5–2 s.
   - 96–98% of the coherence cycles pass the gait QC.
4. **Event resolution:** the events were placed on 100 Hz marker frames, so durations come in 10 ms steps, about 1% of a stride.
5. **Double support** is missing for the first cycle of a trial when no contralateral toe-off was labelled before it.
6. **Minimum foot clearance** is a few millimetres negative for a few participants, because the stance reference is the median toe height. It is not interpretable on Medium and High.
7. **The old kinematics step** (`build_kinematics_for_coherence_cycles`, now replaced) had several problems:
   - it counted strides once per pair and band;
   - it measured along the Y axis only;
   - its step lengths did not add up to the stride (median ratio 1.08).

   The new steps replace it.
8. **Equalized coherence:** coherence uses an equalized number of cycles drawn from the kept cycles. Dataset (b) averages gait over all kept cycles of each pair × band, not over each draw.
9. **55 cycles start at sample 1 (found 2026-11-27, open):**
   - In 55 trials a Nexus heel strike lies before the start of the recording. `get_event_indices` maps it to sample 1, so the first cycle starts at the beginning of the file instead of at the heel strike.
   - This affects stage a in the same way as the gait cycles: 55 of 10,858 cycles, 54 of them pass the gait QC, and 34 of the 7,792 kept Gamma coherence cycles (0.4 %).
   - A fix (drop events before the first frame) needs a rerun of stages a–e.
