function p1_participant_spectra(bandSet, only)
% P1_PARTICIPANT_SPECTRA  Per-participant wavelet spectra for the pooled
% coherence analysis (step 1), for one band set's FULL dataset.
%
% For every participant x surface x leg x pair that has equalized cycles in
% the stored stage g results (COHERENCE_RESULTS_FULL.mat of the set):
%   - the stage f pair struct is processed with stage g's own functions
%     (build_analysis_cycle_masks, select_equalized_cycle_mask,
%     WaveletParameters, compute_pair_tfr, compute_cycle_interpolated_coherence_core),
%     once on the signals as stored (sanity check against the stored
%     Coherence_equalized) and once with each signal divided by its SD;
%   - from the normalised run: the cycle-averaged auto- and cross-spectra over
%     the gait cycle (nFreq x 1000), their averages over the phase of interest
%     (the stored POI_Indices), and, for the surrogate, the POI-averaged cross
%     products of every cycle pairing (10 x 10 x nFreq).
% The two legs of a participant are then averaged (equal weight per participant).
%
% p1_participant_spectra(bandSet, ["CTL_41"]) processes only those participants
% and saves nothing (check run).
%
% Writes  mat_data/mat_pooled_coherence/bands_<set>/PARTICIPANT_SPECTRA.mat
%         analysis/pooled_coherence/out/bands_<set>/SANITY_INDIVIDUAL.csv

    C = config_emg(bandSet);
    W = C.g_coherence.params;
    DS = get_dataset_specific_coherence_settings('FULL', W, struct('scalar_plot_sets', {{}}));
    here = fileparts(mfilename('fullpath'));
    outDir = fullfile(here, 'out', C.paths.band_set_tag);
    matDir = fullfile(C.paths.mat_dir, 'mat_pooled_coherence', C.paths.band_set_tag);
    if ~isfolder(outDir), mkdir(outDir); end
    if ~isfolder(matDir), mkdir(matDir); end

    L = load(C.f_final_signals.io.out_mat, 'FINAL_PAIRED_SIGNALS'); FP = L.FINAL_PAIRED_SIGNALS;
    L = load(fullfile(C.paths.coherence_dir, 'COHERENCE_RESULTS_FULL.mat'), 'COHERENCE_RESULTS'); CR = L.COHERENCE_RESULTS;
    clear L

    legRows = {}; LEG = struct([]);
    for subj = string(fieldnames(CR))'
        if ~startsWith(subj, "CTL") || (nargin >= 2 && ~ismember(subj, string(only))), continue; end
        for cond = string(intersect(fieldnames(CR.(subj)), {'Flat','Medium','High'}, 'stable'))'
            for leg = string(intersect(fieldnames(CR.(subj).(cond)), {'left','right'}, 'stable'))'
                for pair = string(fieldnames(CR.(subj).(cond).(leg)))'
                    Q = CR.(subj).(cond).(leg).(pair);
                    if ~isfield(Q, 'analysis_cycle_mask_equalized') || isempty(Q.analysis_cycle_mask_equalized) || ...
                            ~any(Q.analysis_cycle_mask_equalized), continue; end
                    P = FP.(subj).(cond).(leg).(pair);
                    [E, sanity] = leg_spectra(P, Q, subj, cond, leg, pair, W, DS);
                    legRows(end+1, :) = [{subj, cond, leg, pair}, struct2cell(sanity)']; %#ok<AGROW>
                    if isempty(E), continue; end
                    if isempty(LEG), LEG = E; else, LEG(end+1) = E; end %#ok<AGROW>
                end
            end
        end
        fprintf('  %s done (%d leg entries)\n', subj, numel(LEG));
    end

    if nargin >= 2   % check run
        disp(cell2table(legRows, 'VariableNames', [{'subject','condition','leg','pair_name'}, fieldnames(sanity_template())']));
        return;
    end
    S = cell2table(legRows, 'VariableNames', [{'subject','condition','leg','pair_name'}, fieldnames(sanity_template())']);
    writetable(S, fullfile(outDir, 'SANITY_INDIVIDUAL.csv'));
    fprintf('\nSanity (%d legs): mask mismatches %d | max |coh raw - stored| %.2g | max |coh normalised - raw| %.2g | power scaling err %.2g | max diag check %.2g\n', ...
        height(S), sum(~S.mask_matches_stored), max(S.max_abs_diff_raw_vs_stored), max(S.max_abs_diff_norm_vs_raw), ...
        max(S.max_rel_err_power_scaling), max(S.max_rel_diff_pairing_diag));

    PART = average_legs(LEG);
    Freq = LEG(1).Freq; tp = linspace(0, 100, W.n_interp_time);
    save(fullfile(matDir, 'PARTICIPANT_SPECTRA.mat'), 'PART', 'Freq', 'tp', 'bandSet', '-v7.3');
    fprintf('Saved %d participant x surface x pair entries to %s\n', numel(PART), matDir);
end

% ---------------------------------------------------------------------------

function s = sanity_template()
    s = struct('mask_matches_stored', false, 'max_abs_diff_raw_vs_stored', NaN, ...
        'max_abs_diff_norm_vs_raw', NaN, 'max_rel_err_power_scaling', NaN, 'max_rel_diff_pairing_diag', NaN, ...
        'poi_fraction_inside_coi', NaN, 'n_cycles', NaN);
end

function [E, s] = leg_spectra(P, Q, subj, cond, leg, pair, W, DS)
% One leg: stage g's computation on the stored and on the normalised signals.
    s = sanity_template();
    E = [];
    x1 = P.final_concatenated_signal_1(:); x2 = P.final_concatenated_signal_2(:);
    Tseg = P.final_cycle_segments_table; fs = P.fs;

    [am, ro, ao, mo] = build_analysis_cycle_masks(Tseg, W, subj, cond, leg, pair);
    Nc = Q.cycle_equalization.N_common;
    eqMask = select_equalized_cycle_mask(am, Nc, W.cycle_equalization, subj, cond, leg, pair);
    s.mask_matches_stored = isequal(logical(eqMask(:)), logical(Q.analysis_cycle_mask_equalized(:)));
    s.n_cycles = sum(eqMask);
    if ~s.mask_matches_stored || s.n_cycles < 2, return; end

    Args = WaveletParameters(DS.FreqMin_this, DS.FreqMax_this, W.Resolution, W.WaveNumber, fs);

    % as stored: must reproduce stage g
    [T1, T2, c1, c2, period] = compute_pair_tfr(x1, x2, Tseg, P, W, Args);
    Freq = 1 ./ period(:);
    coreRaw = compute_cycle_interpolated_coherence_core(T1, T2, c1, c2, Tseg, Freq, eqMask, ro, ao, mo, W, DS);
    s.max_abs_diff_raw_vs_stored = max(abs(coreRaw.Coherence(:) - Q.Coherence_equalized(:)), [], 'omitnan');

    % normalised to unit variance. The factor is the SD of the final concatenated
    % signal (the kept cycles). With per-trial transforms, compute_pair_tfr reads
    % the continuous recording P.original_signal_*, so that is scaled too.
    sd1 = std(x1); sd2 = std(x2);
    Pn = P;
    Pn.original_signal_1 = P.original_signal_1 / sd1; Pn.original_signal_2 = P.original_signal_2 / sd2;
    Pn.final_concatenated_signal_1 = x1 / sd1;         Pn.final_concatenated_signal_2 = x2 / sd2;
    [T1, T2, c1, c2] = compute_pair_tfr(x1 / sd1, x2 / sd2, Tseg, Pn, W, Args);
    core = compute_cycle_interpolated_coherence_core(T1, T2, c1, c2, Tseg, Freq, eqMask, ro, ao, mo, W, DS);
    s.max_abs_diff_norm_vs_raw = max(abs(core.Coherence(:) - coreRaw.Coherence(:)), [], 'omitnan');
    % the scaling must have reached the transform: spectra divided by sd^2
    r1 = core.PowSpec_s1 ./ (coreRaw.PowSpec_s1 / sd1^2);
    r2 = core.PowSpec_s2 ./ (coreRaw.PowSpec_s2 / sd2^2);
    s.max_rel_err_power_scaling = max(abs([r1(:); r2(:)] - 1));

    poi = Q.POI_Indices(:)';
    if isfield(Q, 'COI_mask') && ~isempty(Q.COI_mask)
        s.poi_fraction_inside_coi = mean(Q.COI_mask(:, poi), 'all');
    end

    % per-cycle POI cross products of every pairing (surrogate)
    [Mxy, Pxx, Pyy] = cycle_pairings(T1, T2, Tseg, find(eqMask), poi, W.n_interp_time);
    diagMean = mean(cell2mat(arrayfun(@(k) squeeze(Mxy(k, k, :)), 1:size(Mxy, 1), 'UniformOutput', false)), 2);
    ref = mean(core.CrossSpec_mean(:, poi), 2);
    s.max_rel_diff_pairing_diag = max(abs(diagMean - ref) ./ abs(ref));

    E = struct('subject', subj, 'condition', cond, 'leg', leg, 'pair_name', pair, 'Freq', Freq, 'poi', poi, ...
        'n_cycles', s.n_cycles, ...
        'Sxx_map', single(core.PowSpec_s1), 'Syy_map', single(core.PowSpec_s2), 'Sxy_map', single(core.CrossSpec_mean), ...
        'Sxx_poi', mean(core.PowSpec_s1(:, poi), 2), 'Syy_poi', mean(core.PowSpec_s2(:, poi), 2), 'Sxy_poi', ref, ...
        'Mxy', Mxy, 'Pxx', Pxx, 'Pyy', Pyy);
end

function [Mxy, Pxx, Pyy] = cycle_pairings(T1, T2, Tseg, cyc, poi, nT)
% POI-averaged cross product of cycle k of signal 1 with cycle j of signal 2
% (nCyc x nCyc x nFreq), and the per-cycle POI auto-spectra. Each cycle is
% interpolated exactly as in compute_cycle_interpolated_coherence_core.
    n = numel(cyc); nF = size(T1, 1);
    X = complex(zeros(nF, nT, n)); Y = X;
    for k = 1:n
        iC = cyc(k);
        X(:, :, k) = interp_cycle(T1(:, Tseg.final_concat_start_idx_signal1(iC):Tseg.final_concat_end_idx_signal1(iC)), nT);
        Y(:, :, k) = interp_cycle(T2(:, Tseg.final_concat_start_idx_signal2(iC):Tseg.final_concat_end_idx_signal2(iC)), nT);
    end
    Xp = X(:, poi, :); Yp = Y(:, poi, :);
    Mxy = complex(zeros(n, n, nF));
    for k = 1:n
        for j = 1:n
            Mxy(k, j, :) = mean(Xp(:, :, k) .* conj(Yp(:, :, j)), 2);
        end
    end
    Pxx = squeeze(mean(abs(Xp).^2, 2));   % nF x n
    Pyy = squeeze(mean(abs(Yp).^2, 2));
end

function Z = interp_cycle(T, nT)
% Same call as in compute_cycle_interpolated_coherence_core.
    [Xg, Yg] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    Z = interp2(Xg, Yg, T, Xq, Yq, 'spline');
end

function PART = average_legs(LEG)
% Equal weight per participant: average the included legs' spectra. The
% per-leg cycle-pairing matrices are kept (the surrogate re-pairs within a leg).
    key = string({LEG.subject}) + "|" + string({LEG.condition}) + "|" + string({LEG.pair_name});
    [u, ~, g] = unique(key, 'stable');
    PART = struct([]);
    for k = 1:numel(u)
        E = LEG(g == k);
        A = struct('subject', E(1).subject, 'condition', E(1).condition, 'pair_name', E(1).pair_name, ...
            'n_legs', numel(E), 'L', sum([E.n_cycles]), 'poi', E(1).poi);
        for f = ["Sxx_map", "Syy_map", "Sxy_map", "Sxx_poi", "Syy_poi", "Sxy_poi"]
            A.(f) = mean(cat(3, E.(f)), 3);
        end
        A.coh_poi = abs(A.Sxy_poi).^2 ./ (A.Sxx_poi .* A.Syy_poi);   % individual, legs averaged
        A.legs = arrayfun(@(e) struct('Mxy', e.Mxy, 'Pxx', e.Pxx, 'Pyy', e.Pyy), E);
        if isempty(PART), PART = A; else, PART(end+1) = A; end %#ok<AGROW>
    end
end
