% S4_CYCLE_INFLUENCE  Artifact band audit, step 4 (read-only).
%
% How much does each analysed cycle change the coherence metric that goes into
% the statistics? For every analysed pair signal, the stage g computation is
% redone with stage g's own functions (build_analysis_cycle_masks,
% select_equalized_cycle_mask, WaveletParameters, compute_pair_tfr, the
% per-cycle interpolation of compute_cycle_interpolated_coherence_core, and
% compute_pair_poi_coherence_metrics) on the band-specific datasets used by
% the statistics (HighBeta from HIGHBETA, Gamma from GAMMA; equalized cycles,
% POI, AUC_norm). Then each of the N_common cycles is left out in turn
% (jackknife): delta = AUC_norm without the cycle - AUC_norm with all cycles.
%
% Check: the all-cycles AUC_norm must reproduce the stage h input table
% (T_row_before_leg_average.csv).
%
% Influence is then related to the per-cycle measures of steps 2 and 3
% (20-60 Hz power, spectral shape, shared transients, short-episode energy).
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/T_row_before_leg_average.csv
%         Results/artifact_band_audit/step2_band_quality/S2_PAIR_CYCLE_METRICS.csv
%         Results/artifact_band_audit/step3_short_runs/S3_KEPT_CYCLE_ENERGY.csv
% Writes  Results/artifact_band_audit/step4_cycle_influence/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step4_cycle_influence');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's4.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s4_cycle_influence  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time;
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
assert(C.h_stats.analysis.use_band_specific_datasets, 'this script assumes band-specific datasets for the statistics');
bands = string(C.shared_wavelet.band_names);
fprintf('Equalization: %s / %s | transform scope %s | n_interp_time %d\n', ...
    W.cycle_equalization.mode, W.cycle_equalization.selection, W.transform_scope, nT);

CYC = {}; SIG = {};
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
                        fprintf('%s %s: N_common = %d\n', dsName, pair, Ncache.(pair));
                    end
                    [am, ~, ~, ~] = build_analysis_cycle_masks(Tseg, W, s, c{1}, l{1}, pair);
                    if isempty(am), continue; end
                    em = select_equalized_cycle_mask(am, Ncache.(pair), W.cycle_equalization, s, c{1}, l{1}, pair);
                    Args = WaveletParameters(DS.FreqMin_this, DS.FreqMax_this, W.Resolution, W.WaveNumber, P.fs);
                    [TFR1, TFR2, ~, ~, period] = compute_pair_tfr(x1, x2, Tseg, P, W, Args);
                    Freq = 1 ./ period; nF = numel(Freq);
                    poi = local_poi_idx(C, pair, nT);
                    idx = find(em);
                    n = numel(idx);
                    P1 = zeros(nF, numel(poi), n); P2 = P1; X = complex(P1);
                    for k = 1:n
                        iC = idx(k);
                        T1 = TFR1(:, Tseg.final_concat_start_idx_signal1(iC):Tseg.final_concat_end_idx_signal1(iC));
                        T2 = TFR2(:, Tseg.final_concat_start_idx_signal2(iC):Tseg.final_concat_end_idx_signal2(iC));
                        I1 = local_interp(T1, nT); I2 = local_interp(T2, nT);
                        P1(:, :, k) = abs(I1(:, poi)).^2;
                        P2(:, :, k) = abs(I2(:, poi)).^2;
                        X(:, :, k) = I1(:, poi) .* conj(I2(:, poi));
                    end
                    S1 = sum(P1, 3); S2 = sum(P2, 3); SX = sum(X, 3);
                    aFull = local_auc(S1 / n, S2 / n, SX / n, poi, nT, Freq, pair, C, DS, b);
                    inB = Freq >= W.FreqBands.(b)(1) & Freq <= W.FreqBands.(b)(2);
                    loo = nan(n, 1);
                    for k = 1:n
                        loo(k) = local_auc((S1 - P1(:, :, k)) / (n - 1), (S2 - P2(:, :, k)) / (n - 1), ...
                            (SX - X(:, :, k)) / (n - 1), poi, nT, Freq, pair, C, DS, b);
                        w1 = sum(P1(inB, :, k), 'all') / sum(S1(inB, :), 'all');
                        w2 = sum(P2(inB, :, k), 'all') / sum(S2(inB, :), 'all');
                        CYC(end+1, :) = {b, string(s), string(c{1}), string(l{1}), string(pair), Tseg.cycle_number(idx(k)), ...
                            n, aFull, loo(k), loo(k) - aFull, w1, w2}; %#ok<AGROW>
                    end
                    d = loo - aFull;
                    [~, kmax] = max(abs(d));
                    jse = sqrt((n - 1) / n * sum((loo - mean(loo)).^2));
                    SIG(end+1, :) = {b, string(s), string(c{1}), string(l{1}), string(pair), n, aFull, ...
                        max(abs(d)), Tseg.cycle_number(idx(kmax)), loo(kmax), jse}; %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s (%d/%d), %.0f s\n', dsName, s, is, numel(subs), toc(tStart));
    end
end

CY = cell2table(CYC, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'cycle_number', 'n_cycles', ...
    'auc_full', 'auc_loo', 'delta', 'band_power_share_1', 'band_power_share_2'});
SG = cell2table(SIG, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'n_cycles', 'auc_full', ...
    'max_abs_delta', 'cycle_of_max', 'auc_without_that_cycle', 'jackknife_se'});
SG.key = SG.subject + "|" + SG.condition + "|" + SG.leg + "|" + SG.pair_name;
CY.key = CY.subject + "|" + CY.condition + "|" + CY.leg + "|" + CY.pair_name;

%% Check against the stage h input table
[inTR, iT] = ismember(SG.key, TR.key);
ref = nan(height(SG), 1);
for b = bands
    sel = inTR & SG.band == b;
    ref(sel) = TR.(b + "_AUC_norm")(iT(sel));
end
SG.auc_stage_h = ref;
SG.age_group = strings(height(SG), 1); SG.age_group(inTR) = TR.age_group(iT(inTR));
fprintf('\nCHECK: %d / %d signals found in the stage h table; max |AUC_norm - stage h| = %.2e\n', ...
    sum(inTR), height(SG), max(abs(SG.auc_full(inTR) - SG.auc_stage_h(inTR))));
for b = bands
    nTRb = sum(~isnan(TR.(b + "_AUC_norm")));
    fprintf('       %s: stage h table has %d rows with a value, this script %d signals\n', b, nTRb, sum(SG.band == b & inTR));
end
SG = SG(inTR, :);
CY = CY(ismember(CY.key, SG.key), :);
[~, ia] = ismember(CY.key, TR.key); CY.age_group = TR.age_group(ia);

%% Relative to the size of the effects: robust z of delta within signal
CY.z_within = nan(height(CY), 1);
[gk, ~] = findgroups(CY.band + "|" + CY.key);
for g = 1:max(gk)
    r = gk == g;
    d = CY.delta(r);
    CY.z_within(r) = (d - median(d)) ./ (1.4826 * mad(d, 1) + eps);
end
CY.flag = abs(CY.z_within) > 4 & abs(CY.delta) >= 0.01;

%% Join the per-cycle measures of steps 2 and 3
M2 = readtable(fullfile(C.paths.results_dir, 'artifact_band_audit', 'step2_band_quality', 'S2_PAIR_CYCLE_METRICS.csv'), 'TextType', 'string');
M3 = readtable(fullfile(C.paths.results_dir, 'artifact_band_audit', 'step3_short_runs', 'S3_KEPT_CYCLE_ENERGY.csv'), 'TextType', 'string');
ck = @(T) T.subject + "|" + T.condition + "|" + T.leg + "|" + T.pair_name + "|" + string(T.cycle_number);
[ok2, i2] = ismember(ck(CY), ck(M2));
for v = ["qc_group", "rel_pow_max", "lo_hi_dB_mean", "n_trans_short", "n_shared", "r0"]
    if isstring(M2.(v)), CY.(v) = strings(height(CY), 1); else, CY.(v) = nan(height(CY), 1); end
    CY.(v)(ok2) = M2.(v)(i2(ok2));
end
[ok3, i3] = ismember(ck(CY), ck(M3));
CY.share_short_max = nan(height(CY), 1);
CY.share_short_max(ok3) = max(M3.share_short_1(i3(ok3)), M3.share_short_2(i3(ok3)));
fprintf('Joined: step 2 measures for %d / %d analysed cycles, step 3 for %d\n', sum(ok2), height(CY), sum(ok3));
writetable(CY, fullfile(outDir, 'S4_CYCLE_INFLUENCE.csv'));
writetable(SG, fullfile(outDir, 'S4_SIGNAL_INFLUENCE.csv'));

%% Summaries
pairs = unique(SG.pair_name, 'stable');
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for b = bands
    for p = pairs'
        for a = ["ALL", ageOrder]
            sc = CY.band == b & CY.pair_name == p & (a == "ALL" | CY.age_group == a);
            ss = SG.band == b & SG.pair_name == p & (a == "ALL" | SG.age_group == a);
            ad = abs(CY.delta(sc));
            rows(end+1, :) = {b, p, a, sum(ss), sum(sc), median(SG.auc_full(ss)), median(ad), prctile(ad, 95), max(ad), ...
                median(SG.max_abs_delta(ss)), median(SG.jackknife_se(ss)), sum(CY.flag(sc)), ...
                numel(unique(CY.key(sc & CY.flag)))}; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_signals', 'n_cycles', 'auc_median', ...
    'abs_delta_median', 'abs_delta_p95', 'abs_delta_max', 'signal_max_abs_delta_median', 'jackknife_se_median', ...
    'n_flagged_cycles', 'n_signals_with_flag'});
writetable(T1, fullfile(outDir, 'S4_SUMMARY.csv'));
fprintf('\n== Influence of single cycles on AUC_norm (equalized, POI) ==\n');
disp(T1);

% What influential cycles look like: Spearman of |delta| with the step 2-3 measures
rows = {};
for b = bands
    for p = pairs'
        sc = CY.band == b & CY.pair_name == p;
        r = {b, p};
        for v = ["rel_pow_max", "lo_hi_dB_mean", "n_trans_short", "n_shared", "share_short_max"]
            ok = sc & ~isnan(CY.(v));
            r{end+1} = corr(abs(CY.delta(ok)), CY.(v)(ok), 'Type', 'Spearman'); %#ok<AGROW>
        end
        rows(end+1, :) = r; %#ok<AGROW>
    end
end
T2 = cell2table(rows, 'VariableNames', {'band', 'pair', 'rho_rel_pow_max', 'rho_lo_hi_dB', 'rho_n_trans_short', 'rho_n_shared', 'rho_share_short'});
writetable(T2, fullfile(outDir, 'S4_INFLUENCE_CORRELATES.csv'));
fprintf('\n== Spearman rho between |delta| and the step 2-3 measures ==\n');
disp(T2);

% Group means with and without the flagged cycles (one per signal: the most influential)
rows = {};
for b = bands
    for p = pairs'
        for a = ageOrder
            ss = SG.band == b & SG.pair_name == p & SG.age_group == a;
            fl = ismember(SG.key, CY.key(CY.flag & CY.band == b)) & ss;
            aClean = SG.auc_full; aClean(fl) = SG.auc_without_that_cycle(fl);
            rows(end+1, :) = {b, p, a, sum(ss), sum(fl), mean(SG.auc_full(ss)), mean(aClean(ss)), ...
                mean(aClean(ss)) - mean(SG.auc_full(ss))}; %#ok<AGROW>
        end
    end
end
T3 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_signals', 'n_signals_flagged', ...
    'mean_auc', 'mean_auc_flagged_cycle_removed', 'change'});
writetable(T3, fullfile(outDir, 'S4_GROUP_MEANS_WITHOUT_FLAGGED.csv'));
fprintf('\n== Age-group mean AUC_norm, with and without the flagged cycle of each signal ==\n');
disp(T3);

fprintf('\n== The 15 most influential cycles ==\n');
Z = sortrows(CY, 'delta', 'descend', 'ComparisonMethod', 'abs');
disp(Z(1:15, {'band', 'subject', 'age_group', 'condition', 'leg', 'pair_name', 'cycle_number', 'auc_full', 'delta', ...
    'z_within', 'band_power_share_1', 'band_power_share_2', 'rel_pow_max', 'lo_hi_dB_mean', 'n_shared', 'share_short_max'}));

%% Figures
St = vc_style();
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1200 700]);
tl = tiledlayout(f, numel(bands), numel(pairs) * 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for ib = 1:numel(bands)
    for ip = 1:numel(pairs)
        sc = CY.band == bands(ib) & CY.pair_name == pairs(ip);
        ax = nexttile(tl); hold(ax, 'on');
        histogram(ax, CY.delta(sc), -0.06:0.002:0.06, 'FaceColor', St.ink, 'EdgeColor', 'none');
        xline(ax, [-0.01 0.01], ':', 'Color', [0.75 0.2 0.2]);
        set(ax, 'XColor', St.ink, 'YColor', St.ink); ax.YGrid = 'on'; ax.GridColor = St.grid;
        title(ax, sprintf('%s %s', bands(ib), strrep(pairs(ip), '_', '–')), 'FontWeight', 'normal', 'Color', St.ink);
        xlabel(ax, 'Δ AUC_{norm} sans le cycle');
        if ip == 1, ylabel(ax, 'Cycles'); end
        ax = nexttile(tl); hold(ax, 'on');
        for ia = 1:numel(ageOrder)
            s2 = sc & CY.age_group == ageOrder(ia) & ~isnan(CY.rel_pow_max);
            scatter(ax, CY.rel_pow_max(s2), abs(CY.delta(s2)), 8, St.age_cols(ia, :), St.age_markers{ia}, 'filled', ...
                'MarkerFaceAlpha', 0.35, 'MarkerEdgeColor', 'none');
        end
        set(ax, 'XScale', 'log', 'XColor', St.ink, 'YColor', St.ink); ax.YGrid = 'on'; ax.GridColor = St.grid;
        xlabel(ax, 'Puissance 20–60 Hz relative (étape 2)'); ylabel(ax, '|Δ AUC_{norm}|');
    end
end
lg = legend(ax, ageOrder, 'Location', 'northeast', 'Box', 'off', 'FontSize', 8);
exportgraphics(f, fullfile(outDir, 'S4_INFLUENCE.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function poi = local_poi_idx(C, pair, nT)
% Same POI indices as compute_pair_poi_coherence_metrics.
    Wp = C.physio.phase_windows_pct.(pair);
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

function a = local_auc(S1, S2, SX, poi, nT, Freq, pair, C, DS, band)
% Coherence from mean spectra on the POI columns, then stage g's POI metric.
    coh = abs(SX).^2 ./ (S1 .* S2);
    coh(~isfinite(coh)) = NaN; coh(coh < 0) = 0; coh(coh > 1) = 1;
    map = nan(numel(Freq), nT);
    map(:, poi) = coh;
    m = compute_pair_poi_coherence_metrics(map, Freq, pair, C, DS.FreqBands_this, DS.FullBandRange_this, false);
    a = m.auc_coherence_poi_norm.(char(band));
end
