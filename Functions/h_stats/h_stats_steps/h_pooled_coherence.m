function h_pooled_coherence(C, HC)
% H_POOLED_COHERENCE  Pooled coherence per age group x surface x pair
% (Amjad et al. 1997): a descriptive, group-level complement to the mixed
% models. Runs when HC.pooled.enable. Method and choices: docs/pooled_coherence.md.
%
% Reads   mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS.mat   (stage f)
%         mat_coherence_data/bands_<set>/COHERENCE_RESULTS_FULL.mat        (stage g)
% Writes  <HC.io.tables_dir>/pooled_coherence/
%           SANITY_INDIVIDUAL.csv     recomputed vs stored individual coherence, per leg
%           POOLED_COUNTS.csv         participants, legs, cycles L and 95% CL per pool
%           POOLED_BAND_MEANS.csv     pooled coherence, CL and surrogate thresholds per band
%           POOLED_SPECTRA.csv        the same frequency by frequency
%           DIFFERENCE_TESTS*.csv     age-group differences (chi2, 1 DOF)
%           HOMOGENEITY.csv           heterogeneity across participants
%         <HC.io.plots_dir>/pooled_coherence/   figures (plot_pooled_coherence)
%         <HC.io.mat_dir>/pooled_coherence/POOLED_COHERENCE.mat
%
% The per-participant spectra are recomputed with stage g's own functions on
% unit-variance signals (pooled_participant_spectra); the run stops if they
% do not reproduce the stored individual coherence.

    if ~isfield(HC, 'pooled') || ~HC.pooled.enable, return; end
    fprintf('\n=== Pooled coherence ===\n');

    tablesDir = fullfile(HC.io.tables_dir, 'pooled_coherence');
    plotDir = fullfile(HC.io.plots_dir, 'pooled_coherence');
    matDir = fullfile(HC.io.mat_dir, 'pooled_coherence');
    for d = {tablesDir, plotDir, matDir}
        if ~isfolder(d{1}), mkdir(d{1}); end
    end

    [PART, SANITY, Freq, tp] = pooled_participant_spectra(C);
    writetable(SANITY, fullfile(tablesDir, 'SANITY_INDIVIDUAL.csv'));
    bad = ~SANITY.mask_matches_stored | SANITY.max_abs_diff_raw_vs_stored > 1e-10 | ...
        SANITY.max_abs_diff_norm_vs_raw > 1e-10 | SANITY.max_rel_err_power_scaling > 1e-9;
    assert(~any(bad), ['%d signal(s) do not reproduce stage g (see SANITY_INDIVIDUAL.csv); ' ...
        'pooled coherence not computed'], sum(bad));

    [POOL, COUNTS, BAND, SPEC] = pooled_estimates(PART, Freq, C, HC.pooled);
    [D, DB, H] = pooled_coherence_tests(POOL, PART, Freq, C);

    writetable(COUNTS, fullfile(tablesDir, 'POOLED_COUNTS.csv'));
    writetable(BAND, fullfile(tablesDir, 'POOLED_BAND_MEANS.csv'));
    writetable(SPEC, fullfile(tablesDir, 'POOLED_SPECTRA.csv'));
    writetable(D, fullfile(tablesDir, 'DIFFERENCE_TESTS.csv'));
    writetable(DB, fullfile(tablesDir, 'DIFFERENCE_TESTS_BANDS.csv'));
    writetable(H, fullfile(tablesDir, 'HOMOGENEITY.csv'));
    save(fullfile(matDir, 'POOLED_COHERENCE.mat'), 'PART', 'POOL', 'Freq', 'tp', 'D', 'DB', 'H', '-v7.3');

    plot_pooled_coherence(POOL, D, Freq, tp, C, plotDir);
    fprintf('Pooled coherence: %d pools from %d participant x surface x pair entries (%d legs)\n', ...
        numel(POOL), numel(PART), height(SANITY));
end
