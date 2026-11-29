% S6_CYCLE_LOCKED_SURROGATE  Artifact band audit, step 6 (read-only).
%
% How much of the analysed coherence is common content locked to the gait
% cycle (e.g. an impact or cable artifact at the same % of every stride on
% both electrodes) rather than coupling within each stride?
%
% For every analysed signal (band-specific datasets, the N_common = 10
% equalized cycles, POI), the per-cycle time-normalised wavelet coefficients
% are computed with stage g's own functions (as in step 4). Surrogates then
% pair cycle k of muscle 1 with cycle pi(k) of muscle 2, pi a random
% derangement (no cycle paired with itself), 100 per signal. Auto-spectra are
% unchanged; only the cross-spectrum changes.
%   - Coupling inside each stride (random phase from stride to stride) is
%     destroyed by the shuffle.
%   - Content locked to the gait cycle with a consistent phase survives it.
% With N independent cycles and no locked content, the surrogate coherence is
% about 1/N (0.10 here): the estimation floor.
%
% Per signal and band:
%   auc_true           AUC_norm as in the statistics
%   auc_surr_mean      mean AUC_norm of the surrogates
%   auc_surr_p95       95th percentile of the surrogate AUC_norm
%   auc_excess         auc_true - auc_surr_mean
%   auc_delta_pixel    AUC_norm of max(C_true - pixelwise 95th pct of the
%                      surrogates, 0): the stage g "surrogate_delta" metric
% Same seed rule as compute_surrogate_delta_coherence (C.g_coherence.params.
% surrogate_delta.random_seed + character sums of the names). That function
% uses randperm (fixed points allowed) on all kept cycles; here derangements on
% the equalized cycles.
%
% Check: auc_true must reproduce the stage h input table.
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/T_row_before_leg_average.csv
% Writes  Results/artifact_band_audit/step6_cycle_locked_surrogate/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step6_cycle_locked_surrogate');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's6.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s6_cycle_locked_surrogate  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

nSur = 100; pct = 95;
seed0 = C.g_coherence.params.surrogate_delta.random_seed;
W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time;
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
bands = string(C.shared_wavelet.band_names);
fprintf('%d derangement surrogates per signal, pixel threshold P%d, seed %g + name sums\n', nSur, pct, seed0);

SIG = {}; PROF = {};
tStart = tic;
for b = bands
    dsName = upper(b);
    DS = get_dataset_specific_coherence_settings(char(dsName), W, GP);
    F = load_final_paired_signals_file(C.f_final_signals.io.out_mat_band.(b));
    Ncache = struct();
    subs = fieldnames(F);
    for is = 1:numel(subs)
        s = subs{is};
        for c = fieldnames(F.(s))'
            for l = fieldnames(F.(s).(c{1}))'
                for p = fieldnames(F.(s).(c{1}).(l{1}))'
                    pair = p{1};
                    P = F.(s).(c{1}).(l{1}).(pair);
                    if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk, continue; end
                    x1 = P.final_concatenated_signal_1(:); x2 = P.final_concatenated_signal_2(:);
                    Tseg = P.final_cycle_segments_table;
                    if isempty(x1) || isempty(x2) || isempty(Tseg), continue; end
                    if ~isfield(Ncache, pair)
                        Ncache.(pair) = get_min_analysis_cycles_in_dataset(F, W, pair);
                    end
                    [am, ~, ~, ~] = build_analysis_cycle_masks(Tseg, W, s, c{1}, l{1}, pair);
                    if isempty(am), continue; end
                    em = select_equalized_cycle_mask(am, Ncache.(pair), W.cycle_equalization, s, c{1}, l{1}, pair);
                    Args = WaveletParameters(DS.FreqMin_this, DS.FreqMax_this, W.Resolution, W.WaveNumber, P.fs);
                    [TFR1, TFR2, ~, ~, period] = compute_pair_tfr(x1, x2, Tseg, P, W, Args);
                    Freq = 1 ./ period; nF = numel(Freq);
                    poi = local_poi_idx(C, pair, nT);
                    idx = find(em); n = numel(idx);
                    I1 = complex(zeros(nF, numel(poi), n)); I2 = I1;
                    for k = 1:n
                        iC = idx(k);
                        A1 = local_interp(TFR1(:, Tseg.final_concat_start_idx_signal1(iC):Tseg.final_concat_end_idx_signal1(iC)), nT);
                        A2 = local_interp(TFR2(:, Tseg.final_concat_start_idx_signal2(iC):Tseg.final_concat_end_idx_signal2(iC)), nT);
                        I1(:, :, k) = A1(:, poi); I2(:, :, k) = A2(:, poi);
                    end
                    S1 = mean(abs(I1).^2, 3); S2 = mean(abs(I2).^2, 3);
                    cohT = local_coh(mean(I1 .* conj(I2), 3), S1, S2);
                    aTrue = local_auc(cohT, poi, nT, Freq, pair, C, DS, b);
                    % surrogates
                    rng(double(seed0) + sum(double(char(string(s)))) + sum(double(char(string(c{1})))) + ...
                        sum(double(char(string(l{1})))) + sum(double(char(string(pair)))));
                    stack = nan(nF, numel(poi), nSur); aS = nan(nSur, 1);
                    for j = 1:nSur
                        pp = local_derangement(n);
                        cohS = local_coh(mean(I1 .* conj(I2(:, :, pp)), 3), S1, S2);
                        stack(:, :, j) = cohS;
                        aS(j) = local_auc(cohS, poi, nT, Freq, pair, C, DS, b);
                    end
                    thr = prctile(stack, pct, 3);
                    aDelta = local_auc(max(cohT - thr, 0), poi, nT, Freq, pair, C, DS, b);
                    SIG(end+1, :) = {b, string(s), string(c{1}), string(l{1}), string(pair), n, aTrue, mean(aS), ...
                        prctile(aS, 95), aTrue - mean(aS), aDelta}; %#ok<AGROW>
                    % time profile over the POI (band frequencies averaged): true and surrogate mean
                    inB = freq_in_band(Freq, W.FreqBands.(b));
                    PROF(end+1, :) = {b, string(s), string(c{1}), string(l{1}), string(pair), ...
                        mean(cohT(inB, :), 1), mean(mean(stack(inB, :, :), 3), 1)}; %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s (%d/%d), %.0f s\n', dsName, s, is, numel(subs), toc(tStart));
    end
end

SG = cell2table(SIG, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'n_cycles', ...
    'auc_true', 'auc_surr_mean', 'auc_surr_p95', 'auc_excess', 'auc_delta_pixel'});
SG.key = SG.subject + "|" + SG.condition + "|" + SG.leg + "|" + SG.pair_name;
[inTR, iT] = ismember(SG.key, TR.key);
ref = nan(height(SG), 1);
for b = bands
    sel = inTR & SG.band == b;
    ref(sel) = TR.(b + "_AUC_norm")(iT(sel));
end
fprintf('\nCHECK: %d / %d signals in the stage h table; max |auc_true - stage h| = %.2e\n', ...
    sum(inTR), height(SG), max(abs(SG.auc_true(inTR) - ref(inTR))));
keepRows = inTR;
SG = SG(keepRows, :);
SG.age_group = TR.age_group(iT(keepRows));
SG.above_p95 = SG.auc_true > SG.auc_surr_p95;
writetable(SG, fullfile(outDir, 'S6_SIGNAL_SURROGATE.csv'));
PR = cell2table(PROF(keepRows, :), 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'prof_true', 'prof_surr'});
PR.age_group = SG.age_group;
save(fullfile(outDir, 'S6_POI_PROFILES.mat'), 'PR');

%% Summaries
pairs = unique(SG.pair_name, 'stable');
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for b = bands
    for p = pairs'
        for a = ["ALL", ageOrder]
            sel = SG.band == b & SG.pair_name == p & (a == "ALL" | SG.age_group == a);
            rows(end+1, :) = {b, p, a, sum(sel), mean(SG.auc_true(sel)), mean(SG.auc_surr_mean(sel)), ...
                mean(SG.auc_excess(sel)), mean(SG.auc_delta_pixel(sel)), mean(SG.above_p95(sel)), ...
                mean(SG.auc_surr_mean(sel) ./ SG.auc_true(sel))}; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_signals', 'mean_auc_true', 'mean_auc_surrogate', ...
    'mean_auc_excess', 'mean_auc_delta_pixel', 'frac_signals_above_surr_p95', 'mean_surrogate_over_true'});
writetable(T1, fullfile(outDir, 'S6_SUMMARY.csv'));
fprintf('\n== True vs cycle-shuffled coherence (AUC_norm, POI, 10 equalized cycles); floor 1/N = %.2f ==\n', 1/10);
disp(T1);

rows = {};
for b = bands
    for p = pairs'
        g = @(v, a) mean(SG.(v)(SG.band == b & SG.pair_name == p & SG.age_group == a));
        rows(end+1, :) = {b, p, g('auc_true', ageOrder(1)) - g('auc_true', ageOrder(4)), ...
            g('auc_surr_mean', ageOrder(1)) - g('auc_surr_mean', ageOrder(4)), ...
            g('auc_excess', ageOrder(1)) - g('auc_excess', ageOrder(4)), ...
            g('auc_delta_pixel', ageOrder(1)) - g('auc_delta_pixel', ageOrder(4))}; %#ok<AGROW>
    end
end
T2 = cell2table(rows, 'VariableNames', {'band', 'pair', 'JE_minus_adults_true', 'JE_minus_adults_surrogate', ...
    'JE_minus_adults_excess', 'JE_minus_adults_delta_pixel'});
writetable(T2, fullfile(outDir, 'S6_AGE_GRADIENT.csv'));
fprintf('\n== Young children minus adults (group means) ==\n');
disp(T2);

%% Figure: true and surrogate coherence across the POI, per age group
St = vc_style();
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1200 800]);
tl = tiledlayout(f, numel(bands), numel(pairs), 'TileSpacing', 'compact', 'Padding', 'compact');
for ib = 1:numel(bands)
    for ip = 1:numel(pairs)
        ax = nexttile(tl); hold(ax, 'on');
        poi = local_poi_idx(C, pairs(ip), nT);
        tp = linspace(0, 100, nT); x = tp(poi);
        Wp = C.physio.phase_windows_pct.(pairs(ip));
        if Wp.start_pct > Wp.end_pct, x(x <= Wp.end_pct) = x(x <= Wp.end_pct) + 100; end
        [x, ord] = sort(x);
        hT = gobjects(1, numel(ageOrder));
        for ia = 1:numel(ageOrder)
            sel = PR.band == bands(ib) & PR.pair_name == pairs(ip) & PR.age_group == ageOrder(ia);
            mt = mean(local_rows(PR.prof_true, sel), 1); ms = mean(local_rows(PR.prof_surr, sel), 1);
            hT(ia) = plot(ax, x, mt(ord), '-', 'Color', St.age_cols(ia, :), 'LineWidth', 1.6);
            plot(ax, x, ms(ord), '--', 'Color', St.age_cols(ia, :), 'LineWidth', 1.0, 'HandleVisibility', 'off');
        end
        yline(ax, 0.1, ':', '1/N', 'Color', St.ink, 'HandleVisibility', 'off');
        xlim(ax, [x(1) x(end)]);
        xt = ceil(x(1) / 10) * 10 : 10 : floor(x(end) / 10) * 10;
        set(ax, 'XTick', xt, 'XTickLabel', compose('%g', mod(xt, 100)));
        if Wp.start_pct > Wp.end_pct, xline(ax, 100, '-', 'Color', St.grid, 'HandleVisibility', 'off'); end
        set(ax, 'XColor', St.ink, 'YColor', St.ink); ax.YGrid = 'on'; ax.GridColor = St.grid;
        title(ax, sprintf('%s %s', bands(ib), strrep(pairs(ip), '_', '–')), 'FontWeight', 'normal', 'Color', St.ink);
        xlabel(ax, '% du cycle (POI)'); ylabel(ax, 'Cohérence (bande)');
    end
end
hS = plot(ax, NaN, NaN, '--', 'Color', St.ink, 'LineWidth', 1.0);   % legend entry for the dashed lines
legend([hT(:); hS], [display_label(ageOrder(:), C); "tirets : cycles mélangés (surrogate)"], 'Location', 'northoutside', 'Box', 'off', 'FontSize', 8);
exportgraphics(f, fullfile(outDir, 'S6_TRUE_VS_SURROGATE_PROFILES.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function M = local_rows(v, sel)
% Rows of a table column that holds equal-length vectors (numeric matrix or cell).
    if iscell(v), M = cell2mat(v(sel)); else, M = v(sel, :); end
end

function pp = local_derangement(n)
% Random permutation with no fixed point (rejection sampling; ~e tries on average).
    pp = randperm(n);
    while any(pp == 1:n)
        pp = randperm(n);
    end
end

function coh = local_coh(Sx, S1, S2)
    coh = abs(Sx).^2 ./ (S1 .* S2);
    coh(~isfinite(coh)) = NaN; coh(coh < 0) = 0; coh(coh > 1) = 1;
end

function poi = local_poi_idx(C, pair, nT)
% Same POI indices as compute_pair_poi_coherence_metrics.
    Wp = C.physio.phase_windows_pct.(char(pair));
    tp = linspace(0, 100, nT);
    if Wp.start_pct <= Wp.end_pct
        poi = find(tp >= Wp.start_pct & tp <= Wp.end_pct);
    else
        poi = find(tp >= Wp.start_pct | tp <= Wp.end_pct);
    end
end

function I = local_interp(T, nT)
% Same time normalisation as compute_cycle_interpolated_coherence_core.
    [X, Y] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    I = interp2(X, Y, T, Xq, Yq, 'spline');
end

function a = local_auc(coh, poi, nT, Freq, pair, C, DS, band)
% Stage g's POI metric on a coherence map given on the POI columns.
    map = nan(numel(Freq), nT);
    map(:, poi) = coh;
    m = compute_pair_poi_coherence_metrics(map, Freq, pair, C, DS.FreqBands_this, DS.FullBandRange_this, false);
    a = m.auc_coherence_poi_norm.(char(band));
end
