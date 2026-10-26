% MAIN_POOLED_COHERENCE  Pooled coherence per age group x surface x pair
% (Amjad et al. 1997), a descriptive group-level complement to the mixed
% models. See REPORT.md in this folder.
%
% Run from the repository root:  run('analysis/pooled_coherence/main_pooled_coherence.m')
% Step 1 reruns stage g's wavelet computation for every included signal
% (about 25 min per band set); steps 2-4 take a few minutes.

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(here);

bandSets = ["alpha_beta_gamma", "highbeta_gamma"];   % 8-60 Hz and the primary 20-60 Hz
for s = bandSets
    p1_participant_spectra(s);   % per-participant spectra, sanity check against stage g
    p2_pooled(s);                % pooled coherence, 95% CL, surrogate thresholds
    p3_tests(s);                 % age-group difference tests, homogeneity
    p4_figures(s);
end
