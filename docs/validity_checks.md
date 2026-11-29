# Validity checks before the Results (2026-10-27)

Read-only checks of the current `highbeta_gamma` results: cross-talk, phase cancellation in the pooled coherence, and whether coherence is computed while the muscles are active. The pipeline and the results were not changed.

- **Scripts:** `Tools/validity_checks/` (`vc1_crosstalk`, `vc1b_crosstalk_unchecked`, `vc2_phase`, `vc3a_activity`, `vc3b_emg_acc`, `vc3c_acc_bandwidth`; figure style `vc_style`). Run each from the repo root with `matlab -batch "run('Tools/validity_checks/<name>.m')"`; `vc3b` needs `vc3a`'s output. About 45 min in all, most of it `vc3b` reading the C3D files.
- **Outputs:** `Results/checks/validity_checks/vc1_crosstalk/`, `vc2_phase/`, `vc3_activity/`.
- **Rerun 2026-11-28** after the 20 Hz edge fix (`freq_in_band`; HighBeta now includes its 20 Hz bin). Only HighBeta values moved (§2.1 phases, §3.1 table), by at most a few thousandths in §3.1; Gamma and every conclusion are unchanged. The values before the fix are in `attic/ResultsArchive/_archive_before_20hz_edge_fix_2026-11/validity_checks/`.
- **Inputs:** stage f, g and h outputs as they are now (f 2026-10-25 02:03–02:09, g 08:40–08:45, h 2026-10-26), stage c burst masks, the C3D files.

Age groups: JE = young children (JeunesEnfants), E = children, Ado = adolescents, A = adults.

## What threatens the current results

Ordered by how much they could change the interpretation.

1. **The shared signal has a zero-lag, inverted-polarity signature (both pairs).**
   - Cross-spectrum phase is about ±180° and flat across 20–60 Hz in most participants (§2.1).
   - Raw zero-lag correlation is negative in most legs (§1.3, §3.4), and the same holds in the raw C3D recordings (§3.4).
   - Zero lag with fixed polarity is the signature of one waveform reaching both electrodes, i.e. volume conduction / cross-talk, or the same motor units seen on both sides of the TA innervation zone.
   - A common synaptic drive to separate motor-unit pools would not produce a frequency-flat phase that agrees across participants.
   - This does not falsify the coherence results. But it bears on what they can be said to measure, and it should be settled before the Discussion.
2. **Coherence does not follow muscle activity (§3).**
   - **TA:** in E, Ado and A, Gamma coherence peaks in mid-stance (25–55%), when the TA is silent and the triceps surae is active.
   - **SOL–GM:** coherence peaks in swing, when both muscles are silent and the TA is active.
   - **Inside the POI** coherence is about the same at co-active and not co-active points, and 19–32% of the POI has neither muscle in a burst.
   - The stats metric (AUC over the POI) therefore includes coherence from inactive periods that is as large as the coherence from active ones.
3. **The young-children TA effect is the most exposed (§1.4, §2.2).** The TA age effects rest mostly on this group.
   - Within JE, TA coherence correlates with the cross-talk metrics: Spearman ρ = 0.62 (Gamma vs broadband rectified coherence), 0.66 (vs rectified zero-lag correlation). The other groups have ρ = 0.05–0.51.
   - 9 of 48 JE legs have a narrow cumulant spike that passes the shape rule. They were kept only because coherence and correlation stayed below the thresholds.
   - Both participants excluded for cross-talk are JE.
   - JE also has the most consistent ~180° phase.
   - Taken together, cross-talk (or electrode proximity on small legs) is a credible alternative explanation for part of the JE effect.
4. **Pooled coherence magnifies the age differences through phase consistency (§2.2).**
   - In TA Gamma, pooled coherence is 2–7× higher in JE than in the other groups. Individual coherence above the 1/N floor is only 1.2–2.4× higher.
   - The phase-consistency index is 0.56–0.72 in JE against 0.05–0.48 elsewhere.
   - The pooled magnitudes should not be presented as coupling strength. The mixed models are not affected: their metric is computed per leg and is phase-insensitive.
5. **Minor (do not change results).**
   - One analysed TA pair signal was never cross-talk checked. It passes when checked (§1.2).
   - Two configured thresholds are unused (§1.1).
   - The cross-talk check sees only rectified signals, so it is blind to the polarity in point 1.
   - The pooled step uses the FULL dataset's cycles, while the Gamma statistics use the GAMMA dataset's.

## 1. Cross-talk

### 1.1 Criteria, thresholds, code

Code: `Functions/f_final_data_qc/f_final_data_qc_helpers/apply_crosstalk_qc_to_final_signals.m`, called in stage f. Settings: `C.f_final_signals.crosstalk` (`config/config_emg.m`, about line 1000).

| | |
|---|---|
| Pairs | `TAprox_TAdist` only |
| Signals | the pair's final concatenated signals, overall cycle mask (all kept cycles, whole cycle, not only the POI), **rectified** and mean-removed |
| Cumulant density | inverse FFT of the Welch cross-spectrum (1 s Hamming, 50% overlap, nfft 2 s), normalised by √(var·var), ±300 ms |
| Central spike | cumulant minus its 25 ms moving median. The largest \|residual\| within ±5 ms; FWHM width; prominence = peak − median \|residual\| at 5–10 ms |
| **Narrow central spike** | prominence ≥ 5·10⁻⁵ **and** width ≤ 5 ms (`central_spike.max_width_ms`) **and** \|lag\| ≤ 5 ms (`thresholds.peak_abs_lag_ms`) |
| **High coherence** | mean `mscohere` of the rectified signals, 10–80 Hz, ≥ 0.30 |
| **High similarity** | \|zero-lag correlation\| ≥ 0.70, rectified or raw |
| **Excluded if** | narrow central spike **and** (high coherence **or** high similarity) |
| Effect | `included_after_crosstalk = false` for the pair and every band. Stage g skips such pairs (`g_compute_pair_coherence.m` line 27) |

- **Unused settings:** `thresholds.peak_width_ms = 4.0`, `thresholds.max_abs_cumulant_around_zero = 0.75` and the per-band `mean_coh_*` thresholds are never read. The width rule that applies is 5 ms, as the README says.
- **±1 ms:** the "0 ± 1 ms" window (`zero_lag_window_ms = 1`) is only used for a reported value (`max_abs_cumulant_around_zero`), not for the decision.

### 1.2 Excluded pair signals; applied to the current dataset

Seven TA pair signals were excluded, all young children:

| Participant | Surface, leg | Spike lag / width (ms) | Broadband coh. | Rect. r | Raw r |
|---|---|---|---|---|---|
| CTL_37 | Flat L, Medium L, High L | −0.5 / 4.5–5 | 0.32–0.35 | 0.62–0.64 | −0.57 |
| CTL_37 | Flat R, Medium R, High R | −3 to −3.5 / 3.5–4 | 0.40–0.49 | 0.47–0.48 | −0.14 to −0.23 |
| CTL_70 | Flat R | −0.5 / 4.5 | 0.31 | 0.59 | −0.50 |

CTL_37's SOL–GM signals are not checked (TA only) and stay in.

**Applied to the current dataset: yes.**
- `CROSSTALK_QC_TABLE.xlsx` was written by the `highbeta_gamma` stage f run (2026-10-25 02:03), just before `FINAL_PAIRED_SIGNALS.mat` (02:09). Stage g read that file (08:40–08:45), and stage h read stage g (2026-10-26).
- None of the 7 excluded signals is in the stage h table.

**One gap.**
- The check runs only on pair signals included under the overall mask. **CTL_58 Medium left** (child) has 9 cycles overall but ≥ 10 under the Gamma mask. It is therefore in the Gamma statistics without having been checked.
- `vc1b` ran stage f's own function on its Gamma signals: not suspicious (no valid spike, broadband coherence 0.15, raw r ≈ 0).
- The other 275 analysed TA pair signals were all checked.

### 1.3 Central-peak width and height per age group (analysed TA legs)

Medians [IQR] over the 275 analysed TA pair signals (`CENTRAL_SPIKE_BY_AGE_GROUP.csv`):

| | JE (48) | E (82) | Ado (73) | A (72) |
|---|---|---|---|---|
| Spike width (ms) | 4.25 [3.5–5.25] | 6.5 [5–8] | 6.5 [5.5–8.5] | 6.5 [5.5–7.75] |
| Spike prominence (×10⁻⁵) | 3.2 [1.9–4.6] | 2.8 [1.8–3.8] | 3.3 [2.4–4.2] | 2.7 [1.8–3.8] |
| \|Spike lag\| (ms) | 1.75 [1–3.5] | 2.5 [1–3.5] | 2 [1–3] | 2.5 [1.5–3] |
| Broadband rectified coherence | 0.110 | 0.109 | 0.133 | 0.104 |
| Rectified zero-lag r | 0.42 | 0.41 | 0.43 | 0.40 |
| Raw zero-lag r | −0.08 | −0.09 | −0.06 | −0.07 |
| Legs with spike passing the shape rule | **9** | 2 | 5 | 0 |
| … of which \|lag\| ≤ 1 ms | 3 | 0 | 2 | 0 |

- **No analysed leg is near the exclusion:** the largest broadband coherence is 0.28 (threshold 0.30), the largest \|rectified r\| 0.60 (0.70), the largest \|raw r\| 0.50 (0.70).
- **The central spike is narrower in JE** (median 4.25 ms against 6.5 ms) and passes the shape rule more often (9 of 48).
- **Raw zero-lag r is negative in 65–77% of the analysed legs.** The rectified-signal rule cannot see this sign.

### 1.4 Do the near-threshold legs carry the TA coherence?

`SPIKE_LEGS_VS_COHERENCE.csv`, `VC1_CROSSTALK.png`:

| | Gamma AUC, spike legs | Gamma AUC, other legs | ρ(Gamma, broadband coh.) | ρ(Gamma, rect. r) |
|---|---|---|---|---|
| JE | 0.306 (9) | 0.249 (39) | **0.62** | **0.66** |
| E | 0.357 (2) | 0.196 | 0.23 | 0.28 |
| Ado | 0.344 (5) | 0.204 | 0.51 | 0.05 |
| A | — | 0.187 | 0.34 | 0.32 |

- **Without the spike legs, JE is still the highest group** (0.249 against 0.187–0.204), so the JE effect does not rest on those 9 legs alone.
- **But within JE, coherence tracks the cross-talk metrics** more closely than in any other group.
- **This is consistent with a contribution from cross-talk that stays below the thresholds.** Shorter legs put the two TA sensors closer together.

![](../Results/checks/validity_checks/vc1_crosstalk/VC1_CROSSTALK.png)

## 2. Phase cancellation in the pooled coherence

### 2.1 Phase spectra per participant

The pooled estimate is |Σᵢ Sxyᵢ|² / (ΣSxxᵢ · ΣSyyᵢ). Each Sxyᵢ is a participant's POI cross-spectrum: averaged over the POI time points, then over the two legs as complex numbers. Phase can cancel at three levels:
- over time within the POI;
- between the two legs;
- between participants.

`PHASE_SPECTRA_<pair>.png` shows each participant's phase of Sxy over 20–60 Hz, with the phase of the pooled sum in black. Signal 1 is TAprox or SOL, and phase > 0 means signal 1 leads.

![](../Results/checks/validity_checks/vc2_phase/PHASE_SPECTRA_TAprox_TAdist.png)

**Observations** (`PARTICIPANT_BAND_PHASE.csv`):
- **Phase is flat across frequency.** It hardly changes over 20–60 Hz, so there is no measurable delay: a 1 ms lag would turn the phase by 14° over 40 Hz.
- **It clusters near ±180°.** The group's circular mean phase lies within 50° of 180° in 45 of the 48 pair × surface × group × band cells (within 30° in 36). The three exceptions:
  - TA HighBeta, E on Medium (95°);
  - TA Gamma, Ado on High (127°);
  - SOL–GM HighBeta, JE on High (−44°).
- **The clustering is tightest in JE TA Gamma:** resultant R = 0.74–0.86 and median \|phase\| 146–159°. In the other groups R = 0.30–0.65 for TA Gamma.
- **Legs agree within a participant:** the leg phase consistency |S_L + S_R| / (|S_L| + |S_R|) is 0.52–0.96. Little is lost by averaging legs as complex spectra.

### 2.2 Pooled vs mean individual coherence

`PHASE_DECOMPOSITION.csv` has every group × surface × band. Columns:

| Column | Meaning |
|---|---|
| **stats** | the statistics' metric (POI `AUC_norm`, band dataset), mean over participants; floor 1/N = 0.1 |
| **stats − 0.1** | the same on the FULL dataset, minus the 1/N floor |
| **pooled** | as reported in `docs/pooled_coherence.md` |
| **random** | expected pooled value if each participant kept its \|Sxy\| but had a random phase |
| **aligned** | (Σ\|Sxy\|)² / (ΣSxx·ΣSyy), no cancellation between participants |
| **PCI** | (pooled − random) / (aligned − random): 0 = no phase consistency beyond chance, 1 = identical phase |

**TAprox–TAdist Gamma**

| Surface | Group | n | stats | stats − 0.1 | pooled | random | aligned | PCI |
|---|---|---|---|---|---|---|---|---|
| Flat | JE | 9 | 0.262 | 0.161 | **0.103** | 0.018 | 0.140 | **0.69** |
| | E | 19 | 0.202 | 0.102 | 0.025 | 0.005 | 0.072 | 0.30 |
| | Ado | 14 | 0.201 | 0.101 | 0.015 | 0.007 | 0.062 | 0.15 |
| | A | 19 | 0.168 | 0.067 | 0.027 | 0.004 | 0.054 | 0.47 |
| Medium | JE | 10 | 0.234 | 0.134 | **0.089** | 0.016 | 0.119 | **0.72** |
| | E | 18 | 0.204 | 0.105 | 0.025 | 0.006 | 0.080 | 0.26 |
| | Ado | 14 | 0.211 | 0.111 | 0.039 | 0.009 | 0.096 | 0.34 |
| | A | 16 | 0.175 | 0.077 | 0.020 | 0.005 | 0.061 | 0.27 |
| High | JE | 9 | 0.283 | 0.181 | **0.080** | 0.018 | 0.128 | **0.56** |
| | E | 16 | 0.209 | 0.109 | 0.036 | 0.006 | 0.070 | 0.48 |
| | Ado | 14 | 0.228 | 0.128 | 0.042 | 0.009 | 0.090 | 0.40 |
| | A | 14 | 0.199 | 0.105 | 0.011 | 0.008 | 0.066 | 0.05 |

![](../Results/checks/validity_checks/vc2_phase/POOLED_VS_INDIVIDUAL.png)

**Answer: both strength and phase consistency, and the pooled ratio mostly reflects consistency.**
- **Strength:** JE has the highest individual coherence in TA Gamma on every surface. So their pooled lead is not produced by phase alone, and it agrees with the mixed models.
- **Consistency:** above the floor, individual coherence is 1.2–2.4× that of the other groups. Pooled coherence is 2–7× higher, because JE's PCI is 0.56–0.72 against 0.05–0.48.
- **What this means for the pooled numbers:** a pooled value is coupling strength × phase agreement across participants. A between-group ratio of pooled coherence therefore overstates the difference in coupling.
- **Elsewhere:**
  - TA HighBeta: the pooled ordering disagrees with the individual ordering on Medium and High (top pooled group Ado and E, top individual JE). Pooled HighBeta is within the random-phase band in several cells.
  - SOL–GM: individual coherence is close to the floor (0.01–0.10 above it) and the pooled ordering is unstable. This matches the "no group differences" already reported.
- **Phase consistency itself carries information.** A tight ~180° phase across JE participants (§2.1) is a fixed-polarity zero-lag component (§1, §3.4). So the very property that inflates JE's pooled coherence is the one that points to a shared waveform.

**Within-participant cancellation (levels 1–2) is small and similar across groups.**
- *Level 1, time within the POI:* the POI cross-spectrum coherence per leg, minus its cycle-shuffle floor, is close to the stats metric minus 1/N. For TA Gamma: JE 0.14–0.19 against 0.13–0.18; A 0.06–0.08 against 0.07–0.10.
- *Level 2, legs:* complex leg averaging lowers it by at most 0.045 (0 for one-leg participants).

## 3. Coherence and muscle activity

All values on the FULL dataset's 10 equalized cycles per leg, i.e. the stage g map the statistics use. The Gamma statistics use the GAMMA dataset, whose cycles largely overlap. Bursts are the stage c burst masks; a point counts as active when burst probability over the 10 cycles is ≥ 0.5. Values are averaged over legs and surfaces within a participant, then over participants. Tables: `ACTIVITY_BY_AGE_GROUP*.csv`, `ACTIVITY_PER_LEG.csv`.

### 3.1 Activity inside the phase of interest

| Pair | Group | POI co-active | POI neither active | Gamma: co-active / not | HighBeta: co-active / not | Gamma outside POI |
|---|---|---|---|---|---|---|
| TA | JE | 0.54 | 0.22 | 0.264 / 0.256 | 0.243 / 0.238 | 0.247 |
| | E | 0.53 | 0.25 | 0.201 / 0.211 | 0.213 / 0.200 | 0.250 |
| | Ado | 0.54 | 0.27 | 0.218 / 0.218 | 0.208 / 0.212 | 0.296 |
| | A | 0.58 | 0.23 | 0.168 / 0.206 | 0.172 / 0.175 | 0.262 |
| SOL–GM | JE | 0.51 | 0.19 | 0.175 / 0.193 | 0.132 / 0.129 | 0.236 |
| | E | 0.50 | 0.25 | 0.147 / 0.188 | 0.125 / 0.158 | 0.198 |
| | Ado | 0.41 | 0.32 | 0.175 / 0.179 | 0.144 / 0.153 | 0.192 |
| | A | 0.47 | 0.21 | 0.153 / 0.189 | 0.139 / 0.196 | 0.157 |

![](../Results/checks/validity_checks/vc3_activity/ACTIVITY_PROFILES_TAprox_TAdist.png)

![](../Results/checks/validity_checks/vc3_activity/ACTIVITY_PROFILES_SOL_GM.png)

**TA timing**
- **The TA POI (60→20%) covers both TA bursts in every group:** loading response, peak about 10%, and swing, peak 70–75%.
- **Timing is similar across age groups.** JE do not have a shifted activation, and their toe-off is at 64% (others 63–64%).
- **The inactive part is mainly:**
  - 60–63%, before the swing burst starts;
  - 15–20%;
  - in some legs, the mid-swing dip at 85–95%.
- **The inactive fraction does not differ by group:** JE 0.22, others 0.23–0.27. It is larger on the High surface in every group (0.26–0.33 against 0.20–0.25).

**SOL–GM timing**
- **The POI (0→60%) starts before the muscles are active.** Co-activation probability stays below 0.5 until about 35–45% (SOL alone reaches 0.5 at about 15–20%).
- **Ado have the least co-activation** (0.41).

**Coherence against activity**
- **Inside the POI, coherence is no higher at co-active points.** In adults and in SOL–GM it is higher at the non-co-active points.
- **The age gradient of TA Gamma is specific to the POI.**
  - Inside: JE 0.258, against 0.181–0.213.
  - Outside: 0.247–0.296, no gradient (Ado highest).
  - In the older groups, the largest TA coherence lies in mid-stance (25–55%). There the TA envelope is about 10% of its peak and the burst probability is below 0.05.
- **SOL–GM coherence does not rise with the stance burst.** It peaks in swing (65–80%), when both muscles are silent. This repeats `docs/delsys_bandwidth_check.md` §5c on the current band set.

### 3.2 The 45–55% TA Gamma peak (diagnostic only, not interpreted)

| | JE | E | Ado | A |
|---|---|---|---|---|
| TAprox burst probability | 0.03 | 0.01 | 0.05 | 0.02 |
| TAdist burst probability | 0.05 | 0.01 | 0.02 | 0.02 |
| Both in a burst | 0.015 | 0.004 | 0.011 | 0.002 |
| TAprox / TAdist envelope (fraction of peak) | 0.12 / 0.16 | 0.14 / 0.09 | 0.14 / 0.10 | 0.12 / 0.09 |
| TA Gamma coherence 45–55% | 0.239 | 0.231 | 0.295 | 0.284 |
| TA Gamma coherence in the POI | 0.258 | 0.205 | 0.213 | 0.181 |
| SOL / GM burst probability, same window | 0.87 / 0.92 | 0.95 / 0.96 | 0.97 / 0.94 | 0.97 / 0.92 |

- **The TA is not active at 45–55% in any group.** Both TA muscles are bursting in at most 1.5% of cycle points.
- **The window also contains contralateral heel strike** (median 50% in every group), and SOL/GM are near their peak burst probability.
- **The coherence there is not interpretable as TA–TA coupling.**

**EMG–accelerometer coherence in that window**

TAprox and TAdist EMG against the accelerometer of their own sensor; maximum over the three axes; same 10 cycles; surrogate = EMG cycle k with ACC cycle k+1.

Medians over participants (`EMG_ACC_BY_AGE_GROUP.csv`), as window / surrogate:

| Muscle | Group | 20–30 Hz, 45–55% | 20–30 Hz, POI | 31–37 Hz, 45–55% | 38–60 Hz, 45–55% | 38–60 Hz, POI |
|---|---|---|---|---|---|---|
| TAprox | JE | 0.18 / 0.11 | 0.20 / 0.11 | 0.17 / 0.13 | 0.17 / 0.11 | 0.15 / 0.11 |
| | E | 0.17 / 0.13 | 0.24 / 0.12 | 0.17 / 0.13 | 0.15 / 0.13 | 0.15 / 0.11 |
| | Ado | 0.16 / 0.14 | 0.18 / 0.12 | 0.19 / 0.14 | 0.15 / 0.12 | 0.13 / 0.11 |
| | A | 0.19 / 0.12 | 0.20 / 0.12 | 0.17 / 0.15 | 0.15 / 0.13 | 0.13 / 0.11 |
| TAdist | JE | 0.18 / 0.14 | 0.22 / 0.11 | 0.20 / 0.13 | 0.17 / 0.12 | 0.15 / 0.11 |
| | E | 0.20 / 0.12 | 0.24 / 0.12 | 0.17 / 0.12 | 0.15 / 0.12 | 0.15 / 0.11 |
| | Ado | 0.15 / 0.13 | 0.20 / 0.12 | 0.17 / 0.14 | 0.15 / 0.13 | 0.14 / 0.11 |
| | A | 0.17 / 0.12 | 0.22 / 0.13 | 0.18 / 0.14 | 0.15 / 0.12 | 0.13 / 0.11 |

![](../Results/checks/validity_checks/vc3_activity/EMG_ACC_PROFILES.png)

- **EMG–ACC coherence is not raised at 45–55%.**
  - At 20–30 Hz it peaks with the TA bursts (about 10% and 70%), and 45–55% is among its lowest points.
  - At 31–60 Hz it is nearly flat over the cycle, 0.03–0.06 above the surrogate.
- **It is well below the TA–TA Gamma coherence in the same window** (0.23–0.30).
- **So the 45–55% TA–TA peak is not explained by movement of each TA sensor as measured by its own accelerometer.** This does not rule out other shared sources, e.g. a signal reaching both TA sensors from the active calf muscles.
- **Caveats:**
  - The maximum over three axes raises both the coherence and its surrogate.
  - With 10 cycles the floor is about 0.1.
  - The 38–60 Hz values rest on weak ACC content (§3.3).

### 3.3 Accelerometer bandwidth (correction to `docs/acquisition.md`)

`vc3c_acc_bandwidth`, 1917 ACC channels from 240 trials (`ACC_BANDWIDTH.png`):
- **No band edge at 37 Hz.** Power falls smoothly with frequency and reaches a floor near 74 Hz.
- **Level above 37 Hz:** at 38–60 Hz it is 24 dB below 10–30 Hz (IQR 21–27 dB).
- **No repeated samples** at 2000 Hz: Vicon interpolates the stream.
- **What this implies:** the spectrum is not that of a 74 Hz stream, which would have nothing above 37 Hz. It fits a stream at about 148 Hz (Nyquist 74 Hz), with the 74 Hz comb in the EMG coming from another auxiliary channel.
- **Consequence here:** EMG–ACC coherence can be computed up to 60 Hz, but at 38–60 Hz it rests on weak ACC content.
- `docs/acquisition.md` calls the accelerometer rate 74 Hz. That is an inference, and this check does not support it for the ACC channels.

![](../Results/checks/validity_checks/vc3_activity/ACC_BANDWIDTH.png)

### 3.4 Zero-lag sign of the raw signals

To rule out a pipeline sign error, `vc3b` took the raw C3D EMG of whole trials, i.e. every cycle and before any pipeline step: decimated to 500 Hz, band-passed 20–60 Hz, both pairs, every trial that contributes an analysed TA cycle. Results in `RAW_C3D_PAIR_SIGN.csv`: 3,096 trial × leg recordings for TA and 3,101 for SOL–GM. Percentages below are of these recordings.

| Pair | Group | Median zero-lag r | r < 0 | Circular mean phase 20–60 Hz | \|phase\| > 135° |
|---|---|---|---|---|---|
| TA | JE | **−0.24** | 80% | −165° | 56% |
| | E | −0.08 | 67% | 175° | 40% |
| | Ado | −0.11 | 70% | 141° | 41% |
| | A | −0.10 | 70% | 158° | 43% |
| SOL–GM | JE | −0.05 | 66% | 150° | 38% |
| | E | −0.04 | 65% | −164° | 38% |
| | Ado | −0.06 | 71% | −156° | 42% |
| | A | −0.06 | 69% | −176° | 41% |

- **The inverted zero-lag component is in the recordings, not introduced by the pipeline.** Stages a–b also process each channel on its own, with no re-referencing.
- **It is strongest in JE TA:** median r −0.24, against −0.08 to −0.11.
- **Matches the analysed cycles.** On the kept-cycle signals (`ACTIVITY_PER_LEG.csv`), r at zero lag is negative in 73–81% of TA legs and 76–92% of SOL–GM legs at 20–60 Hz.
- **Lag from the cross-correlation:** the median lag of the largest \|r\| within ±10 ms is 0 ms (JE TA −2 ms). The band-limited cross-correlation oscillates, though, so the flat phase (§2.1) is the better lag estimate.

### 3.5 Options if the POI should exclude inactive periods (not implemented)

The inactive fraction is similar across groups (§3.1), so it is unlikely by itself to create the age effects. The larger issue is that coherence does not depend on activity at all. For that reason, the two control analyses (D, E) come first: they decide whether A–C are worth doing.

| Option | What | For | Against |
|---|---|---|---|
| **A. Co-activation-gated AUC** | Average the coherence map only over POI points where both muscles are in a burst in ≥ 50% of the leg's cycles | Physiologically targeted; one line in `compute_pair_poi_coherence_metrics`; uses the existing burst masks | Different durations per leg and group, hence different variance. Gating must use the leg's burst probability, because coherence is computed across cycles at each % point and cannot be gated cycle by cycle. Stage c thresholds may differ by age. Does not remove a shared signal that is also present during bursts |
| **B. Group- or participant-specific activation windows** | POI defined from each group's (or leg's) burst-probability profile | Adapts to timing differences | Data-driven windows: circular. Different windows across groups confound the age comparison. Few JE |
| **C. Envelope-weighted POI average** | Weight each POI point by the product of the normalised envelopes | No threshold; smooth | Depends on envelope normalisation; weights silent periods little but not zero |
| **D. Silent-phase control** | The same metric in the pair's inactive phase (TA 25–55%, SOL–GM 70–95%), as a within-participant baseline: test age on (active − silent), or add silent as a covariate | Directly tests whether the age effect needs muscle activity | Silent-phase coherence may itself depend on age (e.g. through cross-talk from antagonists), which would make the difference hard to read |
| **E. Cross-talk control pair** | TA–SOL / TA–GM coherence and phase at the same phases (requires a new stage g pair) | Tests whether the zero-lag component is volume-conducted from the antagonists | New computation; does not by itself change the metric |
