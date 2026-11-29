# Delsys bandwidth check: which mode, and is 8–20 Hz usable?

A read-only check of the data, 2026-10-26: it changes no pipeline output. It is the basis for analysing ≥ 20 Hz only (HighBeta and Gamma).

- **Scripts:** `Tools/delsys_bandwidth_check/`. Run them all with `run_delsys_bandwidth_check.m` from the repository root (about 30 min).
- **Outputs:** `Results/checks/acquisition_audit/delsys_bandwidth_check/`.
- **Muscles:** TAprox, TAdist, SOL, GM, both legs. Channels are found with stage a's mapping (`Metadata/Association.m`).

## 1. Already done vs done now

| Item | Before this check | Now |
|---|---|---|
| Rates, devices, Nexus versions, input range | `Tools/audit_c3d_acquisition.m`, 240 files (`docs/acquisition.md`) | unchanged |
| Pooled raw spectrum, 74 Hz comb, roll-off slopes | same tool: 1,850 channel-spectra; slopes 9.8 → 32.8 dB/oct near 450 Hz | unchanged |
| 1.1 Every C3D parameter, keyword search | partial (ANALOG, MANUFACTURER) | **done**: all 67 parameters of all 2,379 files (`S1_*.csv`) |
| 1.2 Nexus/Delsys sidecar files | not checked | **done**: none exist locally |
| 2 Configuration consistency per participant | per file only | **done**: `S2_*.csv` |
| 3 Quiet-segment spectra, high-pass fits | no | **done**: `S3_*` |
| 4.1 EMG vs accelerometer of the same sensor | no | **done**: `S4_EMG_ACC*` |
| 4.2 Burst vs quiet power | no | **done**: `S3_BURST_QUIET_RATIO.csv` |
| 4.3 Where in the cycle the 8–20 Hz coherence sits | no | **done**: `S4_CYCLE_PROFILES*` |
| 4.4 Before vs after QC | no | **done** for EMG–accelerometer; EMG–EMG coherence exists post-QC only |

**Corrections to the brief**
- **No static trials.** All 2,379 trials are walking trials; there are no rest, static or MVC recordings. "Quiet" therefore means at least 100 ms away from any detected burst of that muscle (stage c bursts, before QC).
- **The native rate is unknown.** The repo found no evidence of a 1926 Hz native rate: the 963 Hz feature is the 13th harmonic of the 74 Hz auxiliary-channel comb. 1926 Hz should not be quoted as the native rate.

## 2. Explicit bandwidth or mode string: none found

**C3D files.** The search covered 67 parameters in 9 groups, all 2,379 files: 5,387 distinct (parameter, value) pairs.
- No hit for "850", "Hz", "bandwidth", "filter", "Avanti" or "Trigno".
- The "450" hits are an AMTI force-plate serial number (464508) and frame counts.
- The "mode" hits are "MODELED_MARKERS".
- The EMG channel descriptions read `Delsys EMG 2.2.0::Sensor N [1,1]`: the Vicon plugin version and the sensor index, nothing else.

**Sidecar files.** None anywhere under the data root. There are no `.enf`, `.system`, `.x1d`, `.x2d`, `.xcp`, `.mp`, `.vsk`, `.eclipse`, `.xml` or `.ini` files; the data folders hold only `.c3d` (plus `.png`, `.m` and `.csv` from analyses).

**The sensor model, mode and bandwidth are not recorded in anything available.** Only the original Nexus session folders, or the lab's Delsys software settings, could settle it.

## 3. Configuration consistency (all 80 participants)

**The EMG chain is identical in every file:**
- 2000 Hz;
- the same 16 labels (`Sensor N.EMGN`);
- plugin `Delsys EMG 2.2.0`;
- gain 1, scale 1, offset 0, units V.

**The three signatures differ only outside it:**
- **Nexus 2.8.1:** CTL_08 (all 30 trials), CTL_30 and CTL_32 (29 of 30 trials each; one trial each on 2.14.0).
- **242 instead of 224 analog channels:** force plates, in CTL_57–62, 69–76 and 81.

## 4. Filter shape

### What Delsys publishes

Both sources state the same filter design: Butterworth, **2 poles for the high-pass, 4 poles for the low-pass**.

| Source | Modes | Filter |
|---|---|---|
| *Trigno Wireless System Users Guide*, October 2010 edition, PM-W01 (MAN-012-2-0): first-generation Trigno sensor | 20–450 Hz only | 20 ± 5 Hz, > 40 dB/decade; 450 ± 50 Hz, > 80 dB/decade; "maximally flat Butterworth" |
| *Trigno Quattro, Duo, Mini EMG Sensor User's Guide*, MAN-039-1-2, 2023: current sensors | 20–450 Hz **or** 10–850 Hz, input range 11 or 22 mV | "Butterworth … 2 pole high pass corner, 4 pole low pass corner" |

Our files carry the "Delsys IM EMG" and "IM AUX" (gyroscope, magnetometer) plugins, i.e. Trigno IM-generation sensors. No guide for that exact sensor was found. Its EMG input range of ±11 mV is one of the two settings above.

### Generic fits

Method:
- Raw EMG, before any pipeline filter.
- Morlet wavelet power (wave number 7, as in the analysis), inside the cone of influence, per participant × condition × leg × muscle: 1,791 channels.
- Each spectrum is expressed in dB relative to its own 30–60 Hz mean; the median is taken across channels.
- Butterworth high-pass models (order 1, 2, 4; corner 5–25 Hz), assuming a **flat input**, are fitted over 2–40 Hz.

| Spectrum | Best fit | RMSE | Next best |
|---|---|---|---|
| All samples | 2nd order, **8.5 Hz** | 0.53 dB | 1st order 14.3 Hz (1.69 dB); 4th order 5.5 Hz (1.69 dB) |
| Quiet samples | at the 5 Hz grid edge (no high-pass shape) | 1.72 dB | — |

Attenuation relative to the fitted passband (all samples), in dB:

| Hz | observed | best fit | 10 Hz, 2nd order | 20 Hz, 2nd order |
|---|---|---|---|---|
| 8 | −3.7 | −3.6 | −5.4 | **−16.0** |
| 10 | −2.0 | −1.8 | −3.0 | −12.3 |
| 13 | −0.5 | −0.7 | −1.3 | −8.2 |
| 15 | +0.1 | −0.4 | −0.8 | −6.2 |
| 20 | +0.7 | −0.1 | −0.3 | −3.0 |

The quiet-sample spectrum, with no muscle activity, **peaks at about 10 Hz** and falls below it. Figures: `S3_FILTER_SHAPE.png` (log frequency axis) and `S3_FILTER_SHAPE_LINEAR.png` (linear frequency axis, in dB and in linear power; drawn by `s3b_linear_figure`).

**Reading**
- If the signal entering the sensor were flat or falling with frequency, the low end would indicate a corner near 8–10 Hz, i.e. the 10–850 Hz mode.
- A 20 Hz, 2nd-order filter fits only if the signal entering the sensor carried about 12 dB more power at 8 Hz than at 30–60 Hz.
- With a 20 Hz filter, a quiet-period peak at 10 Hz would need an input with a strong component of its own at about 10–15 Hz (soft-tissue vibration is one candidate).
- This conflicts with the high end of the spectrum, whose 33 dB/octave fall near 450 Hz points to the 20–450 Hz mode (`docs/acquisition.md`).

### Fits of the published Delsys filters

**High-pass, 2-pole Butterworth.** Passband level free, input assumed flat, 2–40 Hz, error (RMSE) in dB:

| Model | all samples | quiet samples |
|---|---|---|
| 10 Hz (10–850 mode) | **1.10** | 4.14 |
| 15 Hz (lower tolerance of the 20 Hz corner) | 3.45 | 6.55 |
| 20 Hz (20–450 mode) | 5.20 | 8.30 |
| best free corner (8.5 Hz) | 0.53 | 1.72 |

Per muscle, the ordering is the same (`S3_FIT_RESULTS.csv`).

**Low-pass, 4-pole Butterworth** (`Tools/audit_c3d_acquisition.m`):
- Fitted to the median raw spectrum over 150–600 Hz, with the EMG's own decline modelled as a power law. The fit stops at 600 Hz because the numerical floor takes over above it.
- Best corner: **375 Hz**, RMSE 0.27 dB.
- At 450 Hz (20–450 mode): 0.97 dB.
- At 850 Hz (10–850 mode): 2.66 dB, no better than no filter at all (2.70 dB).

**With the published filters, neither mode fits both ends:**
- The **high end** requires a low-pass near 375–450 Hz, i.e. the **20–450 Hz mode**. An 850 Hz low-pass cannot produce the observed steepening.
- The **low end** matches the **10 Hz** high-pass, unless the signal entering the sensor carries much more power at 8–15 Hz than at 30–60 Hz.

**The consistent single-mode reading** is 20–450 Hz with a strong low-frequency input (movement artifact or soft-tissue vibration). The EMG–accelerometer coherence in section 5 supports the presence of such an input.

**The alternative** is a mix of modes across participants, which a pooled median would blend. It has not been tested here; it would need the two corners fitted per participant.
- **The two ends disagree, and the mode cannot be determined from the signals.**

## 5. Is the 8–20 Hz power EMG or movement artifact?

### 5a. EMG vs the accelerometer of the same sensor

Method:
- Coherence across gait cycles, computed like stage g: wavelet, 1,000-point cycles, |Sxy|²/(Sxx Syy).
- One estimate per participant × condition × leg × muscle × axis, about 21 cycles each (noise floor ≈ 0.05).
- The surrogate pairs EMG cycle k with accelerometer cycle k−1.
- Values below are medians.

| Muscle | 8–12 Hz | 13–20 Hz | 20–30 Hz | 31–60 Hz | surrogate 8–12 / 13–20 / 31–60 |
|---|---|---|---|---|---|
| TAprox | 0.27 | 0.19 | 0.12 | 0.07 | 0.11 / 0.06 / 0.05 |
| TAdist | 0.24 | 0.20 | 0.14 | 0.08 | 0.10 / 0.07 / 0.05 |
| SOL | 0.23 | 0.22 | 0.17 | 0.11 | 0.10 / 0.07 / 0.05 |
| GM | 0.22 | 0.18 | 0.12 | 0.08 | 0.09 / 0.06 / 0.05 |

**Findings**
- The EMG shares a large part of its 8–20 Hz content with the sensor's own acceleration, well above the surrogate and the floor.
- That shared part falls steadily with frequency and is close to the floor by 31–60 Hz.
- **QC does not remove it.** On the participant × condition sets that have enough kept cycles (median 16–18), the values are almost the same after QC. For example, TAprox 8–12 Hz is 0.25 before and 0.26 after; GM is 0.17 and 0.20.

**Caveat.** EMG–accelerometer coherence measures mechanical coupling. It does not tell movement artifact (sensor and skin motion) from the muscle's own mechanical vibration (mechanomyogram). The steep increase towards low frequencies is what artifact produces; mechanomyogram is broader-band.

### 5b. Power during bursts vs quiet stretches

Median over channels, burst minus quiet, in dB:

| | 8–20 Hz | 30–60 Hz |
|---|---|---|
| TAprox | +8.9 | +13.1 |
| TAdist | +10.5 | +15.3 |
| SOL | +9.3 | +13.8 |
| GM | +7.5 | +15.7 |

- 8–20 Hz power does rise with muscle activity, so part of it is EMG.
- But it rises 5–8 dB less than 30–60 Hz, so a larger share of 8–20 Hz power is present when the muscle is silent.
- The wavelet smears over about ±140 ms at 8 Hz, which blurs the burst/quiet split.

### 5c. Where in the gait cycle the EMG–EMG coherence sits

Source: the stage g results of the `alpha_beta_gamma` comparison set (post-QC, `Coherence_equalized` with 10 cycles, noise floor ≈ 0.1). They are archived in `mat_data/_archive_alpha_beta_sets_2026-10/`, which `s4_artifact` reads. See `S4_CYCLE_PROFILES.png`.

**TAprox–TAdist**
- **13–20 and 20–30 Hz:** above the floor only during the TA bursts (early stance, about 10–15%; swing, peak at 67%). The 13–20 Hz profile correlates with co-activation, r = 0.58.
- **8–12 Hz:** highest overall. It peaks with the swing burst (0.30 at about 74%), but stays at 0.22–0.25 during mid-stance (20–45%), when both TA muscles are silent (r with co-activation = 0.13).

**SOL–GM**
- No band follows the stance burst (35–55%): all are near the floor there.
- 8–12 Hz and 31–60 Hz rise in swing (70–90%), when both muscles are silent.

**Heel strike:** coherence is not raised near it in any band (r with heel-strike proximity −0.13 to −0.67).

**Before QC:** not computed for EMG–EMG coherence; that would need rerunning stage g.

## 6. Conclusion: are alpha (8–12) and low beta (13–20) defensible?

**Alpha (8–12 Hz) is not defensible as EMG–EMG (neural) coherence in these data.**
- The sensor's high-pass most likely sits above it: the 20–450 Hz mode, a 2-pole filter at 20 ± 5 Hz, i.e. about 12–16 dB down at 8–10 Hz. That is the only published mode consistent with the low-pass found near 375–450 Hz.
- The EMG shares 0.22–0.27 coherence with the sensor's own accelerometer at 8–12 Hz, and QC does not reduce it.
- 8–12 Hz EMG–EMG coherence persists when both muscles are silent: TA mid-stance, SOL–GM swing.

**Low beta (13–20 Hz) is weaker but still contaminated.**
- For the TA pair it follows the muscle bursts, which suggests a real EMG contribution.
- But the EMG still shares about 0.2 coherence with the accelerometer (against 0.06 for the surrogate).
- Under the 20–450 mode it sits 3–8 dB down the 2-pole filter slope.
- For SOL–GM it does not follow the bursts.

**Recommendation:** keep ≥ 20 Hz as the primary analysis. Report 13–20 Hz, if at all, as an exploratory TA result with these caveats, and do not interpret 8–12 Hz.

**Side observation:** SOL–GM coherence in every band, including 20–60 Hz, does not peak during the SOL/GM stance burst. It is worth keeping in mind when interpreting the SOL–GM HighBeta age effect.
