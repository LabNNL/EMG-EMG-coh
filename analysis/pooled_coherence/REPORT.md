# Pooled coherence per age group × surface

This is a descriptive, group-level complement to the mixed models; it does not replace them. Method: Amjad et al. 1997, *J Neurosci Methods* 73:69–79; Halliday & Rosenberg 2000; as used in Petersen et al. 2010 and Halliday et al. 2003. Run 2026-10-26.

- **Code:** `analysis/pooled_coherence/`. Run it with `main_pooled_coherence.m`, which does steps 1–4 for both band sets in about 15 min.
- **Outputs:** `out/bands_<set>/` (git-ignored); intermediate spectra in `mat_data/mat_pooled_coherence/bands_<set>/`.
- **No change to existing data or results.** The only pipeline change is that `config_emg` now takes an optional band-set argument (`config_emg("alpha_beta_gamma")`). The default is unchanged: the regression check gives 41/41 tables identical, and `check_repo` 0 errors.

## Choices

**Approved by you**

| | Choice |
|---|---|
| Datasets | Both: `alpha_beta_gamma` FULL (8–60 Hz) and the primary `highbeta_gamma` FULL (20–60 Hz). Each uses its own stage f overall cycle mask and N = 10 equalized cycles (evenly spaced, as in stage g). |
| Legs | Averaged within participant (equal weight per participant). L = all cycles used (legs × 10). |
| Phase of interest | `C.physio.phase_windows_pct`: TAprox–TAdist 60→100% + 0→20%; SOL–GM 0→60%. The stored `POI_Indices` of each signal are used. |
| POI spectrum | Sxx, Syy and Sxy averaged over the POI time points per participant, then pooled: \|ΣSxy\|² / (ΣSxx·ΣSyy). |
| Age groups | The existing config groups (`C.groups`). |
| Normalisation | Each signal fed to the wavelet divided by its SD. |
| Surrogate | 1000 random cycle re-pairings (derangements, within each leg, drawn independently per participant), on the POI spectra. Maps get the analytical CL only. |
| Step 3 | Difference test between age groups only. Surfaces are not compared, because the same participants walk on all three. |
| Step 4 | Homogeneity test, report only. |

**Mine, stated here**
- **SD used for normalisation:** that of the final concatenated signal (the kept cycles). With per-trial transforms, stage g's `compute_pair_tfr` transforms the continuous recording (`P.original_signal_*`), so that recording is divided by the same SD.
  - A first version scaled only the concatenated signal, and the scaling never reached the transform. The sanity check below caught it; it is fixed.
- **Cone of influence:** not masked, exactly like the individual stage g metrics. No POI time–frequency point lies inside the cone in either set (fraction 0).
- **Test formulas:** checked against NeuroSpec 2.0 (D. M. Halliday, `pool_scf.m` / `pool_scf_out.m`, column 8, and `sp2_compcoh.m`).
  - z = atanh(\|R\|), \|R\| = √coherence.
  - Homogeneity: χ² = 2·(ΣLᵢzᵢ² − (ΣLᵢzᵢ)²/ΣLᵢ), with k−1 DOF.
  - Difference of two estimates: (z₁−z₂)² / (1/(2L₁)+1/(2L₂)), 1 DOF, 3.84.
- **Weighting differs from NeuroSpec:** NeuroSpec weights each pooled spectrum by its segment count Lᵢ; here each participant has equal weight, as requested. With N = 10 for everyone, the two differ only between participants with one or two included legs.

## Sanity checks (all passed)

| Check | 8–60 Hz set (394 legs) | 20–60 Hz set (411 legs) |
|---|---|---|
| Equalized cycle mask equals stage g's | 394/394 | 411/411 |
| Recomputed vs stored individual coherence, max \|Δ\| | 0 | 0 |
| Normalised vs raw coherence, max \|Δ\| (should only be rounding) | 5.4e-15 | 5.3e-15 |
| Spectra scaled by 1/SD², max relative error | 1.3e-14 | 1.8e-14 |
| Cycle-pairing matrix diagonal vs cross-spectrum | 6.1e-14 | 5.5e-14 |
| Pool of one participant = that participant's coherence | yes | yes |

**Pooled sample sizes** (`POOLED_COUNTS.csv`)
- TAprox–TAdist: 8–19 participants per group × surface, L = 140–310 cycles.
- SOL–GM: 4–14 participants, L = 50–180 cycles.
- **The smallest cells** are adolescents on Medium for SOL–GM: n = 4 in the 8–60 Hz set, n = 5 in the 20–60 Hz set.

## Results

Figures: `out/bands_<set>/POOLED_SPECTRA.png/.pdf`, `POOLED_MAPS_<pair>.png` and `DIFFERENCE_TESTS.png`. Tables: `POOLED_BAND_MEANS.csv` (pooled coherence, CL, surrogate thresholds and the fraction of each band above them), `DIFFERENCE_TESTS*.csv` and `HOMOGENEITY.csv`.

### Two thresholds that disagree

- **The surrogate floor is far below the analytical limit.** The mean surrogate coherence is only 0.11–0.84 × 1/L. Averaging over the POI (hundreds of time points per cycle) adds degrees of freedom that the cycle count L does not include, so for these POI spectra the analytical CL 1 − 0.05^(1/(L−1)) is **conservative**. It is about 0.01–0.06 here.
- **The surrogate keeps anything locked to the gait cycle.** Re-pairing cycles removes within-cycle coupling, but not a component that repeats at the same point of every cycle. Where the surrogate threshold is itself high, as for SOL–GM at 8–12 Hz (surrogate 95th percentile up to 0.06), the pooled coherence there is largely **gait-locked**, not within-cycle coupling.
- **Below, "significant" means above the analytical CL** (the stricter threshold). The fraction of frequencies above the surrogate threshold is in the tables.

### TAprox–TAdist

- **31–60 Hz:** above the CL in every age group × surface: in the primary set, at ≥ 83% of frequencies in all cells but adults on High (27%).
  - **Young children have by far the highest pooled coherence**: 0.08–0.11, against 0.01–0.04 in the other groups.
  - The difference test (most frequencies above 3.84) confirms young children > other groups at 31–60 Hz:
    - **Flat:** against all three groups, in both sets.
    - **Medium:** against children and adults (20–60 Hz set), adults only (8–60 Hz set).
    - **High:** against adults (20–60 Hz set), all three (8–60 Hz set).
  - This matches the mixed models (TA coherence decreases with age).
- **20–30 Hz (HighBeta):** above the CL at about half the frequencies in most cells; fully in adolescents on Medium. Coherence is weaker than in Gamma.
- **13–20 Hz:** mainly adolescents, with a clear peak near 15 Hz on Medium (pooled 0.065 in the 8–60 Hz set, above the CL at all frequencies) and on Flat (86% of frequencies).
  - Adults exceed the CL at part of the band (Medium 43%, High 57%); young children and children do not.
  - On Medium, adolescents differ significantly from young children, children and adults.
- **8–12 Hz:** above the CL for adults on Medium and High and for young children on Flat; elsewhere not.
- **Over the gait cycle (maps):** in young children, the 30–60 Hz coherence sits in swing (60–100%, inside the POI). In adolescents and adults, the strongest 35–55 Hz coherence falls at about 45–55% of the cycle, outside the TA phase of interest.

### SOL–GM

- **20–60 Hz:** pooled coherence is low (mostly ≤ 0.03) and above the CL only in a few cells, each at part of 31–60 Hz: adolescents and adults on High, children on Medium, and adults on Flat and Medium. It exceeds the surrogate threshold almost everywhere. The surrogate is the less conservative threshold here, which makes the weak coherence uncertain.
- **8–12 Hz:** large pooled peaks, in adolescents on High (0.20) and adults on Flat (0.08), with significant age-group differences. But the surrogate threshold is high at the same frequencies (up to 0.06): the component is gait-locked. Together with `analysis/delsys_audit_check/REPORT.md`, this is most likely movement-related and should not be read as neural coherence.
- **No age-group differences at 13–60 Hz** in any surface.

### Homogeneity (step 4)

- Few frequencies come out heterogeneous: 16 of 96 band × cell combinations in the 8–60 Hz set (mostly SOL–GM 8–12 Hz) and 1 of 48 in the 20–60 Hz set.
- **This is not evidence that the groups are homogeneous.** Each participant contributes only 10–20 cycles, so the test has little power.

## Caveats

- **The analytical CL is approximate.** Wavelet estimates at neighbouring time–frequency points are not independent, and the cycle count understates the information in POI-averaged spectra. Here it is conservative.
- **Age ranges within groups are wide** (adults 18–30, children 6–12): a pooled estimate mixes participants at different stages.
- **Below 20 Hz**, the EMG shares substantial coherence with the sensor's own accelerometer, and the Delsys high-pass may sit at 20 Hz (`analysis/delsys_audit_check/REPORT.md`). Treat 8–20 Hz pooled coherence as uninterpretable, except possibly the adolescent TA 13–20 Hz peak, which still carries the same caveat.
- **The 8–60 Hz set uses stricter cycle masks** (stage f's rule follows its lowest band), so its pools differ slightly from the primary 20–60 Hz set: for example, SOL–GM adolescents on Medium n = 4 vs 5. Within 20–60 Hz the two sets agree closely.
- **The difference tests are uncorrected** for the many frequencies and comparisons. They are descriptive, like the rest of this analysis.
