# EMG acquisition

What the recordings themselves say about how they were made. Nothing in this
project documented the hardware, so this was read back out of the `.c3d`
files. Regenerate any of it with:

```matlab
startup
audit_c3d_acquisition          % 240 files, one per participant x condition (~1 min)
```

which writes `Results/checks/acquisition_audit/` and three figures under
`Results/checks/acquisition_audit/figures/`:
- `EMG_SPECTRUM_BANDS.png`: the spectrum on a log frequency axis;
- `EMG_SPECTRUM_BANDS_LINEAR.png`: the same on a linear axis, 0–100 Hz and the full range;
- `HIGH_FREQUENCY_FLOOR.png`.

- The spectra use the same 240 files, restricted to the analysed muscles (TAprox, TAdist, SOL, GM, both legs). The channels are found with stage a's mapping (`Metadata/Association.m`).
- `'Muscles', "all"` gives every EMG channel instead.
- The figure shows one median spectrum per muscle plus the pooled one.
- Last run: 2026-10-26, 1,850 channel-spectra.

Statements below are grouped by how firm they are. The distinction matters:
some of this is written in the files, some is measured from the signals, and
some is an argument that could be wrong.

---

## Recorded in the files

Verified across **all 2379 `.c3d` files** in `Reworked_Data/`, 80 participants,
three conditions.

| | |
|---|---|
| Acquisition software | Vicon Nexus (`MANUFACTURER/COMPANY` = Vicon) |
| Nexus version | `2.14.0.139696h` for 2291 files; `2.8.1.111866h` for 88 |
| Analog sample rate | **2000 Hz**, every file without exception |
| Point (camera) rate | 100 Hz, so 20 analog samples per video frame |
| EMG sensors | 16 |
| Analog channels | 224 (242 where force plates are present) |
| Marker set | PlugInGait FullBody |

Four Vicon device plugins supply the analog channels, all at firmware 2.2.0:

| Plugin | Channels | Units |
|---|---|---|
| `Delsys EMG 2.2.0` | 16, `Sensor N.EMGN` | V |
| `Delsys IM EMG 2.2.0` | 16, `Sensor N.IM EMGN` | V |
| `Delsys Accelerometers 2.2.0` | ACC X/Y/Z | mm/s² (see note) |
| `Delsys IM AUX 2.2.0` | ACC, GYRO, MAG X/Y/Z | — |

So the sensors are Delsys Trigno-family with an inertial measurement unit.

### Three configuration signatures, none affecting EMG

| | files | difference |
|---|---|---|
| 1 | 1843 | the baseline above |
| 2 | 88 | older Nexus build 2.8.1 — **CTL_08, CTL_30, CTL_32** (CTL_30 and CTL_32 are mixed: 29 of 30 trials each) |
| 3 | 448 | three AMTI force plates present, 242 channels — **CTL_57-62, 69-76, 81** |

The EMG chain is **identical in all three**: same rate, same 16+16 channels,
same plugin version. The force plates add 18 channels (3 plates x Fx,Fy,Fz,
Mx,My,Mz) that nothing in this pipeline reads.

---

## Measured from the signals

| Finding | Evidence | Confidence |
|---|---|---|
| EMG input range **±11 mV** | Peaks reach 11.157 mV; 42 of 240 files exceed 5.5 mV, which is impossible on the ±5.5 mV setting | High |
| Accelerometer range **2 g** | Saturates at exactly 20.227 (= 2.063 g) in every file. An identical maximum across files is a clipping rail, not coincidence | High |
| Gyroscope and magnetometer **unused** | All 48 GYRO and 48 MAG channels are identically zero in every file | High |
| `EMG` and `IM EMG` are near-duplicates | Max difference 1.5–4.5 µV against signals of ~190 µV std. Same sensors through two plugin paths | High |
| **35 EMG channels hit the ±11 mV rail** | Clipping does occur. Stage d_b rejects bursts above 8 mV peak-to-peak, so these should already be excluded — worth confirming if you revisit artifact QC | High |

`Metadata/Association.m` maps all 80 participants to the plain
`Sensor_N_EMGN` family, so the pipeline uses the right channels and the
duplicate `IM EMG` copies cost nothing. The other 208 channels are ignored.

### Note on the accelerometer units

The c3d labels ACC as `mm/s²`, but the saturation value of 20.227 only makes
sense as m/s² (2.06 g). Treat the unit string as unreliable if you ever use
those channels.

---

## Inferred, and the reasoning

**Sensor bandwidth: not settled; the high end points to 20–450 Hz.**

Delsys sensors offer a 10–850 Hz and a 20–450 Hz mode. The two ends of the spectrum point in different directions. The spectra are those of the raw `.c3d` channels over whole trials: after the sensor's own filter, before any pipeline filtering.

The data are the median spectrum of the analysed muscles, pooled over TAprox, TAdist, SOL and GM, both legs: 1,850 channel-spectra from 240 files.

**What can and cannot be read from a spectrum.** The sensor's filter attenuates everything at a given frequency by the same factor, EMG and movement artifact alike. What the spectrum shows is therefore *filter × input*, and the filter can only be read off where the input is known.

**The low end does not decide**, because there the input is unknown.
- The spectrum is attenuated below its peak at 19 Hz: 2.6 dB down at 12 Hz, 3.7 dB at 10 Hz, 5.4 dB at 8 Hz.
- Going down, it falls by 6.0 dB per octave over 10–5 Hz and 11.2 dB per octave over 5–2.5 Hz.
- But the input there includes movement artifact from walking, whose size before the sensor is unknown. It can be far larger than the EMG at a few Hz.
- A weak filter (10 Hz mode) on a modest input and a stronger filter (20 Hz mode) on a large input would both give this curve.

**The high end is cleaner and points to 20–450 Hz.**
- Over 150–300 Hz the spectrum falls by 9.8 dB per octave. That is the gentle decline of surface EMG above its peak, which is typically about 12 dB per octave.
- Over 400–600 Hz it falls by 32.8 dB per octave, more than three times steeper.
- Above about 100 Hz there is essentially no movement artifact, so the input is EMG with a steady slope. A sudden steepening can therefore only come from the filter.
- It matches a hardware low-pass near 450 Hz:
  - Delsys specifies the EMG filters as Butterworth, 2-pole high-pass and 4-pole low-pass (80 dB/decade, i.e. 24 dB/octave). Sources: *Trigno Wireless System Users Guide*, PM-W01, 2010 (20 ± 5 Hz, 450 ± 50 Hz); *Trigno Quattro/Duo/Mini EMG Sensor User's Guide*, MAN-039-1-2, 2023 (20–450 Hz or 10–850 Hz).
  - EMG's own 9.8 plus 24 is about 34 dB/octave, against 32.8 measured.
  - A 4-pole low-pass fitted over 150–600 Hz, with a power-law EMG slope, puts the corner at 375 Hz (RMSE 0.27 dB). 450 Hz gives 0.97 dB; 850 Hz gives 2.66 dB, no better than no filter.
- But the published 2-pole high-pass at 20 Hz fits the low end poorly (5.2 dB RMSE, against 1.1 dB at 10 Hz). Neither published mode fits both ends, unless the signal entering the sensor carries strong 8–15 Hz power: movement artifact or soft-tissue vibration. See [delsys_bandwidth_check.md](delsys_bandwidth_check.md).
- In the 10–850 Hz mode the response would stay flat to about 850 Hz.
- All slopes are measured by `audit_c3d_acquisition`:
  - the high-end ones on the spectrum smoothed with a running median, so the 74 Hz lines do not bias them;
  - the low-end ones unsmoothed.

**Bottom line.** The recordings are more likely 20–450 Hz than 10–850 Hz, but not certainly, and possibly not identically for every participant. The analysis does not depend on it: HighBeta and Gamma (20–60 Hz) lie inside the passband of both modes, which is why the analysis starts at 20 Hz.

**The four muscles agree** on this low end, with one difference: GM sits about 3 dB lower than the others below 20 Hz. Between the two analysis bands, Gamma is within 0.5–0.8 dB of HighBeta for TAprox, TAdist and GM, and 2.4 dB below it for SOL (medians).

An earlier run over all 16 EMG channels (640 channel-spectra from 40 files) gave the same picture: a peak at 15–18 Hz, about 4 dB below it at 8 Hz.

*Correction (2026-10-26):* an earlier version of this section concluded "probably 10–850 Hz". It read the low end as decisive, and the high-end steepening as equally explainable by EMG having little power there.

Both readings were wrong:
- Low power does not bend a spectrum; on a log scale EMG declines at a roughly constant slope. The measured change from 10 to 33 dB per octave is a bend.
- The low end only shows filter × an unknown input.

The conclusion is reversed above.

Being an argument from a pooled spectrum, it also cannot show that every
participant was recorded in the same mode. That is the reason the coherence
analysis starts at 20 Hz (see "Why the analysis starts at 20 Hz" below).

**Auxiliary channel rate: 74 Hz.** This one is solid. The mean EMG spectrum
carries a comb of narrow lines at exact multiples of **74.22 Hz** — measured
at 4x, 5x, 6x, 7x, 8x, 9x, 10x, 12x and 13x (296, 371, 444, 519, 593, 666,
741, 889 and 963 Hz), spacings 73.7-74.2 Hz. The run restricted to the analysed muscles finds the same 74.22 Hz spacing, at 4x to 10x. That is the sensor streaming its
auxiliary channels at a lower rate than the EMG and leaking into the EMG
signal. 74 Hz is exactly the figure Delsys mode strings quote for skin check
and accelerometer, so the mode in use has a 74 Hz auxiliary stream.

All of those lines sit above 296 Hz, far outside the 20-60 Hz analysis band,
and they are 1.6-10.7 dB above the local baseline deep in the noise floor.
They do not affect the coherence results.

**Native sample rate: unknown, and do not quote one.** An earlier reading of
these files appeared to show content stopping at 963 Hz, which is exactly
half of 1926 Hz — a documented Delsys transmission rate — and that looked
like evidence of interpolation from 1926 Hz up to 2000 Hz. It is not. The
963 Hz feature is simply the **13th harmonic of the 74 Hz comb**. With that
explained away, nothing remains: the detected noise-floor onset moves by tens
of Hz with the sample and the threshold, and the whole region has a dynamic
range of about 1.4 dB. Nothing in these files records the native rate.

---

## Not known from the files

- Whether the Delsys "skin check" channel was enabled.
- Sensor firmware beyond the Vicon plugin version, and the sensor model
  (Trigno Avanti vs Trigno IM).
- The exact sensor mode string.

The definitive record is the Vicon Delsys plugin configuration on the
acquisition PC, which is not in this repository. If you can get it, that file
lists the mode in the form
`EMG raw (NNNN Hz), skin check (74 Hz), ACC Ng (74 Hz), +/-N mV, LO-HI Hz`,
and would settle the bandwidth and native rate directly. Ask for the
configuration as it was **at the time of recording** — a current export may
have been changed since.

---

## What this means for the analysis

**Use 2000 Hz.** That is the spacing of the stored samples and what
`C.general.fs_emg` is set to. No native rate is recoverable from these files,
and in any case it would only concern frequencies far above the 60 Hz ceiling
of this analysis.

### Why the analysis starts at 20 Hz

Since 2026-10 the primary analysis covers **20–60 Hz only**, in two bands:
HighBeta (20–30 Hz) and Gamma (31–60 Hz) (`C.analysis.band_set =
"highbeta_gamma"`). Before that it covered 8–60 Hz with Alpha (8–12), Beta
(13–30) and Gamma. Those sets can still be run for comparison
(`"beta_gamma"`, `"alpha_beta_gamma"`); their results are archived (see
"Earlier comparison with lower bands" below).

The direct evidence for movement artifact below 20 Hz is in
[delsys_bandwidth_check.md](delsys_bandwidth_check.md):
- the EMG shares 0.22–0.27 coherence with the accelerometer of the same sensor at 8–12 Hz (about 0.2 at 13–20 Hz), well above a cycle-shuffled surrogate (0.06–0.11), and the cycle QC does not reduce it;
- 8–12 Hz EMG–EMG coherence stays high while both muscles are silent.

The reason is that the low end of the spectrum rests on two things that
cannot be verified from the data:

1. **The sensor setting.** The Delsys high-pass is either 10 Hz or 20 Hz, and
   nothing in the files records which, let alone that it was the same for every
   participant. Above 20 Hz, either setting passes the signal.
2. **Cycle-locked artifact.** Below 20 Hz, walking EMG also carries movement
   artifact and stride harmonics that are shared between neighbouring sensors
   and locked to the gait cycle. This pipeline averages spectra over
   time-normalized cycles, which rewards exactly that kind of component, so
   it inflates coherence (see "The caveat at the low end" below).

The first point alone would not bias coherence, as the next sections show. A
high-pass reduces a band's power, not its coherence, as long as the band stays
above the noise floor, and 8 Hz does. The decision is a conservative one:
results that start at 20 Hz do not depend on either unverifiable point.

### Filters and the low end of the spectrum

Two filters act on the EMG before coherence is computed, and both have their
low corner below the analysed range:

- **On the sensor**, the Delsys mode's high-pass, either 10 Hz or 20 Hz (the
  data cannot settle which, see above).
- **In the pipeline**, stage b's band-pass, `C.b_preproc.bandpass = [8 450]`:
  a 4th-order Butterworth with its −3 dB point at exactly 8 Hz, applied with
  `filtfilt` (so twice) in `pp_preprocess_signal.m`. Its output is what stages
  c, d_b, f and g all work on.

**In short: they reduce low-frequency power, they do not bias coherence, and
neither needs to change.** The subsections below were written when Alpha was
still analysed; they explain why the earlier Alpha results were not an
artifact of the filters.

#### A filter fades a band out, it does not delete it

A filter corner is where the signal is reduced by about 30% in amplitude, not
a wall. Below the corner the signal shrinks gradually. Amplitude kept by the
pipeline's band-pass after `filtfilt`:

| Frequency | 4 Hz | 8 Hz | 10 Hz | 12 Hz | 15 Hz | 20 Hz |
|---|---|---|---|---|---|---|
| gain | −25.0 dB | −6.0 dB | −2.9 dB | −1.5 dB | −0.6 dB | −0.2 dB |
| amplitude kept | ~6% | ~50% | ~72% | ~84% | ~93% | ~98% |

The sensor filter did not delete 8 Hz either. The audit spectra are computed
on the raw `.c3d` signals — after the Delsys filter, before the pipeline's —
and there 8 Hz is only about 4–6 dB below the strongest frequencies, against a
numerical floor about 50 dB down. A deleted band would sit at that floor.

#### Why reducing a band does not change its coherence

Coherence measures how consistently the two signals move together at each
frequency, across cycles. It is in effect a correlation coefficient computed
frequency by frequency, and a correlation does not change when a variable is
scaled: multiply one variable by 0.5 and both its covariance with the other
and its own standard deviation halve, leaving the ratio as it was.

Formally, coherence is |Sxy|² / (Sxx·Syy). If the two channels pass through
filters H₁ and H₂, the cross-spectrum gains |H₁|²|H₂|² and the auto-spectra
gain |H₁|² and |H₂|², which cancel. This holds even if the two filters
differ, so small sensor-to-sensor differences in the hardware filter do not
matter either. A filter also shifts the phase, but by the same amount in every
cycle, which leaves the consistency of the relationship unchanged.

Checked on four real pairs from `CTL_01_Plat_03.c3d`, using `mscohere` (1 s
Hann windows, 50% overlap) on the raw signals and on the same signals passed
through the pipeline's band-pass. Mean coherence over each band:

| Pair | Alpha raw | Alpha band-passed | Beta raw | Beta band-passed |
|---|---|---|---|---|
| TAprox–TAdist right | 0.755 | 0.764 | 0.492 | 0.492 |
| TAprox–TAdist left | 0.107 | 0.104 | 0.369 | 0.369 |
| SOL–GM right | 0.217 | 0.220 | 0.217 | 0.216 |
| SOL–GM left | 0.306 | 0.313 | 0.244 | 0.244 |

Alpha moves by at most 0.01, in both directions; Beta does not move at all to
three decimals. The small Alpha differences come from strong sub-8 Hz content
in the raw signal leaking into the neighbouring bins, which the band-pass
removes — not from the attenuation itself.

#### Where it would break

The argument assumes the band stays well above noise added *after* the filter
(digitisation, the 74 Hz comb, resampling). Shrink a frequency into that noise
and coherence there becomes a correlation of noise, falling towards zero. That
is visible at 4 Hz, where the band-pass keeps only ~6% and coherence in the
check above fell from 0.38 to 0.25. Alpha is nowhere near this: after both
filters it sits about 55 dB above the numerical floor. This is also why the
unresolved 10 Hz vs 20 Hz question about the sensor filter does not matter for
the coherence results.

#### What the band-pass does still affect

- **Alpha power** (when Alpha was analysed). Anything computed on power —
  the `Alpha_LogPower` covariate, the POI power diagnostics — is reduced by up to 6 dB from the
  band-pass alone, plus whatever the sensor filter removed. Do not interpret
  absolute Alpha power. The power-covariate models are currently off
  (`run_power_control_models = false`, `continuous_age_include_power = false`),
  so no present result depends on it.
- **Leakage into Alpha.** Below 8 Hz the raw EMG carries strong movement
  artifact. The wavelet at 8 Hz also picks up energy from about 6–10 Hz, so
  without the high-pass that artifact would leak into the lowest Alpha bins.
  Being shared between neighbouring sensors and locked to the gait cycle, it
  would inflate coherence. The 8 Hz corner works against this.
- **Which data is analysed.** Burst detection (stage c) and the rule-based QC
  (stage d_b) run on the band-passed signal, so its settings decide which
  bursts and cycles survive into stage f.

#### Should the band-pass change?

No. Its corner is now 12 Hz below the analysed range (−0.2 dB at 20 Hz).
Changing it would change burst detection, and so which cycles are selected
(stages c–f), for no gain in the 20–60 Hz coherence.

### Signal available in each band

How much raw signal each band carries turns out to depend on how you average,
so the tool reports both. Typical values (dB relative to the strongest band),
from the audit run with the earlier 8–60 Hz bands:

| Band | median | mean |
|---|---|---|
| Alpha 8–12 Hz | −3.3 | −3.0 |
| Beta 13–30 Hz | 0 | 0 |
| Gamma 31–60 Hz | −1.0 | −6.8 |

The median describes a typical channel-trial. The mean is pulled around by a
minority of trials with extreme power, and the two diverge most in Gamma — so
Gamma's apparent weakness under a linear mean comes from a few outlying
trials, not from what a normal recording looks like.

**Do not rank the bands from this.** The ordering flips with the estimator,
and the curve mixes the sensor's high-pass with the EMG's own spectrum, which
a power spectrum cannot separate. An earlier draft of this document asserted
first that Alpha and then that Gamma was "the weakest band"; neither claim
was supportable.

### What the coherence results actually show

**The analysis since 2026-11-27: the co-active metric.** `AUC_norm` is now averaged only over the POI instants where both muscles are in a burst in at least half of the cycles. The reasons and checks are in `docs/crosstalk_controls.md`.

All numbers below are from after the 20 Hz edge fix (2026-11-28). Before it, the HighBeta masks dropped the 20 Hz bin, because the wavelet grid stores 20 Hz as 19.99999996 Hz. Gamma is unchanged; HighBeta `AUC_norm` rose by about 12 %.

Primary model, Holm across the 4 models (`h_coherence_stats_pair_phase_main_coactive/tables/CONTINUOUS_AGE_LME_TABLE.csv`):

| Pair | Band | Age | Condition | Age × condition |
|---|---|---|---|---|
| TAprox_TAdist | HighBeta | **0.0014** (decreases with age) | 1 | 0.58 |
| TAprox_TAdist | Gamma | **0.015** (decreases with age) | 0.058 | 1 |
| SOL_GM | HighBeta | 0.43 | 1 | 1 |
| SOL_GM | Gamma | 0.83 | 0.71 | 0.26 |

Sensitivity variants (`SENSITIVITY_CONTINUOUS_AGE.csv`):
- **TA HighBeta age** holds in every variant (Holm p ≤ 0.010).
- **TA Gamma age** holds with log(age) (0.018) and Fisher z (0.012), but is borderline with quadratic age (0.060), raw + log cycles (0.052) and cycle-bias correction (0.062).
- **TA Gamma condition** is 0.03–0.13 across variants.

The SPM along the cycle (cc5) places the TA age effect in early swing (67–76 % of the cycle).

The rest of this section describes the whole-POI metric used until 2026-11-27 (`C.analysis.coherence_metric = "poi"`), now a sensitivity analysis.

Mean `AUC_norm` per participant, `T_subject_after_leg_average.csv`, 20–60 Hz
analysis:

| Pair | HighBeta 20–30 Hz | Gamma 31–60 Hz |
|---|---|---|
| SOL_GM | 0.146 | 0.172 |
| TAprox_TAdist | 0.202 | 0.208 |

Primary model, `AUC_norm ~ AgeYears_z * condition + (1|subject)`, with
effects coding, REML and Satterthwaite DF. p-values are Holm-adjusted across
the 4 models (`CONTINUOUS_AGE_LME_TABLE.csv`):

| Pair | Band | Age | Condition | Age × condition |
|---|---|---|---|---|
| TAprox_TAdist | HighBeta | **0.0008** (decreases with age) | 1 | 0.63 |
| TAprox_TAdist | Gamma | **0.029** (decreases with age) | **0.0006** | 0.63 |
| SOL_GM | HighBeta | **0.029** (increases with age) | 1 | 0.63 |
| SOL_GM | Gamma | 0.91 | 0.41 | 0.63 |

`SENSITIVITY_CONTINUOUS_AGE.csv` refits each model with quadratic age,
log(age) instead of age, Fisher-z coherence, raw coherence plus log(number
of cycles), and cycle-bias-corrected coherence. Quadratic age and log(age)
test the straight-line assumption in two ways: the quadratic lets the age
effect bend once (one extra parameter); log(age) has the typical
developmental shape, fast change in childhood that levels off (no extra
parameter).

- **TAprox_TAdist HighBeta age** holds in every variant (Holm p ≤ 0.011). Its
  residuals are not normal (Lilliefors p = 0.001), but the Fisher-z variant,
  which addresses that, gives the same result.
- **TAprox_TAdist Gamma condition** holds in every variant (Holm p ≤ 0.002).
  The Gamma age effect is borderline in two variants (raw + log cycles 0.06,
  cycle-bias-corrected 0.07).
- **SOL_GM HighBeta age** holds with log(age) (Holm p = 0.025) but not with
  a quadratic age term (p = 0.08). It depends on how the age curve is
  modelled; report it with that caveat.

#### How these differ from the earlier results

The earlier version of this section reported, for 8–60 Hz with reference
coding, ML fits and no multiple-comparison correction:

| Pair | Effect | Alpha | Beta 13–30 | Gamma |
|---|---|---|---|---|
| SOL_GM | age | 0.0012 | 0.00025 | 0.18 |
| TAprox_TAdist | age | 0.13 | 0.32 | 0.0021 |
| TAprox_TAdist | condition | 0.043 | 0.15 | 0.00016 |

Three things were wrong or have changed:

- **The "age" p-values were the slope on flat ground only.** Under MATLAB's
  default reference coding, with an age × condition interaction in the model,
  the age row tests the age slope in the reference condition (Flat). The
  current table tests the age slope averaged over the three conditions.
- **No correction for testing 6 models.** With Holm, the TAprox_TAdist Alpha
  condition effect (0.043) would not have survived. The earlier claim that it
  showed Alpha "carries some of the strongest effects" was wrong.
- **The bands changed.** The SOL_GM Alpha age effect is no longer analysed.
  TAprox_TAdist shows an age effect at 20–30 Hz that was not visible over
  13–30 Hz.

These were all corrected in the same round, together with the per-trial
wavelet transform (stage g), so the table above is not a one-change-at-a-time
comparison. The transform change on its own barely moves Beta and Gamma; see
`Tools/audit_wavelet_transform_scope`.

### Earlier comparison with lower bands (archived)

On 2026-10-25 the pipeline was also run with the other band sets
(`C.analysis.band_set`). They are no longer part of the analysis: their
outputs are archived in `attic/ResultsArchive/_archive_alpha_beta_sets_2026-10/`
and `mat_data/_archive_alpha_beta_sets_2026-10/`, and the numbers below are
kept as a record. Holm-adjusted p-values; the Holm family
is the pair × band models of that set (4, 4 and 6 models), so the same raw
p-value is adjusted differently in each set.

| Pair | Band | `highbeta_gamma` age / condition | `beta_gamma` age / condition | `alpha_beta_gamma` age / condition |
|---|---|---|---|---|
| TAprox_TAdist | Alpha 8–12 | — | — | 1 / 0.68 |
| TAprox_TAdist | Beta 13–30 | — | **0.029** / 0.41 | **0.036** / 0.68 |
| TAprox_TAdist | HighBeta 20–30 | **0.0005** / 1 | — | — |
| TAprox_TAdist | Gamma | **0.028** / **0.0006** | **0.029** / **0.0006** | **0.036** / **0.0009** |
| SOL_GM | Alpha 8–12 | — | — | **0.019** / 0.98 |
| SOL_GM | Beta 13–30 | — | **0.029** / 0.41 | **0.036** / 0.79 |
| SOL_GM | HighBeta 20–30 | **0.028** / 1 | — | — |
| SOL_GM | Gamma | 0.91 / 0.41 | 0.91 / 0.41 | 1 / 0.68 |

No age × condition interaction in any set (Holm p ≥ 0.55).

The `highbeta_gamma` HighBeta values in this table predate the 20 Hz edge fix of 2026-11-28; they are now 0.0008 / 1 (TA) and 0.029 / 1 (SOL_GM) with the whole-POI metric. The other columns were not rerun.

What the comparison shows:

- **TAprox_TAdist, age.** The decrease with age is clearest at 20–30 Hz
  (p = 0.0005, robust in every sensitivity variant). Over 13–30 Hz it is
  weaker (0.029–0.036): it holds with log(age) (0.038–0.051) but not with
  quadratic age, raw coherence with log(cycles), or cycle-bias correction.
- **TAprox_TAdist Gamma** (age and condition) is the same in all sets.
- **SOL_GM, age.** The increase with age appears in Beta 13–30, HighBeta
  20–30 and Alpha 8–12 (Holm 0.019–0.036). All three hold with log(age)
  (0.012–0.051) and all three fail with quadratic age (0.067–0.22), so they
  depend on how the age curve is modelled.
- **Alpha** shows no TAprox_TAdist effect. The earlier TAprox Alpha
  condition effect (uncorrected p = 0.043) is gone (Holm 0.68).

Gamma is not exactly identical across sets. Its cycle masks and equalized
cycles are, but which rejected cycles may serve as wavelet context
(`trial_run_safe`) is judged with the set's widest contamination boundary,
which depends on the lowest band. Gamma AUC_norm differs by at most 0.004
across sets, and its model p-values by at most 0.003.

### The caveat at the low end

During walking, low-frequency content (roughly below 20 Hz) is not purely
neural: it also contains movement artifact (footstrike transients, cable and
skin motion) and high-order stride harmonics. Anything of that sort which is
**shared between the two sensors on a limb, and locked to the gait cycle,
inflates coherence** rather than suppressing it, because this pipeline
interpolates each cycle to a common length and averages spectra across cycles,
which is exactly the operation that rewards cycle-locked components.

So the risk at the low end is **false positives, not false negatives**. It is
one of the two reasons the analysis now starts at 20 Hz.

The pipeline can test this: `C.g_coherence.params.surrogate_delta` shuffles
the cycle order of one signal and subtracts the 95th percentile of the
resulting null, which removes cycle-locked common modulation. It is currently
`enable = false`. Running it would show how much of the remaining HighBeta and
Gamma coherence survives once that commonality is removed.
