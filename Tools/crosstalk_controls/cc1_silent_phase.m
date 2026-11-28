% CC1_SILENT_PHASE  Cross-talk control D (read-only): does the age effect need
% muscle activity?
%
% docs/validity_checks.md §3.5 option D. For every analysed signal (the
% band-specific datasets and the 10 equalized cycles used by the statistics),
% stage g's coherence map is rebuilt with stage g's own functions (as in
% Tools/artifact_band_audit/s4_cycle_influence.m) and AUC_norm is taken over
%   - the POI (as in the statistics; checked against the stage h table), and
%   - a silent window, fixed beforehand in validity_checks §3.5:
%     TA 25-55 % (mid-stance), SOL-GM 70-95 % (swing).
% The stage c burst masks of the same cycles give the activity in each window
% (burst probability over the 10 cycles >= 0.5, as in vc3a).
%
% Models (primary model of stage h, Holm per term across the 4 pair x band models):
%   1. AUC_silent ~ AgeYears_z * condition + (1|subject)
%      An age effect here means the age difference exists without activity.
%   2. (AUC_POI - AUC_silent) ~ AgeYears_z * condition + (1|subject)
%      The age effect over each participant's own silent baseline.
%   3. AUC_POI ~ AgeYears_z * condition + AUC_silent_z + (1|subject)
% What this can and cannot separate: a common signal present regardless of
% activity (reference, noise, movement, the antagonists' cross-talk) is in the
% silent window too and is removed by 2-3. Motor-unit potentials of the same
% muscle reaching both electrodes appear only with activity, so they are not.
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         mat_data/mat_bursts_data/<subj>_EMG_BURSTS.mat (stage c)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/{T_row_before_leg_average,T_subject_after_leg_average}.csv
% Writes  Results/crosstalk_controls/cc1_silent_phase/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(here); addpath(fullfile(here, '..', 'validity_checks'));   % cc_fit_primary, vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'crosstalk_controls', 'cc1_silent_phase');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 'cc1.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('cc1_silent_phase  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

silent = struct('TAprox_TAdist', [25 55], 'SOL_GM', [70 95]);
W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time; tp = linspace(0, 100, nT);
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
bands = reshape(string(C.shared_wavelet.band_names), 1, []);
fprintf('Silent windows: TA %g-%g %%, SOL-GM %g-%g %% (validity_checks §3.5)\n', silent.TAprox_TAdist, silent.SOL_GM);

ROW = {}; PROF = {};
tStart = tic;
for b = bands
    DS = get_dataset_specific_coherence_settings(char(upper(b)), W, GP);
    F = load_final_paired_signals_file(C.f_final_signals.io.out_mat_band.(b));
    Ncache = struct();
    for s = string(fieldnames(F))'
        Lb = load(fullfile(C.f_final_signals.io.bursts_dir, s + "_EMG_BURSTS.mat"), 'BURSTS_DET'); BD = Lb.BURSTS_DET.(s);
        for c = string(fieldnames(F.(s)))'
            for l = string(fieldnames(F.(s).(c)))'
                for pair = string(fieldnames(F.(s).(c).(l)))'
                    P = F.(s).(c).(l).(pair);
                    if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk || ~isfield(silent, pair), continue; end
                    x1 = P.final_concatenated_signal_1(:); x2 = P.final_concatenated_signal_2(:);
                    Tseg = P.final_cycle_segments_table;
                    if isempty(x1) || isempty(x2) || isempty(Tseg), continue; end
                    if ~isfield(Ncache, pair), Ncache.(pair) = get_min_analysis_cycles_in_dataset(F, W, char(pair)); end
                    [am, ~, ~, ~] = build_analysis_cycle_masks(Tseg, W, s, c, l, pair);
                    if isempty(am), continue; end
                    em = select_equalized_cycle_mask(am, Ncache.(pair), W.cycle_equalization, s, c, l, pair);
                    Args = WaveletParameters(DS.FreqMin_this, DS.FreqMax_this, W.Resolution, W.WaveNumber, P.fs);
                    [TFR1, TFR2, ~, ~, period] = compute_pair_tfr(x1, x2, Tseg, P, W, Args);
                    Freq = 1 ./ period;
                    idx = find(em); n = numel(idx);
                    S1 = 0; S2 = 0; SX = 0;
                    B1 = BD.(c).(l).(P.muscles{1}); B2 = BD.(c).(l).(P.muscles{2});
                    bm1 = zeros(n, nT); bm2 = bm1;
                    for k = 1:n
                        iC = idx(k);
                        I1 = local_interp(TFR1(:, Tseg.final_concat_start_idx_signal1(iC):Tseg.final_concat_end_idx_signal1(iC)), nT);
                        I2 = local_interp(TFR2(:, Tseg.final_concat_start_idx_signal2(iC):Tseg.final_concat_end_idx_signal2(iC)), nT);
                        S1 = S1 + abs(I1).^2; S2 = S2 + abs(I2).^2; SX = SX + I1 .* conj(I2);
                        ii = round(linspace(Tseg.original_cycle_start_idx(iC), Tseg.original_cycle_end_idx(iC), nT));
                        bm1(k, :) = B1.burst_mask(ii); bm2(k, :) = B2.burst_mask(ii);
                    end
                    coh = abs(SX / n).^2 ./ ((S1 / n) .* (S2 / n));
                    coh(~isfinite(coh)) = NaN; coh(coh < 0) = 0; coh(coh > 1) = 1;
                    aPoi = local_auc_window(coh, Freq, pair, C.physio.phase_windows_pct.(pair), C, DS, b);
                    aSil = local_auc_window(coh, Freq, pair, struct('start_pct', silent.(pair)(1), 'end_pct', silent.(pair)(2)), C, DS, b);
                    a1 = mean(bm1, 1) >= 0.5; a2 = mean(bm2, 1) >= 0.5;
                    inPoi = local_win(tp, C.physio.phase_windows_pct.(pair));
                    inSil = tp >= silent.(pair)(1) & tp <= silent.(pair)(2);
                    ROW(end+1, :) = {b, s, c, l, pair, n, aPoi, aSil, mean(a1(inSil) | a2(inSil)), mean(a1(inSil) & a2(inSil)), ...
                        mean(a1(inPoi) & a2(inPoi)), mean(~a1(inPoi) & ~a2(inPoi))}; %#ok<AGROW>
                    inB = Freq >= W.FreqBands.(b)(1) & Freq <= W.FreqBands.(b)(2);
                    PROF(end+1, :) = {b, s, c, l, pair, mean(coh(inB, :), 1), mean(a1 & a2, 1), mean(a1 | a2, 1)}; %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s, %.0f s\n', b, s, toc(tStart));
    end
end

R = cell2table(ROW, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'n_cycles', 'auc_poi', 'auc_silent', ...
    'silent_frac_any_active', 'silent_frac_both_active', 'poi_frac_coactive', 'poi_frac_neither_active'});
R.key = R.subject + "|" + R.condition + "|" + R.leg + "|" + R.pair_name;
[inTR, iT] = ismember(R.key, TR.key);
ref = nan(height(R), 1);
for b = bands
    sel = inTR & R.band == b;
    ref(sel) = TR.(b + "_AUC_norm")(iT(sel));
end
fprintf('\nCHECK: %d / %d signals in the stage h table; max |AUC_POI - stage h| = %.2e\n', sum(inTR), height(R), max(abs(R.auc_poi(inTR) - ref(inTR))));
R = R(inTR, :); PROF = PROF(inTR, :);
R.age_group = TR.age_group(iT(inTR));
R.auc_diff = R.auc_poi - R.auc_silent;
writetable(R, fullfile(outDir, 'CC1_SIGNAL_POI_VS_SILENT.csv'));
PR = cell2table(PROF, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'coh_profile', 'coactive_profile', 'any_active_profile'});
PR.age_group = R.age_group;
save(fullfile(outDir, 'CC1_PROFILES.mat'), 'PR');

%% Descriptives
pairs = reshape(string(C.h_stats.analysis.pairs_to_analyze), 1, []);
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for b = bands
    for p = pairs
        for a = ["ALL", ageOrder]
            sel = R.band == b & R.pair_name == p & (a == "ALL" | R.age_group == a);
            rows(end+1, :) = {b, p, a, sum(sel), mean(R.auc_poi(sel)), mean(R.auc_silent(sel)), mean(R.auc_diff(sel)), ...
                mean(R.silent_frac_any_active(sel)), mean(R.poi_frac_coactive(sel)), corr(R.auc_poi(sel), R.auc_silent(sel), 'Type', 'Spearman')}; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_signals', 'mean_auc_poi', 'mean_auc_silent', ...
    'mean_poi_minus_silent', 'silent_frac_any_muscle_active', 'poi_frac_coactive', 'rho_poi_silent'});
writetable(T1, fullfile(outDir, 'CC1_SUMMARY.csv'));
fprintf('\n== AUC_norm in the POI and in the silent window (floor 1/N = 0.10) ==\n');
disp(T1);

%% Models
L = unique(R(:, {'subject', 'age_group', 'condition', 'leg', 'pair_name'}), 'rows');
L.key = L.subject + "|" + L.condition + "|" + L.leg + "|" + L.pair_name;
for b = bands
    for v = ["auc_poi", "auc_silent", "auc_diff"]
        x = nan(height(L), 1);
        sel = R.band == b;
        [ok, i] = ismember(L.key, R.key(sel));
        rb = R(sel, :);
        x(ok) = rb.(v)(i(ok));
        L.(b + "_" + v) = x;
    end
end
M0 = cc_fit_primary(L, C, "auc_poi", "POI (reference)");
M1 = cc_fit_primary(L, C, "auc_silent", "silent window");
M2 = cc_fit_primary(L, C, "auc_diff", "POI minus silent");
M3 = cc_fit_primary(L, C, "auc_poi", "POI with silent as covariate", "auc_silent");
M = [M0; M1; M2; M3];
writetable(M, fullfile(outDir, 'CC1_MODELS.csv'));
fprintf('\n== Primary model on each metric (Holm across the 4 pair x band models of each set) ==\n');
disp(M(:, {'model_set', 'pair_name', 'metric', 'n_rows', 'mean_dv', 'est_age_per_sd', 'p_age_holm', 'p_condition_holm', ...
    'p_age_condition_holm', 'est_cov_per_sd', 'p_cov_holm'}));

%% Figure: coherence profile over the whole cycle per age group, with POI and silent window
St = vc_style();
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1250 780]);
tl = tiledlayout(f, numel(bands), numel(pairs), 'TileSpacing', 'compact', 'Padding', 'compact');
for ib = 1:numel(bands)
    for ip = 1:numel(pairs)
        ax = nexttile(tl); hold(ax, 'on');
        Wp = C.physio.phase_windows_pct.(pairs(ip));
        yl = [0.08 0.36];
        if Wp.start_pct > Wp.end_pct
            patch(ax, [Wp.start_pct 100 100 Wp.start_pct], yl([1 1 2 2]), [0.85 0.90 0.97], 'EdgeColor', 'none', 'HandleVisibility', 'off');
            patch(ax, [0 Wp.end_pct Wp.end_pct 0], yl([1 1 2 2]), [0.85 0.90 0.97], 'EdgeColor', 'none', 'HandleVisibility', 'off');
        else
            patch(ax, [Wp.start_pct Wp.end_pct Wp.end_pct Wp.start_pct], yl([1 1 2 2]), [0.85 0.90 0.97], 'EdgeColor', 'none', 'HandleVisibility', 'off');
        end
        sw = silent.(pairs(ip));
        patch(ax, [sw(1) sw(2) sw(2) sw(1)], yl([1 1 2 2]), [0.93 0.93 0.91], 'EdgeColor', 'none', 'HandleVisibility', 'off');
        hh = gobjects(1, numel(ageOrder));
        for ia = 1:numel(ageOrder)
            sel = PR.band == bands(ib) & PR.pair_name == pairs(ip) & PR.age_group == ageOrder(ia);
            hh(ia) = plot(ax, tp, mean(local_rows(PR.coh_profile, sel), 1), '-', 'Color', St.age_cols(ia, :), 'LineWidth', 1.5);
        end
        sel = PR.band == bands(ib) & PR.pair_name == pairs(ip);
        yyaxis(ax, 'right');
        plot(ax, tp, mean(local_rows(PR.any_active_profile, sel), 1), ':', 'Color', St.ink, 'LineWidth', 1.0);
        ylim(ax, [0 1]); ylabel(ax, 'P(un muscle actif)'); ax.YColor = St.ink;
        yyaxis(ax, 'left'); ylim(ax, yl); ax.YColor = St.ink;
        yline(ax, 0.1, ':', '1/N', 'Color', St.ink, 'HandleVisibility', 'off');
        set(ax, 'XColor', St.ink); xlim(ax, [0 100]); ax.YGrid = 'on'; ax.GridColor = St.grid;
        title(ax, sprintf('%s %s (bleu : POI ; gris : fenêtre silencieuse)', bands(ib), strrep(pairs(ip), '_', '–')), ...
            'FontWeight', 'normal', 'Color', St.ink, 'FontSize', 9);
        xlabel(ax, '% du cycle de marche'); ylabel(ax, 'Cohérence (bande)');
    end
end
legend(hh, ageOrder, 'Location', 'northoutside', 'Orientation', 'horizontal', 'Box', 'off');
exportgraphics(f, fullfile(outDir, 'CC1_PROFILES_POI_VS_SILENT.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function M = local_rows(v, sel)
    if iscell(v), M = cell2mat(v(sel)); else, M = v(sel, :); end
end

function in = local_win(tp, Wp)
    if Wp.start_pct <= Wp.end_pct, in = tp >= Wp.start_pct & tp <= Wp.end_pct;
    else, in = tp >= Wp.start_pct | tp <= Wp.end_pct; end
end

function I = local_interp(T, nT)
% Same time normalisation as compute_cycle_interpolated_coherence_core.
    [X, Y] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    I = interp2(X, Y, T, Xq, Yq, 'spline');
end

function a = local_auc_window(coh, Freq, pair, Wp, C, DS, band)
% Stage g's POI metric (compute_pair_poi_coherence_metrics) over window Wp.
    C.physio.phase_windows_pct.(char(pair)) = Wp;
    m = compute_pair_poi_coherence_metrics(coh, Freq, char(pair), C, DS.FreqBands_this, DS.FullBandRange_this, false);
    a = m.auc_coherence_poi_norm.(char(band));
end
