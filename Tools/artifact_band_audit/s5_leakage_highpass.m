% S5_LEAKAGE_HIGHPASS  Artifact band audit, step 5 (read-only).
%
% Does power below 20 Hz (movement) leak into the analysed bands through the
% wavelet's bandwidth? The Morlet (omega0 = 7) coefficient at 20 Hz still
% picks up content at 15 Hz at about -13 dB; the stage b band-pass starts at
% 8 Hz. Here the stage g computation of step 4 is redone twice per analysed
% signal: as it is, and with an extra zero-phase high-pass (Butterworth order 4,
% 18 Hz, filtfilt) applied to each stretch of continuous recording that stage g
% transforms (build_transform_segments, same segments as compute_pair_tfr),
% just before the wavelet.
%
% The same linear filter on both channels cancels out of the coherence at any
% single frequency, so on a clean signal the metric should barely move. What
% the filter removes is what reaches the 20-30 Hz coefficients from below
% 20 Hz. A drop in HighBeta AUC_norm means low-frequency common content was
% inflating it; Gamma is the control (31-60 Hz, far from the filter edge).
% Caveat: the filter also reweights frequencies inside each wavelet's
% bandwidth (less 15-20 Hz in the 20 Hz coefficient), so a change is an upper
% bound of the leakage, not a pure measure of it.
%
% Check: the unfiltered AUC_norm must reproduce the stage h input table.
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/T_row_before_leg_average.csv
% Writes  Results/artifact_band_audit/step5_leakage_highpass/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step5_leakage_highpass');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's5.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s5_leakage_highpass  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

hpHz = 18; hpOrder = 4;
W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time;
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
bands = string(C.shared_wavelet.band_names);
fprintf('Extra high-pass: Butterworth order %d at %g Hz, filtfilt, per transform segment (%s / %s)\n', ...
    hpOrder, hpHz, W.transform_scope, W.per_trial.context_policy);

SIG = {};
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
                    [bH, aH] = butter(hpOrder, hpHz / (P.fs / 2), 'high');

                    % as it is
                    a0 = local_auc_for(x1, x2, Tseg, P, W, Args, em, C, DS, b, pair, nT);
                    % high-passed per transform segment
                    Pf = P; x1f = x1; x2f = x2;
                    [segs, sinfo] = build_transform_segments(P, W.per_trial.context_policy);
                    if string(W.transform_scope) == "per_trial" && ~sinfo.fallback
                        for k = 1:numel(segs)
                            Pf.original_signal_1(segs(k).s:segs(k).e) = filtfilt(bH, aH, P.original_signal_1(segs(k).s:segs(k).e));
                            Pf.original_signal_2(segs(k).s:segs(k).e) = filtfilt(bH, aH, P.original_signal_2(segs(k).s:segs(k).e));
                        end
                        scopeNote = "per_trial";
                    else
                        x1f = filtfilt(bH, aH, x1); x2f = filtfilt(bH, aH, x2);
                        scopeNote = "concatenated";
                    end
                    a1 = local_auc_for(x1f, x2f, Tseg, Pf, W, Args, em, C, DS, b, pair, nT);
                    SIG(end+1, :) = {b, string(s), string(c{1}), string(l{1}), string(pair), sum(em), a0, a1, scopeNote}; %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s (%d/%d), %.0f s\n', dsName, s, is, numel(subs), toc(tStart));
    end
end

SG = cell2table(SIG, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'n_cycles', ...
    'auc_original', 'auc_highpass18', 'transform_scope'});
SG.key = SG.subject + "|" + SG.condition + "|" + SG.leg + "|" + SG.pair_name;
[inTR, iT] = ismember(SG.key, TR.key);
ref = nan(height(SG), 1);
for b = bands
    sel = inTR & SG.band == b;
    ref(sel) = TR.(b + "_AUC_norm")(iT(sel));
end
fprintf('\nCHECK: %d / %d signals in the stage h table; max |AUC_norm original - stage h| = %.2e\n', ...
    sum(inTR), height(SG), max(abs(SG.auc_original(inTR) - ref(inTR))));
SG = SG(inTR, :);
SG.age_group = TR.age_group(iT(inTR));
SG.delta = SG.auc_highpass18 - SG.auc_original;
SG.rel_change = SG.delta ./ SG.auc_original;
fprintf('Transform scope used: %s\n', strjoin(unique(SG.transform_scope), ', '));
writetable(SG, fullfile(outDir, 'S5_SIGNAL_AUC_ORIGINAL_VS_HIGHPASS.csv'));

%% Summaries
pairs = unique(SG.pair_name, 'stable');
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for b = bands
    for p = pairs'
        for a = ["ALL", ageOrder]
            sel = SG.band == b & SG.pair_name == p & (a == "ALL" | SG.age_group == a);
            rows(end+1, :) = {b, p, a, sum(sel), mean(SG.auc_original(sel)), mean(SG.auc_highpass18(sel)), ...
                mean(SG.delta(sel)), median(SG.delta(sel)), prctile(SG.delta(sel), 5), prctile(SG.delta(sel), 95), ...
                median(100 * SG.rel_change(sel)), corr(SG.auc_original(sel), SG.auc_highpass18(sel))}; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_signals', 'mean_auc_original', 'mean_auc_highpass', ...
    'mean_delta', 'median_delta', 'delta_p05', 'delta_p95', 'median_rel_change_pct', 'r_original_vs_highpass'});
writetable(T1, fullfile(outDir, 'S5_SUMMARY.csv'));
fprintf('\n== AUC_norm with the extra 18 Hz high-pass, by band x pair x age group ==\n');
disp(T1);

% Age gradient: youngest minus oldest group mean, original vs high-passed
rows = {};
for b = bands
    for p = pairs'
        m0 = arrayfun(@(a) mean(SG.auc_original(SG.band == b & SG.pair_name == p & SG.age_group == a)), ageOrder);
        m1 = arrayfun(@(a) mean(SG.auc_highpass18(SG.band == b & SG.pair_name == p & SG.age_group == a)), ageOrder);
        rows(end+1, :) = {b, p, m0(1) - m0(4), m1(1) - m1(4)}; %#ok<AGROW>
    end
end
T2 = cell2table(rows, 'VariableNames', {'band', 'pair', 'JE_minus_adults_original', 'JE_minus_adults_highpass'});
writetable(T2, fullfile(outDir, 'S5_AGE_GRADIENT.csv'));
fprintf('\n== Young children minus adults (group means) ==\n');
disp(T2);

%% Figure: original vs high-passed AUC_norm per signal
St = vc_style();
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1100 900]);
tl = tiledlayout(f, numel(bands), numel(pairs), 'TileSpacing', 'compact', 'Padding', 'compact');
for ib = 1:numel(bands)
    for ip = 1:numel(pairs)
        ax = nexttile(tl); hold(ax, 'on');
        sel = SG.band == bands(ib) & SG.pair_name == pairs(ip);
        lim = [0, max([SG.auc_original(sel); SG.auc_highpass18(sel)]) * 1.05];
        plot(ax, lim, lim, '-', 'Color', St.grid, 'HandleVisibility', 'off');
        for ia = 1:numel(ageOrder)
            s2 = sel & SG.age_group == ageOrder(ia);
            scatter(ax, SG.auc_original(s2), SG.auc_highpass18(s2), 14, St.age_cols(ia, :), St.age_markers{ia}, 'filled', ...
                'MarkerFaceAlpha', 0.55, 'MarkerEdgeColor', 'none');
        end
        axis(ax, 'square'); xlim(ax, lim); ylim(ax, lim);
        set(ax, 'XColor', St.ink, 'YColor', St.ink); ax.XGrid = 'on'; ax.YGrid = 'on'; ax.GridColor = St.grid;
        r = T1(T1.band == bands(ib) & T1.pair == pairs(ip) & T1.age_group == "ALL", :);
        title(ax, sprintf('%s %s : Δ médian %+.4f (%+.1f %%)', bands(ib), strrep(pairs(ip), '_', '–'), ...
            r.median_delta, r.median_rel_change_pct), 'FontWeight', 'normal', 'Color', St.ink);
        xlabel(ax, 'AUC_{norm} actuel'); ylabel(ax, 'AUC_{norm} avec passe-haut 18 Hz');
    end
end
legend(ax, display_label(ageOrder, C), 'Location', 'southeast', 'Box', 'off', 'FontSize', 8);
exportgraphics(f, fullfile(outDir, 'S5_ORIGINAL_VS_HIGHPASS.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function a = local_auc_for(x1, x2, Tseg, P, W, Args, em, C, DS, band, pair, nT)
% AUC_norm (POI, equalized cycles) exactly as stage g computes it.
    [TFR1, TFR2, ~, ~, period] = compute_pair_tfr(x1, x2, Tseg, P, W, Args);
    Freq = 1 ./ period;
    Wp = C.physio.phase_windows_pct.(pair);
    tp = linspace(0, 100, nT);
    if Wp.start_pct <= Wp.end_pct, poi = find(tp >= Wp.start_pct & tp <= Wp.end_pct);
    else, poi = find(tp >= Wp.start_pct | tp <= Wp.end_pct); end
    idx = find(em);
    S1 = 0; S2 = 0; SX = 0;
    for k = 1:numel(idx)
        iC = idx(k);
        I1 = local_interp(TFR1(:, Tseg.final_concat_start_idx_signal1(iC):Tseg.final_concat_end_idx_signal1(iC)), nT);
        I2 = local_interp(TFR2(:, Tseg.final_concat_start_idx_signal2(iC):Tseg.final_concat_end_idx_signal2(iC)), nT);
        S1 = S1 + abs(I1(:, poi)).^2; S2 = S2 + abs(I2(:, poi)).^2; SX = SX + I1(:, poi) .* conj(I2(:, poi));
    end
    n = numel(idx);
    coh = abs(SX / n).^2 ./ ((S1 / n) .* (S2 / n));
    coh(~isfinite(coh)) = NaN; coh(coh < 0) = 0; coh(coh > 1) = 1;
    map = nan(numel(Freq), nT); map(:, poi) = coh;
    m = compute_pair_poi_coherence_metrics(map, Freq, pair, C, DS.FreqBands_this, DS.FullBandRange_this, false);
    a = m.auc_coherence_poi_norm.(char(band));
end

function I = local_interp(T, nT)
% Same time normalisation as compute_cycle_interpolated_coherence_core.
    [X, Y] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    I = interp2(X, Y, T, Xq, Yq, 'spline');
end
