% CC4_ACTIVE_ONLY_AUC  Coherence over the co-active instants only (read-only).
%
% The statistics average the coherence over every instant of the POI with
% equal weight, but 19-32 % of the POI has neither muscle in a burst
% (validity_checks §3.1). There both signals are small, so any small common
% content (reference, noise, far-field from other muscles) gives a high
% coherence. Here the metric is restricted to the instants where both muscles
% are active, and the restriction is checked for validity.
%
% Metric. For every analysed signal (band datasets, the 10 equalized cycles
% of the statistics), stage g's coherence map is rebuilt with stage g's own
% functions (as in cc1) and reduced to a time profile
%   a(t) = (1/bandwidth) * trapz over the band of coh(f, t).
% AUC_norm over any set of instants A is mean(a(A)): the same number as
% compute_pair_poi_coherence_metrics (mean over time, then trapz over
% frequency; both linear). Check: A = POI reproduces the stage h table.
%
% Co-active instants. Burst probability over the same 10 cycles (stage c
% masks) >= theta in BOTH muscles, inside the POI (vc3a's rule). Coherence at
% an instant is estimated across cycles, so it cannot be gated cycle by cycle.
%
% Duration and normalisation.
%   - AUC is a mean over instants, not a sum, so it does not grow with the
%     number of active instants.
%   - Every coh(f, t) uses the same 10 cycles, hence the same estimation
%     bias, whatever the number of instants; that number changes only the
%     precision. Signals with fewer than 50 active instants (5 % of the
%     cycle) are set to missing, and the exclusions are reported by group.
%   - Check: for each signal, 50 contiguous POI blocks of the same length as
%     its active set give, on average, the POI value (duration alone does not
%     move the metric).
%   - Composition (which phases the active instants fall in) can differ by
%     age group. Controls: a common active window (POI instants where the
%     co-activation indicator averaged over all signals of the pair and band
%     is >= 0.5: the same instants for everyone, defined on all data, not per
%     group), sub-windows (TA 0-20 % loading, 60-100 % swing; SOL-GM 0-30 %,
%     30-60 %), and the active fraction as a covariate.
%   - Threshold: theta = 0.3, 0.5, 0.7.
%
% Models: the stage h primary model per pair x band on each variant
% (cc_fit_primary), Holm across the 4 models of each variant.
%
% Reads   mat_data/mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat (stage f)
%         mat_data/mat_bursts_data/<subj>_EMG_BURSTS.mat (stage c)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/{T_row_before_leg_average,T_subject_after_leg_average}.csv
% Writes  Results/crosstalk_controls/cc4_active_only_auc/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(here); addpath(fullfile(here, '..', 'validity_checks'));   % cc_fit_primary, vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'crosstalk_controls', 'cc4_active_only_auc');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 'cc4.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('cc4_active_only_auc  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

thetas = [0.3 0.5 0.7]; minPts = 50; nBlocks = 50;
subWin = struct('TAprox_TAdist', [0 20; 60 100], 'SOL_GM', [0 30; 30 60]);
subLab = struct('TAprox_TAdist', ["loading 0-20", "swing 60-100"], 'SOL_GM', ["0-30", "30-60"]);
W = C.g_coherence.params;
GP = C.g_coherence.group_plot;
nT = W.n_interp_time; tp = linspace(0, 100, nT);
TR = readtable(fullfile(C.h_stats.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
TR.key = TR.subject + "|" + TR.condition + "|" + TR.leg + "|" + TR.pair_name;
bands = reshape(string(C.shared_wavelet.band_names), 1, []);
pairs = reshape(string(C.h_stats.analysis.pairs_to_analyze), 1, []);
fprintf('theta = %s | min %d active instants | %d random blocks | n_interp_time %d\n', mat2str(thetas), minPts, nBlocks, nT);

%% 1. Time profiles of band-integrated coherence and burst probabilities
META = {}; A = []; P1 = []; P2 = [];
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
                    if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk || ~ismember(pair, pairs), continue; end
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
                    assert(numel(B1.signal) == numel(P.original_signal_1) && max(abs(B1.signal(:) - P.original_signal_1(:))) == 0, ...
                        'stage c signal differs from stage f original_signal: %s %s %s %s', s, c, l, pair);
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
                    % band-integrated profile, exactly as compute_pair_poi_coherence_metrics integrates
                    rng_ = DS.FreqBands_this.(char(b));
                    ib = find(freq_in_band(Freq, rng_));
                    [fs_, ord] = sort(Freq(ib), 'ascend');
                    a = trapz(fs_(:), coh(ib(ord), :), 1) / diff(rng_);
                    META(end+1, :) = {b, s, c, l, pair}; %#ok<AGROW>
                    A(end+1, :) = a; P1(end+1, :) = mean(bm1, 1); P2(end+1, :) = mean(bm2, 1); %#ok<AGROW>
                end
            end
        end
        fprintf('  %s %s, %.0f s\n', b, s, toc(tStart));
    end
end
R = cell2table(META, 'VariableNames', {'band', 'subject', 'condition', 'leg', 'pair_name'});
R.key = R.subject + "|" + R.condition + "|" + R.leg + "|" + R.pair_name;
[inTR, iT] = ismember(R.key, TR.key);
R = R(inTR, :); A = A(inTR, :); P1 = P1(inTR, :); P2 = P2(inTR, :); iT = iT(inTR);
R.age_group = TR.age_group(iT);
save(fullfile(outDir, 'CC4_PROFILES.mat'), 'R', 'A', 'P1', 'P2', 'tp');

%% 2. Metrics per signal
poiOf = @(p) local_win(tp, C.physio.phase_windows_pct.(p));
for v = ["auc_poi", "n_active_t30", "auc_active_t30", "n_active_t50", "auc_active_t50", "n_active_t70", "auc_active_t70", ...
         "frac_active_t50", "auc_common", "auc_sub1_active", "auc_sub1_all", "auc_sub2_active", "auc_sub2_all", "auc_random_blocks"]
    R.(v) = nan(height(R), 1);
end
ref = nan(height(R), 1);
for i = 1:height(R)
    ref(i) = TR.(R.band(i) + "_AUC_norm")(iT(i));
    R.auc_poi(i) = mean(A(i, poiOf(R.pair_name(i))), 'omitnan');
end
fprintf('\nCHECK: %d signals; max |AUC over the POI from the profile - stage h| = %.2e\n', height(R), max(abs(R.auc_poi - ref)));

% common active window per pair x band: pooled co-activation indicator >= 0.5
COMMON = struct();
for b = bands
    for p = pairs
        sel = R.band == b & R.pair_name == p;
        prof = mean(P1(sel, :) >= 0.5 & P2(sel, :) >= 0.5, 1);
        COMMON.(b).(p) = poiOf(p) & prof >= 0.5;
        fprintf('Common active window %s %s: %d instants (%.1f %% of the cycle)\n', b, p, sum(COMMON.(b).(p)), 100 * mean(COMMON.(b).(p)));
    end
end

rng(11);
for i = 1:height(R)
    p = R.pair_name(i); poi = poiOf(p);
    for th = thetas
        act = poi & P1(i, :) >= th & P2(i, :) >= th;
        tag = sprintf('t%02d', round(100 * th));
        R.("n_active_" + tag)(i) = sum(act);
        R.("auc_active_" + tag)(i) = local_mean_if(A(i, :), act, minPts);
    end
    R.frac_active_t50(i) = R.n_active_t50(i) / sum(poi);
    R.auc_common(i) = mean(A(i, COMMON.(R.band(i)).(p)), 'omitnan');
    for k = 1:2
        w = subWin.(p)(k, :);
        inSub = tp >= w(1) & tp <= w(2) & poi;
        act = inSub & P1(i, :) >= 0.5 & P2(i, :) >= 0.5;
        R.("auc_sub" + k + "_active")(i) = local_mean_if(A(i, :), act, minPts);
        R.("auc_sub" + k + "_all")(i) = mean(A(i, inSub), 'omitnan');
    end
    % duration-only check: random contiguous POI blocks of the active length (theta 0.5)
    nA = R.n_active_t50(i);
    order = local_poi_order(tp, C.physio.phase_windows_pct.(p));
    if nA >= minPts
        v = nan(nBlocks, 1);
        for j = 1:nBlocks
            st = randi(numel(order));
            blk = order(mod(st - 1 + (0:nA-1), numel(order)) + 1);
            v(j) = mean(A(i, blk), 'omitnan');
        end
        R.auc_random_blocks(i) = mean(v);
    else
        R.auc_random_blocks(i) = NaN;
    end
end
writetable(R, fullfile(outDir, 'CC4_SIGNAL_ACTIVE_AUC.csv'));

%% 3. Validity summaries
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for b = bands
    for p = pairs
        for a = ["ALL", ageOrder]
            sel = R.band == b & R.pair_name == p & (a == "ALL" | R.age_group == a);
            ok = sel & ~isnan(R.auc_random_blocks);
            rows(end+1, :) = {b, p, a, sum(sel), mean(R.frac_active_t50(sel)), ...
                sum(sel & isnan(R.auc_active_t30)), sum(sel & isnan(R.auc_active_t50)), sum(sel & isnan(R.auc_active_t70)), ...
                mean(R.auc_poi(sel)), mean(R.auc_active_t50(sel), 'omitnan'), mean(R.auc_common(sel)), ...
                mean(R.auc_random_blocks(ok) - R.auc_poi(ok)), ...
                corr(R.n_active_t50(ok), R.auc_active_t50(ok), 'Type', 'Spearman')}; %#ok<AGROW>
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'band', 'pair', 'age_group', 'n_signals', 'mean_frac_active_t50', ...
    'n_excluded_t30', 'n_excluded_t50', 'n_excluded_t70', 'mean_auc_poi', 'mean_auc_active_t50', 'mean_auc_common', ...
    'random_blocks_minus_poi', 'rho_n_active_vs_auc_active'});
writetable(T1, fullfile(outDir, 'CC4_VALIDITY_SUMMARY.csv'));
fprintf('\n== Active fraction, exclusions (< %d instants), AUC, and the duration-only check ==\n', minPts);
disp(T1);

%% 4. Models
L = unique(R(:, {'subject', 'age_group', 'condition', 'leg', 'pair_name'}), 'rows');
L.key = L.subject + "|" + L.condition + "|" + L.leg + "|" + L.pair_name;
vars = ["auc_poi", "auc_active_t30", "auc_active_t50", "auc_active_t70", "auc_common", ...
        "auc_sub1_active", "auc_sub2_active", "auc_sub1_all", "auc_sub2_all", "frac_active_t50"];
for b = bands
    rb = R(R.band == b, :);
    [ok, i] = ismember(L.key, rb.key);
    for v = vars
        x = nan(height(L), 1); x(ok) = rb.(v)(i(ok));
        L.(b + "_" + v) = x;
    end
end
labs = struct('auc_poi', "POI, all instants (reference)", 'auc_active_t30', "co-active, theta 0.3", ...
    'auc_active_t50', "co-active, theta 0.5", 'auc_active_t70', "co-active, theta 0.7", ...
    'auc_common', "common active window (same instants for all)", ...
    'auc_sub1_active', "sub-window 1, co-active (TA 0-20 | SOL-GM 0-30)", 'auc_sub2_active', "sub-window 2, co-active (TA 60-100 | SOL-GM 30-60)", ...
    'auc_sub1_all', "sub-window 1, all instants", 'auc_sub2_all', "sub-window 2, all instants");
M = table();
for v = string(fieldnames(labs))'
    M = [M; cc_fit_primary(L, C, v, labs.(v))]; %#ok<AGROW>
end
M = [M; cc_fit_primary(L, C, "auc_active_t50", "co-active, theta 0.5, active fraction as covariate", "frac_active_t50")];
writetable(M, fullfile(outDir, 'CC4_MODELS.csv'));
fprintf('\n== Primary model per variant (Holm across the 4 models of each variant) ==\n');
disp(M(:, {'model_set', 'pair_name', 'metric', 'n_rows', 'n_subjects', 'mean_dv', 'est_age_per_sd', 'p_age_holm', ...
    'p_condition_holm', 'p_age_condition_holm', 'est_cov_per_sd', 'p_cov_holm'}));

%% 5. Figures
St = vc_style();
% (a) co-activation profiles per age group, with the POI and the common window
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1200 700]);
tl = tiledlayout(f, numel(bands), numel(pairs), 'TileSpacing', 'compact', 'Padding', 'compact');
for ib = 1:numel(bands)
    for ip = 1:numel(pairs)
        ax = nexttile(tl); hold(ax, 'on');
        cw = COMMON.(bands(ib)).(pairs(ip));
        yy = [0 1];
        d = diff([false, cw, false]); st = find(d == 1); en = find(d == -1) - 1;
        for k = 1:numel(st)
            patch(ax, tp([st(k) en(k) en(k) st(k)]), yy([1 1 2 2]), St.window, 'EdgeColor', 'none', 'HandleVisibility', 'off');
        end
        hh = gobjects(1, numel(ageOrder));
        for ia = 1:numel(ageOrder)
            sel = R.band == bands(ib) & R.pair_name == pairs(ip) & R.age_group == ageOrder(ia);
            hh(ia) = plot(ax, tp, mean(P1(sel, :) >= 0.5 & P2(sel, :) >= 0.5, 1), '-', 'Color', St.age_cols(ia, :), 'LineWidth', 1.5);
        end
        yline(ax, 0.5, ':', 'Color', St.ink, 'HandleVisibility', 'off');
        set(ax, 'XColor', St.ink, 'YColor', St.ink); ax.YGrid = 'on'; ax.GridColor = St.grid; xlim(ax, [0 100]); ylim(ax, yy);
        title(ax, sprintf('%s %s : co-activation (gris : fenêtre active commune)', bands(ib), strrep(pairs(ip), '_', '–')), ...
            'FontWeight', 'normal', 'Color', St.ink, 'FontSize', 9);
        xlabel(ax, '% du cycle de marche'); ylabel(ax, 'Part des jambes co-actives');
    end
end
legend(hh, display_label(ageOrder, C), 'Location', 'northoutside', 'Orientation', 'horizontal', 'Box', 'off');
exportgraphics(f, fullfile(outDir, 'CC4_COACTIVATION_PROFILES.png'), 'Resolution', 150);
close(f);

% (b) age effect per variant, with 95 % CI
show = ["POI, all instants (reference)", "co-active, theta 0.3", "co-active, theta 0.5", "co-active, theta 0.7", ...
    "common active window (same instants for all)", "co-active, theta 0.5, active fraction as covariate", ...
    "sub-window 1, co-active (TA 0-20 | SOL-GM 0-30)", "sub-window 2, co-active (TA 60-100 | SOL-GM 30-60)"];
xl = ["POI (réf.)", "Actif ≥ 0,3", "Actif ≥ 0,5", "Actif ≥ 0,7", "Fenêtre commune", "Actif 0,5 + covariable", "Sous-fenêtre 1 actif", "Sous-fenêtre 2 actif"];
models = unique(M.pair_name + " " + extractBefore(M.metric, "_"), 'stable');
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1300 480]);
tl = tiledlayout(f, 1, numel(models), 'TileSpacing', 'compact', 'Padding', 'compact');
for im = 1:numel(models)
    ax = nexttile(tl); hold(ax, 'on');
    for k = 1:numel(show)
        r = M(M.model_set == show(k) & M.pair_name + " " + extractBefore(M.metric, "_") == models(im), :);
        if isempty(r), continue; end
        col = St.ink; if k == 1, col = [0.1 0.1 0.1]; end
        errorbar(ax, k, r.est_age_per_sd, r.est_age_per_sd - r.ci_low_age_per_sd, r.ci_high_age_per_sd - r.est_age_per_sd, ...
            'o', 'Color', col, 'MarkerFaceColor', col, 'LineWidth', 1.2, 'CapSize', 4);
        text(ax, k, r.ci_high_age_per_sd, sprintf('  p=%.3g', r.p_age_holm), 'Rotation', 90, 'FontSize', 7, 'Color', St.ink);
    end
    yline(ax, 0, '-', 'Color', St.grid);
    set(ax, 'XTick', 1:numel(show), 'XTickLabel', xl, 'XTickLabelRotation', 40, 'XColor', St.ink, 'YColor', St.ink, 'FontSize', 8);
    ax.YGrid = 'on'; ax.GridColor = St.grid; xlim(ax, [0.4 numel(show) + 0.6]);
    yl = ylim(ax); ylim(ax, [yl(1), yl(2) + 0.35 * diff(yl)]);
    title(ax, strrep(models(im), '_', '–'), 'FontWeight', 'normal', 'Color', St.ink);
    if im == 1, ylabel(ax, 'Effet de l''âge (AUC_{norm} par écart-type d''âge, IC 95 %)'); end
end
exportgraphics(f, fullfile(outDir, 'CC4_AGE_EFFECT_BY_VARIANT.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function v = local_mean_if(a, sel, minPts)
    if sum(sel) >= minPts, v = mean(a(sel), 'omitnan'); else, v = NaN; end
end

function in = local_win(tp, Wp)
    if Wp.start_pct <= Wp.end_pct, in = tp >= Wp.start_pct & tp <= Wp.end_pct;
    else, in = tp >= Wp.start_pct | tp <= Wp.end_pct; end
end

function order = local_poi_order(tp, Wp)
% POI instants in gait-time order (a wrapped POI runs start..100 then 0..end).
    if Wp.start_pct <= Wp.end_pct
        order = find(tp >= Wp.start_pct & tp <= Wp.end_pct);
    else
        order = [find(tp >= Wp.start_pct), find(tp <= Wp.end_pct)];
    end
end

function I = local_interp(T, nT)
% Same time normalisation as compute_cycle_interpolated_coherence_core.
    [X, Y] = meshgrid(1:size(T, 2), 1:size(T, 1));
    [Xq, Yq] = meshgrid(linspace(1, size(T, 2), nT), 1:size(T, 1));
    I = interp2(X, Y, T, Xq, Yq, 'spline');
end
