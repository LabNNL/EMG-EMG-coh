# Pooled coherence per age group × surface

This is a descriptive, group-level complement to the mixed models; it does not replace them. Method: Amjad et al. 1997, *J Neurosci Methods* 73:69–79; Halliday & Rosenberg 2000; as used in Petersen et al. 2010 and Halliday et al. 2003.

- **Code:** stage-h step `h_pooled_coherence` (`Functions/h_stats/h_stats_steps/`), with the helpers `pooled_participant_spectra`, `pooled_estimates`, `pooled_coherence_tests` and `plot_pooled_coherence` in `h_stats_helpers/`.
- **Switch:** `C.h_stats.pooled.enable`. It runs with stage h and adds about 6 min.
- **Outputs**, band set `highbeta_gamma`, 20–60 Hz:
  - tables in `Results/bands_highbeta_gamma/h_coherence_stats_pair_phase_main/tables/pooled_coherence/`;
  - figures in `Results/bands_highbeta_gamma/png_visualisation/h_coherence_stats_pair_phase_main/pooled_coherence/`;
  - spectra in `mat_data/mat_stats_data/bands_highbeta_gamma/pooled_coherence/`.

First run 2026-10-26. A version over 8–60 Hz (`alpha_beta_gamma` set) was also computed then. It is archived with the other Alpha/Beta results (`attic/ResultsArchive/_archive_alpha_beta_sets_2026-10/analysis_pooled_coherence_out/`) and not part of the analysis. There, 8–12 Hz SOL–GM coherence was large but locked to the gait cycle, consistent with movement artifact.

## Choices

| | Choice |
|---|---|
| Cycles | Stage f's overall cycle mask and stage g's N = 10 equalized cycles (evenly spaced), exactly as in the individual analysis (`COHERENCE_RESULTS_FULL.mat`). |
| Legs | Averaged within participant (equal weight per participant). L = all cycles used (legs × 10). |
| Phase of interest | `C.physio.phase_windows_pct`: TAprox–TAdist 60→100% + 0→20%; SOL–GM 0→60%. Each signal's stored `POI_Indices` is used. |
| POI spectrum | Sxx, Syy and Sxy averaged over the POI time points per participant, then pooled: \|ΣSxy\|² / (ΣSxx·ΣSyy). |
| Age groups | The config groups (`C.groups`). |
| Normalisation | Each signal divided by the SD of its final concatenated signal (the kept cycles). With per-trial transforms, the continuous recording (`P.original_signal_*`), which is what `compute_pair_tfr` transforms, is divided by the same SD. |
| Cone of influence | Not masked, exactly like the individual stage g metrics. No POI time–frequency point lies inside it. |
| 95% confidence limit | 1 − 0.05^(1/(L−1)), L = cycles in the pool. |
| Surrogate | 1000 random cycle re-pairings (derangements within each leg, drawn independently per participant), on the POI spectra; 95th percentile per frequency, and of the maximum over frequency. Maps get the analytical CL only. |
| Group comparison | Amjad's difference-of-coherence test between age groups (6 pairs) within each surface × pair, frequency by frequency, 1 DOF, 3.84. Surfaces are not compared: the same participants walk on all three. |
| Homogeneity | χ² across participants per group × surface × pair, k−1 DOF (report only). |

**Test formulas,** checked against NeuroSpec 2.0 (D. M. Halliday: `pool_scf.m`, `pool_scf_out.m` column 8, `sp2_compcoh.m`):
- z = atanh(\|R\|), with \|R\| = √coherence;
- χ² = 2·(ΣLᵢzᵢ² − (ΣLᵢzᵢ)²/ΣLᵢ);
- for two estimates this is (z₁−z₂)² / (1/(2L₁)+1/(2L₂)).

**Weighting differs from NeuroSpec:** NeuroSpec weights each pooled spectrum by its segment count Lᵢ; here every participant has equal weight. With N = 10 for everyone, the two differ only between participants with one or two included legs.

## Sanity checks (every run; the step stops if they fail)

`SANITY_INDIVIDUAL.csv`, 411 legs:
- equalized cycle masks equal stage g's: 411/411;
- recomputed vs stored individual coherence: max \|Δ\| = 0;
- unit-variance vs raw coherence: 5.3e-15, i.e. rounding only;
- spectra scaled by exactly 1/SD²: relative error 1.8e-14;
- the cycle-pairing matrix used for the surrogate reproduces the cross-spectrum: 5.5e-14;
- a pool of one participant equals that participant's coherence.

**Pooled sample sizes** (`POOLED_COUNTS.csv`):
- TAprox–TAdist: 9–19 participants per group × surface, L = 150–310 cycles, CL 0.010–0.020.
- SOL–GM: 5–14 participants, L = 60–180 cycles, CL 0.017–0.050.
- **The smallest cell:** adolescents on Medium for SOL–GM (n = 5).

## Results

**Figures:**
- `POOLED_SPECTRA.png/.pdf`: POI spectra per pair × surface, one line per age group, with that group's CL (dashed) and surrogate threshold (dotted);
- `POOLED_MAPS_<pair>.png`: pooled time–frequency maps, age group × surface;
- `DIFFERENCE_TESTS.png`.

**Tables:**
- `POOLED_BAND_MEANS.csv`: pooled coherence, CL, surrogate thresholds and the fraction of each band above them;
- `POOLED_SPECTRA.csv`;
- `DIFFERENCE_TESTS*.csv`;
- `HOMOGENEITY.csv`.

### Two thresholds that disagree

- **The surrogate floor is far below the analytical limit.** The mean surrogate coherence is only 0.11–0.39 × 1/L. Averaging over the POI (hundreds of time points per cycle) adds degrees of freedom that L does not count, so the analytical CL is **conservative** for these POI spectra.
- **The surrogate keeps what is locked to the gait cycle.** Re-pairing removes within-cycle coupling, but keeps anything that repeats at the same point of every cycle.
- **Below, "significant" means above the analytical CL,** the stricter threshold. The fraction above the surrogate threshold is in the tables.

### TAprox–TAdist

- **Gamma 31–60 Hz:** above the CL in every age group × surface: at ≥ 83% of frequencies, except adults on High (27%).
  - **Young children have by far the highest pooled coherence**: 0.08–0.10, against 0.01–0.04 in the other groups. This matches the mixed models (TA coherence decreases with age).
  - The difference test confirms young children > other groups at most Gamma frequencies:
    - **Flat:** against children, adolescents and adults;
    - **Medium:** against children and adults;
    - **High:** against adults.
- **HighBeta 20–30 Hz:** weaker.
  - Above the CL at 40–80% of frequencies in most cells, and at all frequencies in adolescents on Medium.
  - Not significant for adolescents on Flat, adults on Medium, or young children and adults on High.
  - Group differences at part of the band: on Medium, adolescents > adults and young children > adults; on Flat, young children > adolescents.
- **Over the gait cycle (maps):**
  - In young children, the 30–60 Hz coherence lies in swing (60–100%, inside the POI).
  - In adolescents and adults, the strongest 35–55 Hz coherence falls at about 45–55% of the cycle, outside the TA phase of interest.

### SOL–GM

- **Low:** pooled coherence is mostly ≤ 0.03 in both bands.
- **Above the CL only in a few cells, each at part of Gamma:**
  - adolescents on High (57% of Gamma frequencies);
  - children on Medium (63%);
  - adults on High (50%), Flat (37%) and Medium (20%).
- **HighBeta:** rarely above the CL: at most 30% of frequencies (adolescents on High), 10% or less elsewhere.
- **Against the surrogate threshold:** above it almost everywhere, which makes this weak coherence uncertain rather than absent.
- **No age-group differences** in any surface.

### Homogeneity

- Only 1 of 48 band × cell combinations has any frequency flagged as heterogeneous.
- **This is not evidence that the groups are homogeneous.** Each participant contributes only 10–20 cycles, so the test has little power.

## Caveats

- **The analytical CL is approximate.** Neighbouring wavelet time–frequency estimates are not independent, and the cycle count understates the information in POI-averaged spectra. Here it is conservative.
- **Age ranges within groups are wide** (adults 18–30, children 6–12): a pooled estimate mixes participants at different stages.
- **The difference tests are uncorrected** for the many frequencies and comparisons. They are descriptive, like the rest of this analysis.
