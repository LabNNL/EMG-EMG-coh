% CC3_PARTIAL_COHERENCE  Cross-talk control (read-only): does the age effect
% survive once the signal shared with the other compartment of the leg is
% removed?
%
% cc2 found that TAdist and SOL share a zero-lag waveform as strongly as
% TAprox and TAdist do, with the same age pattern. Partial coherence removes,
% at every frequency and % of the cycle, the part of the TAprox-TAdist
% cross-spectrum that is linearly predictable from the SOL and/or GM signals
% (and the reverse for SOL-GM, from TAprox and/or TAdist):
%   Sxy|Z = Sxy - SxZ * inv(SZZ) * SZy,  Sxx|Z, Syy|Z likewise,
%   partial coherence = |Sxy|Z|^2 / (Sxx|Z * Syy|Z)
% with the spectra averaged over the cycles as in stage g. If the age effect
% on TA coherence comes from a waveform spread across the leg, it shrinks
% once SOL/GM are partialled out; if it comes from what only the two TA
% electrodes share, it stays.
%
% Data: exactly the cycles of the statistics. For every analysed signal (band
% datasets, the 10 equalized cycles), the pair's two muscles are transformed
% with compute_pair_tfr as in stage g, and the two other muscles of the leg
% (stage b signals from the stage c burst files, same samples and cycles,
% checked) are transformed with the same segments. They serve only as
% signals to remove; their burst QC does not matter here. The plain coherence
% must reproduce the stage h table.
% Estimation floor: with N cycles and k signals removed, about 1/(N - k)
% (0.100 plain, 0.111 one, 0.125 two), the same for every participant.
%
% Models: the stage h primary model per pair x band on each version
% (cc_fit_primary), Holm across the 4 models of each version.
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         mat_data/mat_bursts_data/<subj>_EMG_BURSTS.mat (stage c)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/{T_row_before_leg_average,T_subject_after_leg_average}.csv
% Writes  Results/crosstalk_controls/cc3_partial_coherence/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(here); addpath(fullfile(here, '..', 'validity_checks'));   % cc_fit_primary, vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'crosstalk_controls', 'cc3_partial_coherence');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 'cc3.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('cc3_partial_coherence  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time;
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
bands = reshape(string(C.shared_wavelet.band_names), 1, []);
others = struct('TAprox_TAdist', {{'EMG_SOL_Concat', 'EMG_GM_Concat'}}, 'SOL_GM', {{'EMG_TAprox_Concat', 'EMG_TAdist_Concat'}});
otherLab = struct('TAprox_TAdist', ["SOL", "GM"], 'SOL_GM', ["TAprox", "TAdist"]);

ROW = {};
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
                    if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk || ~isfield(others, pair), continue; end
                    x1 = P.final_concatenated_signal_1(:); x2 = P.final_concatenated_signal_2(:);
                    Tseg = P.final_cycle_segments_table;
                    if isempty(x1) || isempty(x2) || isempty(Tseg), continue; end
                    if ~isfield(Ncache, pair), Ncache.(pair) = get_min_analysis_cycles_in_dataset(F, W, char(pair)); end
                    [am, ~, ~, ~] = build_analysis_cycle_masks(Tseg, W, s, c, l, pair);
                    if isempty(am), continue; end
                    em = select_equalized_cycle_mask(am, Ncache.(pair), W.cycle_equalization, s, c, l, pair);
                    Args = WaveletParameters(DS.FreqMin_this, DS.FreqMax_this, W.Resolution, W.WaveNumber, P.fs);
                    [TF1, TF2, ~, ~, period] = compute_pair_tfr(x1, x2, Tseg, P, W, Args);
                    Freq = 1 ./ period;
                    % the other two muscles of the leg, same samples, same segments
                    om = others.(pair); okZ = true(1, 2); z = cell(1, 2);
                    for k = 1:2
                        if ~isfield(BD.(c).(l), om{k}), okZ(k) = false; continue; end
                        E = BD.(c).(l).(om{k});
                        z{k} = E.signal(:);
                        okZ(k) = numel(z{k}) == numel(P.original_signal_1) && isequal(E.cycle_starts(:), P.cycle_starts(:)) && std(z{k}) > 0;
                    end
                    if ~all(okZ)
                        ROW(end+1, :) = {b, s, c, l, pair, sum(em), NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, "other_muscle_missing_or_flat"}; %#ok<AGROW>
                        continue;
                    end
                    zc = cellfun(@(v) cell2mat(arrayfun(@(r) v(Tseg.original_cycle_start_idx(r):Tseg.original_cycle_end_idx(r)), ...
                        (1:height(Tseg))', 'UniformOutput', false)), z, 'UniformOutput', false);
                    P2 = P; P2.original_signal_1 = z{1}; P2.original_signal_2 = z{2};
                    [TZ1, TZ2] = compute_pair_tfr(zc{1}, zc{2}, Tseg, P2, W, Args);
                    % spectral matrix over the equalized cycles: signals x, y, z1, z2
                    idx = find(em); n = numel(idx);
                    Sm = struct('xx', 0, 'yy', 0, 'aa', 0, 'bb', 0, 'xy', 0, 'xa', 0, 'xb', 0, 'ya', 0, 'yb', 0, 'ab', 0);
                    for k = 1:n
                        r = idx(k);
                        g1 = Tseg.final_concat_start_idx_signal1(r):Tseg.final_concat_end_idx_signal1(r);
                        g2 = Tseg.final_concat_start_idx_signal2(r):Tseg.final_concat_end_idx_signal2(r);
                        X = local_interp(TF1(:, g1), nT); Y = local_interp(TF2(:, g2), nT);
                        A = local_interp(TZ1(:, g1), nT); B = local_interp(TZ2(:, g2), nT);
                        Sm.xx = Sm.xx + abs(X).^2; Sm.yy = Sm.yy + abs(Y).^2; Sm.aa = Sm.aa + abs(A).^2; Sm.bb = Sm.bb + abs(B).^2;
                        Sm.xy = Sm.xy + X .* conj(Y); Sm.xa = Sm.xa + X .* conj(A); Sm.xb = Sm.xb + X .* conj(B);
                        Sm.ya = Sm.ya + Y .* conj(A); Sm.yb = Sm.yb + Y .* conj(B); Sm.ab = Sm.ab + A .* conj(B);
                    end
                    for fn = string(fieldnames(Sm))', Sm.(fn) = Sm.(fn) / n; end
                    au = @(coh) local_auc(coh, Freq, pair, C, DS, b);
                    aRaw = au(cc_partial_coherence(Sm, "none"));
                    aGiven1 = au(cc_partial_coherence(Sm, "a"));
                    aGiven2 = au(cc_partial_coherence(Sm, "b"));
                    aGivenBoth = au(cc_partial_coherence(Sm, "ab"));
                    % how much each TA/SOL-GM electrode shares with the other compartment
                    aXA = au(abs(Sm.xa).^2 ./ (Sm.xx .* Sm.aa)); aYA = au(abs(Sm.ya).^2 ./ (Sm.yy .* Sm.aa));
                    aXB = au(abs(Sm.xb).^2 ./ (Sm.xx .* Sm.bb)); aYB = au(abs(Sm.yb).^2 ./ (Sm.yy .* Sm.bb));
                    ROW(end+1, :) = {b, s, c, l, pair, n, aRaw, aGiven1, aGiven2, aGivenBoth, aXA, aYA, aXB, aYB, "ok"}; %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s, %.0f s\n', b, s, toc(tStart));
    end
end

R = cell2table(ROW, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name', 'n_cycles', 'auc_raw', ...
    'auc_given_other1', 'auc_given_other2', 'auc_given_both', 'auc_m1_other1', 'auc_m2_other1', 'auc_m1_other2', 'auc_m2_other2', 'status'});
R.key = R.subject + "|" + R.condition + "|" + R.leg + "|" + R.pair_name;
[inTR, iT] = ismember(R.key, TR.key);
ref = nan(height(R), 1);
for b = bands
    sel = inTR & R.band == b;
    ref(sel) = TR.(b + "_AUC_norm")(iT(sel));
end
okR = R.status == "ok";
fprintf('\nCHECK: %d / %d signals in the stage h table; %d with both other muscles usable; max |plain AUC - stage h| = %.2e\n', ...
    sum(inTR), height(R), sum(inTR & okR), max(abs(R.auc_raw(inTR & okR) - ref(inTR & okR))));
R = R(inTR, :);
R.age_group = TR.age_group(iT(inTR));
writetable(R, fullfile(outDir, 'CC3_SIGNAL_PARTIAL_COHERENCE.csv'));
disp(groupsummary(R, {'band', 'pair_name', 'status'}));

%% Descriptives
pairs = reshape(string(C.h_stats.analysis.pairs_to_analyze), 1, []);
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
mets = ["auc_raw", "auc_given_other1", "auc_given_other2", "auc_given_both", "auc_m1_other1", "auc_m2_other1", "auc_m1_other2", "auc_m2_other2"];
rows = {};
for b = bands
    for p = pairs
        for a = ["ALL", ageOrder]
            sel = R.band == b & R.pair_name == p & R.status == "ok" & (a == "ALL" | R.age_group == a);
            r = {b, p, a, sum(sel)};
            for m = mets, r{end+1} = mean(R.(m)(sel)); end %#ok<AGROW>
            rows(end+1, :) = r; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', [{'band', 'pair', 'age_group', 'n_signals'}, cellstr(mets)]);
writetable(T1, fullfile(outDir, 'CC3_SUMMARY.csv'));
fprintf('\nother1 / other2 = SOL / GM for TA, TAprox / TAdist for SOL-GM. Floors: plain 0.100, one removed 0.111, both 0.125.\n');
fprintf('\n== Mean AUC_norm (POI) by age group ==\n');
disp(T1);

%% Models (same rows for every version: signals where both other muscles are usable)
Rk = R(R.status == "ok", :);
L = unique(Rk(:, {'subject', 'age_group', 'condition', 'leg', 'pair_name'}), 'rows');
L.key = L.subject + "|" + L.condition + "|" + L.leg + "|" + L.pair_name;
for b = bands
    for m = mets(1:4)
        x = nan(height(L), 1);
        rb = Rk(Rk.band == b, :);
        [ok, i] = ismember(L.key, rb.key);
        x(ok) = rb.(m)(i(ok));
        L.(b + "_" + m) = x;
    end
end
labs = ["plain (reference)", "other compartment, muscle 1 removed (SOL | TAprox)", ...
        "other compartment, muscle 2 removed (GM | TAdist)", "both other muscles removed"];
M = table();
for k = 1:4
    M = [M; cc_fit_primary(L, C, mets(k), labs(k))]; %#ok<AGROW>
end
writetable(M, fullfile(outDir, 'CC3_MODELS.csv'));
fprintf('\n== Primary model on each version (Holm across the 4 models of each version) ==\n');
disp(M(:, {'model_set', 'pair_name', 'metric', 'n_rows', 'mean_dv', 'est_age_per_sd', 'ci_low_age_per_sd', 'ci_high_age_per_sd', ...
    'p_age_holm', 'p_condition_holm', 'p_age_condition_holm'}));

%% Figure: age effect per version, with CI
St = vc_style();
models = unique(M.pair_name + " " + extractBefore(M.metric, "_auc"), 'stable');
vCol = [0.25 0.25 0.25; 0.30 0.45 0.70; 0.93 0.55 0.13; 0.55 0.35 0.65];
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1250 470]);
tl = tiledlayout(f, 1, numel(models), 'TileSpacing', 'compact', 'Padding', 'compact');
for im = 1:numel(models)
    ax = nexttile(tl); hold(ax, 'on');
    pr = extractBefore(models(im), " ");
    ol = otherLab.(pr);
    xl = ["Normale", "Sans " + ol(1), "Sans " + ol(2), "Sans " + ol(1) + " ni " + ol(2)];
    for k = 1:4
        r = M(M.model_set == labs(k) & M.pair_name + " " + extractBefore(M.metric, "_auc") == models(im), :);
        if isempty(r), continue; end
        errorbar(ax, k, r.est_age_per_sd, r.est_age_per_sd - r.ci_low_age_per_sd, r.ci_high_age_per_sd - r.est_age_per_sd, ...
            'o', 'Color', vCol(k, :), 'MarkerFaceColor', vCol(k, :), 'LineWidth', 1.3, 'CapSize', 4);
        text(ax, k, r.ci_high_age_per_sd, sprintf('  p=%.3g', r.p_age_holm), 'Rotation', 90, 'FontSize', 7, 'Color', St.ink);
    end
    yline(ax, 0, '-', 'Color', St.grid);
    set(ax, 'XTick', 1:4, 'XTickLabel', xl, 'XTickLabelRotation', 35, 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8);
    ax.YGrid = 'on'; ax.GridColor = St.grid; xlim(ax, [0.4 4.6]);
    yl = ylim(ax); ylim(ax, [yl(1), yl(2) + 0.35 * diff(yl)]);
    title(ax, strrep(models(im), '_', '–'), 'FontWeight', 'normal', 'Color', St.ink);
    if im == 1, ylabel(ax, 'Effet de l''âge (AUC_{norm} par écart-type d''âge, IC 95 %)'); end
end
exportgraphics(f, fullfile(outDir, 'CC3_AGE_EFFECT_PARTIAL.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function I = local_interp(T, nT)
% Same time normalisation as compute_cycle_interpolated_coherence_core.
    [X, Y] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    I = interp2(X, Y, T, Xq, Yq, 'spline');
end

function a = local_auc(coh, Freq, pair, C, DS, band)
% Stage g's POI metric on a coherence map (clipped to [0, 1] as in stage g).
    coh(~isfinite(coh)) = NaN; coh(coh < 0) = 0; coh(coh > 1) = 1;
    m = compute_pair_poi_coherence_metrics(coh, Freq, char(pair), C, DS.FreqBands_this, DS.FullBandRange_this, false);
    a = m.auc_coherence_poi_norm.(char(band));
end
