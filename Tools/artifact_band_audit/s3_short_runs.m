% S3_SHORT_RUNS  Artifact band audit, step 3 (read-only).
%
% What stage c's min_run_1 removes (envelope above threshold for < 50 ms), and
% what reaches the analysed cycles without ever being checked.
%
% 1. Rebuild the stage c mask before min_run_1, with stage c's own steps and
%    parameters (envelope > median per 1-min window, flat samples removed).
%    Check: re-applying remove_short_runs_local and fill_short_zeros_local per
%    window must give the stored burst_mask exactly.
% 2. Short episodes = samples above threshold before min_run_1 that are not in
%    the final burst mask (removed and not re-absorbed by gap filling).
% 3. On the analysed (kept) pair cycles, inside the POI widened by the wavelet
%    margin (what the wavelet sees), split the 20-60 Hz energy of each channel
%    into: bursts / short episodes / background (neither). Compare the three
%    parts on amplitude and spectral shape (20-60 vs 60-250 Hz power).
% 4. Per episode: duration, position in the cycle, peak envelope / threshold,
%    and whether it is shared with the other channel of the pair (an episode
%    of the other channel within +-5 ms), against a chance level (the other
%    channel's episodes shifted by +-200 ms within the cycle).
% 5. Where the energy of the kept cycles with extreme 20-60 Hz power (step 2,
%    rel_pow > 10) sits.
%
% Reads   Results/artifact_band_audit/step1_data_loss/S1_PAIR_CYCLE_GROUPS.csv
%         Results/artifact_band_audit/step2_band_quality/S2_PAIR_CYCLE_METRICS.csv
%         mat_data/mat_bursts_data/*_EMG_BURSTS.mat (stage c)
% Writes  Results/artifact_band_audit/step3_short_runs/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step3_short_runs');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's3.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s3_short_runs  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

%% Inputs and parameters
G = readtable(fullfile(C.paths.results_dir, 'artifact_band_audit', 'step2_band_quality', 'S2_PAIR_CYCLE_METRICS.csv'), 'TextType', 'string');
G = G(G.qc_group == "kept", :);
B = C.c_bursts.params;
assert(B.apply_remove_short_1 && B.apply_fill_short_zeros && ~B.apply_remove_short_2 && ~B.apply_remove_long_runs, ...
    'stage c mask-cleaning switches differ from what this script rebuilds');
WCQ = C.f_final_signals.params.wavelet_contamination_qc;
padSec = get_overall_contamination_boundary_sec(compute_wavelet_band_boundaries_from_config(WCQ), WCQ);
fs = 2000;
ctx = round(0.25 * fs);
[bB, aB] = butter(4, [20 60] / (fs/2), 'bandpass');
[bH, aH] = butter(4, [60 250] / (fs/2), 'bandpass');
shareTol = round(0.005 * fs);
chanceShift = round(0.200 * fs);   % chance level for 'shared': other channel shifted by +-200 ms
fprintf('min_run_1 = %d samples (%.0f ms), fill_zero_gap = %d (%.0f ms), threshold = P%d of the envelope per %g min\n', ...
    B.min_run_1, 1000*B.min_run_1/fs, B.fill_zero_gap, 1000*B.fill_zero_gap/fs, B.threshold_prctile, B.window_minutes);

%% Loop over subjects
muscles = unique([G.muscle1; G.muscle2]);
REC = {};       % mask reconstruction check per signal
EP = {};        % episodes inside kept cycles
CY = nan(height(G), 2, 10);  % per pair cycle x channel: Eb Es Eg (20-60 energy), Pb Ps Pg (20-60 mean power), Hb Hs Hg (60-250 mean power), n_ep_win
subs = unique(G.subject);
burstDir = C.f_final_signals.io.bursts_dir;
tStart = tic;
for is = 1:numel(subs)
    subj = subs(is);
    L = load(fullfile(burstDir, subj + "_EMG_BURSTS.mat"), 'BURSTS_DET');
    D = L.BURSTS_DET.(subj);
    rowsS = find(G.subject == subj);
    sigKeys = unique(G.condition(rowsS) + "|" + G.leg(rowsS));
    % rebuild masks for every signal of this subject used by a kept cycle
    S = struct();
    for ik = 1:numel(sigKeys)
        parts = split(sigKeys(ik), "|");
        cond = parts(1); leg = parts(2);
        for mus = muscles'
            if ~isfield(D.(cond).(leg), mus), continue; end
            E = D.(cond).(leg).(mus);
            [pre, thrv, rec] = local_rebuild_mask(E.envelope(:), fs, B);
            fin = logical(E.burst_mask(:));
            REC(end+1, :) = {subj, cond, leg, mus, numel(fin), sum(rec ~= fin), sum(pre & ~fin)}; %#ok<AGROW>
            short = pre & ~fin;
            S.(cond).(leg).(mus) = struct('x', E.signal(:), 'env', E.envelope(:), 'thr', thrv, 'fin', fin, ...
                'short', short, 'runs', logical_to_runs_local(short));
        end
    end
    % kept pair cycles
    EPs = {};
    for r = rowsS'
        A = {S.(G.condition(r)).(G.leg(r)).(G.muscle1(r)), S.(G.condition(r)).(G.leg(r)).(G.muscle2(r))};
        c1 = G.cycle_start_idx(r); c2 = G.cycle_end_idx(r); Lc = c2 - c1 + 1;
        t = (0:Lc-1)' / fs;
        iv = get_phase_intervals_for_pair(G.pair_name(r), Lc / fs, WCQ);
        win = false(Lc, 1);
        for k = 1:size(iv, 1), win = win | (t >= iv(k, 1) - padSec & t <= iv(k, 2) + padSec); end
        a = max(1, c1 - ctx); b = min(numel(A{1}.x), c2 + ctx); off = c1 - a;
        epc = cell(1, 2);
        for ch = 1:2
            y = filtfilt(bB, aB, A{ch}.x(a:b)); h = filtfilt(bH, aH, A{ch}.x(a:b));
            y = y((1:Lc) + off); h = h((1:Lc) + off);
            fin = A{ch}.fin(c1:c2); sh = A{ch}.short(c1:c2); bg = ~fin & ~sh;
            parts = {win & fin, win & sh, win & bg};
            for k = 1:3
                CY(r, ch, k) = sum(y(parts{k}).^2);
                if any(parts{k})
                    CY(r, ch, 3 + k) = mean(y(parts{k}).^2);
                    CY(r, ch, 6 + k) = mean(h(parts{k}).^2);
                end
            end
            % episodes of this channel overlapping the cycle
            rr = A{ch}.runs;
            rr = rr(rr(:, 2) >= c1 & rr(:, 1) <= c2, :);
            rr = [max(rr(:, 1), c1), min(rr(:, 2), c2)];
            epc{ch} = rr;
            CY(r, ch, 10) = sum(arrayfun(@(i) any(win(rr(i, 1)-c1+1:rr(i, 2)-c1+1)), 1:size(rr, 1)));
        end
        for ch = 1:2
            rr = epc{ch}; ro = epc{3 - ch};
            mus = G.("muscle" + ch)(r);
            for i = 1:size(rr, 1)
                s1 = rr(i, 1); s2 = rr(i, 2);
                inWin = any(win(s1-c1+1:s2-c1+1));
                shared = ~isempty(ro) && any(ro(:, 1) - shareTol <= s2 & ro(:, 2) + shareTol >= s1);
                % chance level: the other channel's episodes shifted by +-200 ms (circular within the cycle)
                ch_lvl = 0;
                for sgn = [-1 1]
                    if isempty(ro), continue; end
                    q1 = mod(ro(:, 1) - c1 + sgn * chanceShift, Lc); q2 = q1 + (ro(:, 2) - ro(:, 1));
                    e1 = s1 - c1; e2 = s2 - c1;
                    ch_lvl = ch_lvl + 0.5 * any((q1 - shareTol <= e2 & q2 + shareTol >= e1) | ...
                                                 (q1 - Lc - shareTol <= e2 & q2 - Lc + shareTol >= e1));
                end
                inOtherBurst = any(A{3 - ch}.fin(max(1, s1 - shareTol):min(numel(A{3 - ch}.fin), s2 + shareTol)));
                pk = max(A{ch}.env(s1:s2) ./ A{ch}.thr(s1:s2));
                EPs(end+1, :) = {G.subject(r), G.age_group(r), G.condition(r), G.leg(r), G.pair_name(r), mus, ...
                    G.cycle_number(r), 1000 * (s2 - s1 + 1) / fs, 100 * ((s1 + s2) / 2 - c1) / Lc, inWin, shared, ch_lvl, inOtherBurst, pk}; %#ok<AGROW>
            end
        end
    end
    EP = [EP; EPs]; %#ok<AGROW>
    fprintf('  %s (%d/%d) %d kept pair cycles, %.0f s\n', subj, is, numel(subs), numel(rowsS), toc(tStart));
end

%% Check of the mask reconstruction
R = cell2table(REC, 'VariableNames', {'subject', 'condition', 'leg', 'muscle', 'n_samples', 'n_mismatch', 'n_short_samples'});
writetable(R, fullfile(outDir, 'S3_MASK_RECONSTRUCTION_CHECK.csv'));
fprintf('\nCHECK mask rebuild: %d / %d signals reproduce burst_mask exactly (%d mismatching samples in all)\n', ...
    sum(R.n_mismatch == 0), height(R), sum(R.n_mismatch));
fprintf('Short-episode samples: %.2f%% of all samples of these signals\n', 100 * sum(R.n_short_samples) / sum(R.n_samples));

%% Episodes
EPt = cell2table(EP, 'VariableNames', {'subject', 'age_group', 'condition', 'leg', 'pair_name', 'muscle', 'cycle_number', ...
    'duration_ms', 'centre_pct', 'in_window', 'shared_with_other_channel', 'shared_chance_level', 'near_other_channel_burst', 'peak_env_over_thr'});
writetable(EPt, fullfile(outDir, 'S3_EPISODES_IN_KEPT_CYCLES.csv'));

%% Energy shares per kept pair cycle (window)
nm = {'E_burst', 'E_short', 'E_bg', 'P_burst', 'P_short', 'P_bg', 'H_burst', 'H_short', 'H_bg', 'n_ep_in_window'};
for ch = 1:2
    for k = 1:numel(nm), G.(nm{k} + "_" + ch) = CY(:, ch, k); end
    Et = G.("E_burst_" + ch) + G.("E_short_" + ch) + G.("E_bg_" + ch);
    G.("share_short_" + ch) = G.("E_short_" + ch) ./ Et;
    G.("share_bg_" + ch) = G.("E_bg_" + ch) ./ Et;
    G.("share_burst_" + ch) = G.("E_burst_" + ch) ./ Et;
end
writetable(G, fullfile(outDir, 'S3_KEPT_CYCLE_ENERGY.csv'));

%% Summaries
pairs = unique(G.pair_name, 'stable');
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
rows = {};
for p = pairs'
    for a = ["ALL", ageOrder]
        sel = G.pair_name == p & (a == "ALL" | G.age_group == a);
        e = EPt(EPt.pair_name == p & (a == "ALL" | EPt.age_group == a) & EPt.in_window, :);
        sb = [G.share_burst_1(sel); G.share_burst_2(sel)];
        ss = [G.share_short_1(sel); G.share_short_2(sel)];
        sg = [G.share_bg_1(sel); G.share_bg_2(sel)];
        % amplitude and spectral shape of the three parts (pooled over channels)
        Pb = [G.P_burst_1(sel); G.P_burst_2(sel)]; Ps = [G.P_short_1(sel); G.P_short_2(sel)]; Pg = [G.P_bg_1(sel); G.P_bg_2(sel)];
        Hb = [G.H_burst_1(sel); G.H_burst_2(sel)]; Hs = [G.H_short_1(sel); G.H_short_2(sel)]; Hg = [G.H_bg_1(sel); G.H_bg_2(sel)];
        rows(end+1, :) = {p, a, sum(sel), height(e), height(e) / sum(sel), median(e.duration_ms), ...
            mean(e.shared_with_other_channel), mean(e.shared_chance_level), mean(e.near_other_channel_burst), median(e.peak_env_over_thr), ...
            median(sb, 'omitnan'), median(ss, 'omitnan'), median(sg, 'omitnan'), prctile(ss, 95), ...
            median(10*log10(Ps ./ Pg), 'omitnan'), median(10*log10(Pb ./ Pg), 'omitnan'), ...
            median(10*log10(Pb ./ Hb), 'omitnan'), median(10*log10(Ps ./ Hs), 'omitnan'), median(10*log10(Pg ./ Hg), 'omitnan')}; %#ok<AGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'pair', 'age_group', 'n_kept_cycles', 'n_episodes_in_window', 'episodes_per_cycle', ...
    'episode_duration_ms_med', 'frac_episodes_shared', 'frac_shared_chance', 'frac_episodes_near_other_burst', 'episode_peak_env_over_thr_med', ...
    'share_E2060_burst_med', 'share_E2060_short_med', 'share_E2060_bg_med', 'share_E2060_short_p95', ...
    'short_vs_bg_power_dB', 'burst_vs_bg_power_dB', 'lo_hi_dB_burst', 'lo_hi_dB_short', 'lo_hi_dB_bg'});
writetable(T, fullfile(outDir, 'S3_SUMMARY.csv'));
fprintf('\n== Short episodes in the analysed window of kept cycles, and where the 20-60 Hz energy sits ==\n');
disp(T(:, 1:10)); disp(T(:, [1 2 11:end]));

% Extreme kept cycles from step 2
X = G(G.rel_pow_max > 10, :);
X.share_short_max = max(X.share_short_1, X.share_short_2);
X.share_bg_max = max(X.share_bg_1, X.share_bg_2);
fprintf('\n== Kept cycles with rel_pow > 10 (step 2): where their 20-60 Hz energy sits ==\n');
disp(X(:, {'subject', 'condition', 'leg', 'pair_name', 'cycle_number', 'rel_pow1', 'rel_pow2', ...
    'share_burst_1', 'share_short_1', 'share_bg_1', 'share_burst_2', 'share_short_2', 'share_bg_2'}));

%% Figures
St = vc_style();
% (a) where episodes occur in the cycle, per muscle (all vs shared)
musL = unique(EPt.muscle, 'stable');
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1300 520]);
tl = tiledlayout(f, 2, numel(musL), 'TileSpacing', 'compact', 'Padding', 'compact');
edges = 0:2:100;
for row = 1:2
    for im = 1:numel(musL)
        ax = nexttile(tl); hold(ax, 'on');
        e = EPt(EPt.muscle == musL(im), :);
        if row == 2, e = e(e.shared_with_other_channel, :); end
        nCyc = sum(G.muscle1 == musL(im) | G.muscle2 == musL(im));
        histogram(ax, e.centre_pct, edges, 'Normalization', 'count', 'FaceColor', St.ink, 'EdgeColor', 'none');
        ax.YTickLabel = compose('%.2f', ax.YTick / nCyc);
        set(ax, 'XColor', St.ink, 'YColor', St.ink); ax.YGrid = 'on'; ax.GridColor = St.grid; xlim(ax, [0 100]);
        tt = erase(musL(im), ["EMG_", "_Concat"]);
        if row == 1
            title(ax, sprintf('%s : tous les épisodes', tt), 'FontWeight', 'normal', 'Color', St.ink);
        else
            title(ax, sprintf('%s : simultanés sur l''autre canal', tt), 'FontWeight', 'normal', 'Color', St.ink);
            xlabel(ax, '% du cycle de marche');
        end
        if im == 1, ylabel(ax, 'Épisodes par cycle, par tranche de 2 %'); end
    end
end
exportgraphics(f, fullfile(outDir, 'S3_EPISODE_TIMING.png'), 'Resolution', 150);
close(f);

% (b) share of the analysed 20-60 Hz energy per part, per pair x age group
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1150 430]);
tl = tiledlayout(f, 1, numel(pairs), 'TileSpacing', 'compact', 'Padding', 'compact');
partCol = [0.30 0.45 0.70; 0.93 0.55 0.13; 0.75 0.75 0.73];
for ip = 1:numel(pairs)
    ax = nexttile(tl);
    Y = zeros(numel(ageOrder), 3);
    for ia = 1:numel(ageOrder)
        sel = G.pair_name == pairs(ip) & G.age_group == ageOrder(ia);
                % median per-cycle shares, renormalised to 1, so that one huge cycle does not set the bar
        sh = [median([G.share_burst_1(sel); G.share_burst_2(sel)], 'omitnan'), median([G.share_short_1(sel); G.share_short_2(sel)], 'omitnan'), ...
              median([G.share_bg_1(sel); G.share_bg_2(sel)], 'omitnan')];
        Y(ia, :) = sh / sum(sh);
    end
    hb = bar(ax, 100 * Y, 'stacked', 'EdgeColor', 'none');
    for k = 1:3, hb(k).FaceColor = partCol(k, :); end
    set(ax, 'XTickLabel', ageOrder, 'XColor', St.ink, 'YColor', St.ink); ylim(ax, [0 100]);
    ylabel(ax, '% de l''énergie 20–60 Hz analysée (médiane par cycle)');
    title(ax, strrep(pairs(ip), '_', '–'), 'Color', St.ink);
end
legend(hb, ["Bursts (contrôlés)", "Épisodes < 50 ms (non contrôlés)", "Fond (non contrôlé)"], ...
    'Location', 'northoutside', 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 9);
exportgraphics(f, fullfile(outDir, 'S3_ENERGY_SHARES.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function [pre, thrv, rec] = local_rebuild_mask(env, fs, B)
% Stage c's mask before min_run_1 (pre), the per-sample threshold, and the mask
% after re-applying stage c's cleaning per window (rec, to compare with burst_mask).
    n = numel(env);
    win = round(fs * 60 * B.window_minutes);
    pre = false(n, 1); rec = false(n, 1); thrv = nan(n, 1);
    for i0 = 1:win:n
        i1 = min(i0 + win - 1, n);
        e = env(i0:i1);
        if std(e, 'omitnan') < B.flat_global_std_thr || max(e) <= 0
            continue;
        end
        thr = prctile(e, B.threshold_prctile);
        m = e > thr;
        m(movstd(e, round(B.local_std_window_sec * fs), 'omitnan') < B.flat_local_std_thr) = false;
        pre(i0:i1) = m;
        thrv(i0:i1) = thr;
        rec(i0:i1) = fill_short_zeros_local(remove_short_runs_local(m, B.min_run_1), B.fill_zero_gap);
    end
end
