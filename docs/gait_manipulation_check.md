# Gait parameters: manipulation check and walking speed

Run on 2026-10-25 with band set `highbeta_gamma`, for 80 participants and 10,675 gait cycles.

- **Code:** `main_kinematics_analysis.m`, which runs `gait_extract_cycles` → `gait_participant_tables` → `gait_stats` → `gait_figures`.
- **Tables:** `Results/bands_highbeta_gamma/gait_parameters/`.
- **Figures:** `Results/bands_highbeta_gamma/png_visualisation/gait_parameters/`, as PNG at 300 dpi and as vector PDF.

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

**Note (corrected 2026-11-25):** an earlier version of this table said stance and double support were *longer* on High. The model contrasts (`GAIT_POSTHOC.csv`, Flat − High = +0.9 and +1.9 points) and the raw means (stance 64.1 / 63.5 / 63.2 %, double support 28.3 / 27.0 / 26.3 % on Flat / Medium / High) show they are **shorter**. That is unexpected for a slower, more cautious gait. The events were placed by hand in Vicon Nexus, so this is not an artifact of an automatic detection threshold. It is reported as measured.

Medium vs Flat goes the same way with smaller effects (d 0.2–0.5). Stride length is the exception: it does not differ between Flat and Medium.

**By age group**
- **Flat vs High** is significant in all four age groups for speed, cadence and stride-time variability (p_FDR ≤ 0.004), and for stance (p_FDR ≤ 0.043). Double support is significant in every group except the young children (p_FDR = 0.050).
- **Young children are the most sensitive.**
  - They already slow down on Medium (dimensionless speed, d = 0.75; children d = 0.33; adolescents and adults n.s.).
  - Their strides shorten most on High (stride length / L0, d = 0.85; n.s. in the other groups).
- **Adults widen their steps most on High** (d = 0.69).
- **Interactions:** stride-length variability is the only parameter with a significant age × surface interaction (p_FDR < 0.001). It rises most on High in the youngest children. Stride length and dimensionless speed have interaction p_FDR of 0.056 and 0.069.

**Age (continuous)**
- Absolute speed rises with age: +0.12 m/s per 10 years, p_FDR < 0.001.
- Dimensionless speed does not change with age (p_FDR = 0.27). Once scaled to leg length, all groups walk at a similar relative speed.
- Cadence, normalised stride length and every variability measure decrease with age (p_FDR < 0.001).

**Figures**
- `FIG_GAIT_MAIN` (main text candidate): age group × surface.
- `FIG_GAIT_SURFACE`: surface only. Participants pooled over ages, mean ± 95% CI, and brackets for the FDR-significant model contrasts.
- `FIG_GAIT_AGE`: continuous age. Participant means over surfaces, with the model's age line and 95% CI.
- `FIG_GAIT_AGE_GROUPS`: the same data by age group.
- Each comes in three versions: the 6 main parameters, `_ALL` (all 11; `FIG_GAIT_SUPP_ALL` for the first) and `_SUPP_OTHER`.
- `_CATEGORICAL` versions take their statistics from the age-group model (`param ~ age_group * condition + (1|subject)`). `FIG_GAIT_AGE_CATEGORICAL` shows the age-group pairs that differ: model contrasts averaged over surfaces, FDR, in `GAIT_POSTHOC.csv` family `age_all_conditions`.
  - The age-group model gives the same picture as continuous age.
  - One exception: the age × surface interaction for stride length / L0 reaches p_FDR = 0.035 with age groups, against 0.056 with continuous age. The youngest group shortens its stride most on High.
- Also `FIG_SPEED_AGE`.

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

**Age effect on coherence** (estimate per SD of age [95% CI], p_Holm):

| Model | Primary | + dimensionless speed | + speed (m/s) |
|---|---|---|---|
| TA HighBeta | −0.021 [−0.032, −0.011], 0.0005 | −0.018 [−0.028, −0.008], 0.003 | −0.026 [−0.037, −0.015], < 0.001 |
| TA Gamma | −0.021 [−0.037, −0.005], 0.028 | −0.019 [−0.035, −0.002], 0.050 | −0.022 [−0.040, −0.005], 0.033 |
| SOL–GM HighBeta | +0.014 [0.004, 0.024], 0.028 | +0.014 [0.004, 0.024], 0.024 | +0.011 [0.000, 0.023], 0.094 |
| SOL–GM Gamma | −0.001, 0.91 | 0.000, 1.00 | −0.006, 0.40 |

- **TA HighBeta age effect:** unchanged with either speed measure.
- **TA Gamma age effect:** keeps its direction and size. It sits at the significance threshold with dimensionless speed (p_Holm = 0.050) and remains significant with absolute speed.
- **SOL–GM HighBeta:** unchanged with dimensionless speed, but no longer significant with absolute speed. Absolute speed is itself correlated with age (r = 0.47), so adjusting for it removes part of the age effect by construction. Dimensionless speed is not correlated with age (r = −0.12) and is the cleaner control.
- **TA Gamma surface effect:** unchanged (p_Holm = 0.0005 with dimensionless speed, 0.0003 with m/s). Within-participant speed is never significant (p ≥ 0.13), so higher Gamma coherence on High is not explained by walking more slowly.
- **Interactions:** none appears in any model.
- **Between-participant speed** predicts TA HighBeta coherence: +0.015 per SD of dimensionless speed, p = 0.004 (m/s: +0.012, p = 0.03). Faster walkers have higher coherence, independently of age. It predicts none of the other three models (p ≥ 0.08).

**Collinearity**
- Age vs dimensionless speed: r = −0.12 (Spearman −0.15).
- Age vs absolute speed: r = 0.47 (Spearman 0.56).
- All VIFs ≤ 1.8, so collinearity does not limit the adjusted models.

**Conclusion:** speed does not account for the main coherence findings. One qualification: with absolute speed the SOL–GM HighBeta age effect loses significance. This is a weaker finding anyway, and it also depends on the shape of the age curve (see `docs/acquisition.md`).

Figure: `FIG_COHERENCE_SPEED_FOREST`. Tables: `COHERENCE_SPEED_SENSITIVITY.csv`, `AGE_SPEED_COLLINEARITY.csv`.

## 3. Data issues found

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
