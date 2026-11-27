% S2_BAND_QUALITY_BY_QC_GROUP  Artifact band audit, step 2 (read-only).
%
% Is the 20-60 Hz signal of the cycles rejected by d_a alone different from
% that of the kept cycles? Each pair cycle carries its QC group from step 1
% (S1_PAIR_CYCLE_GROUPS.csv): kept, rej_da_only, rej_db_only, rej_both,
% rej_other. On the stage b signal (as stored with the stage c bursts), each
% cycle is band-passed with 0.25 s of context on each side, then measured over
% the phase of interest widened by the wavelet margin of stage f (what the
% wavelet sees).
%
% Per channel
%   pow_20_60        mean power 20-60 Hz (signal units^2)
%   rel_pow          pow_20_60 / median pow_20_60 of all cycles of the same signal
%                    (the cycle's weight in the averaged spectra)
%   lo_hi_dB         10 log10(power 20-60 / power 60-250): spectral shape; movement
%                    leakage and slow artifacts raise it, independent of amplitude
%   crest            max |x| / RMS of the 20-60 Hz signal
%   n_trans_short    transients: 20-60 Hz envelope > 4 x its 200 ms moving median,
%                    lasting < 50 ms
% Per pair
%   r0               zero-lag correlation of the two 20-60 Hz signals
%   n_shared         transients present on both channels within +-5 ms
%   frac_no_burst    fraction of the window where neither muscle is in a stage c burst
%
% Comparisons are made two ways: pooled across cycles, and within signal (only
% signals that have both kept and rej_da_only cycles), because whole signals
% are often rejected and groups otherwise differ in participants.
%
% Reading rule, fixed before looking at the data: if rej_da_only looks like
% kept and differs from rej_both, the rejections specific to d_a do not come
% from 20-60 Hz contamination. If rej_da_only looks like rej_both, d_a also
% protects the analysed band.
%
% Reads   Results/artifact_band_audit/step1_data_loss/S1_PAIR_CYCLE_GROUPS.csv
%         Results/bands_<set>/f_cycle_level_qc_and_signal_rebuild/FINAL_SIGNAL_SUMMARY.xlsx
%         mat_data/mat_bursts_data/*_EMG_BURSTS.mat (stage c)
% Writes  Results/artifact_band_audit/step2_band_quality/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step2_band_quality');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's2.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s2_band_quality_by_qc_group  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

%% Inputs and parameters
G = readtable(fullfile(C.paths.results_dir, 'artifact_band_audit', 'step1_data_loss', 'S1_PAIR_CYCLE_GROUPS.csv'), 'TextType', 'string');
FS = readtable(fullfile(C.paths.band_results_dir, 'f_cycle_level_qc_and_signal_rebuild', 'FINAL_SIGNAL_SUMMARY.xlsx'), 'TextType', 'string');
[~, iA] = unique(FS.subject);
ageMap = containers.Map(cellstr(FS.subject(iA)), cellstr(FS.age_group(iA)));
G.age_group = string(cellfun(@(s) ageMap(s), cellstr(G.subject), 'UniformOutput', false));

WCQ = C.f_final_signals.params.wavelet_contamination_qc;
padSec = get_overall_contamination_boundary_sec(compute_wavelet_band_boundaries_from_config(WCQ), WCQ);
fs = 2000;
ctx = round(0.25 * fs);
[bB, aB] = butter(4, [20 60] / (fs/2), 'bandpass');
[bH, aH] = butter(4, [60 250] / (fs/2), 'bandpass');
baseWin = round(0.200 * fs);
trK = 4;                          % transient: envelope > trK x local moving median
shortMax = round(0.050 * fs);     % "short" = < 50 ms
shareTol = round(0.005 * fs);     % shared = within +-5 ms
fprintf('Window: POI +- %.1f ms | context %.2f s | transient > %g x 200 ms moving median, short < 50 ms, shared +-5 ms\n', ...
    1000*padSec, ctx/fs, trK);

%% Per pair cycle
n = height(G);
M = nan(n, 13);   % pow1 pow2 lohi1 lohi2 crest1 crest2 ntr1 ntr2 nshort1 nshort2 nshared r0 frac_no_burst
burstDir = C.f_final_signals.io.bursts_dir;
subs = unique(G.subject);
tStart = tic;
for is = 1:numel(subs)
    subj = subs(is);
    L = load(fullfile(burstDir, subj + "_EMG_BURSTS.mat"), 'BURSTS_DET');
    D = L.BURSTS_DET.(subj);
    rowsS = find(G.subject == subj);
    for r = rowsS'
        E1 = D.(G.condition(r)).(G.leg(r)).(G.muscle1(r));
        E2 = D.(G.condition(r)).(G.leg(r)).(G.muscle2(r));
        x1 = E1.signal(:); x2 = E2.signal(:);
        c1 = G.cycle_start_idx(r); c2 = G.cycle_end_idx(r);
        a = max(1, c1 - ctx); b = min(numel(x1), c2 + ctx);
        y1 = filtfilt(bB, aB, x1(a:b)); y2 = filtfilt(bB, aB, x2(a:b));
        h1 = filtfilt(bH, aH, x1(a:b)); h2 = filtfilt(bH, aH, x2(a:b));
        % window: POI widened by the wavelet margin, inside the cycle
        Lc = c2 - c1 + 1;
        t = (0:Lc-1)' / fs;
        iv = get_phase_intervals_for_pair(G.pair_name(r), Lc / fs, WCQ);
        win = false(Lc, 1);
        for k = 1:size(iv, 1)
            win = win | (t >= iv(k, 1) - padSec & t <= iv(k, 2) + padSec);
        end
        off = c1 - a;                         % cycle start inside the filtered segment
        w = find(win) + off;                  % window samples in segment coordinates
        p1 = mean(y1(w).^2); p2 = mean(y2(w).^2);
        M(r, 1:2) = [p1 p2];
        M(r, 3:4) = 10*log10([p1 / mean(h1(w).^2), p2 / mean(h2(w).^2)]);
        M(r, 5:6) = [max(abs(y1(w))) / sqrt(p1), max(abs(y2(w))) / sqrt(p2)];
        [ev1, ns1] = local_transients(y1, w, trK, baseWin, shortMax);
        [ev2, ns2] = local_transients(y2, w, trK, baseWin, shortMax);
        M(r, 7:10) = [size(ev1, 1) size(ev2, 1) ns1 ns2];
        M(r, 11) = local_shared(ev1, ev2, shareTol);
        M(r, 12) = corr(y1(w), y2(w));
        bm1 = E1.burst_mask(:); bm2 = E2.burst_mask(:);
        M(r, 13) = mean(~bm1(find(win) + c1 - 1) & ~bm2(find(win) + c1 - 1));
    end
    fprintf('  %s (%d/%d) %d pair cycles, %.0f s\n', subj, is, numel(subs), numel(rowsS), toc(tStart));
end

names = {'pow1', 'pow2', 'lo_hi_dB_1', 'lo_hi_dB_2', 'crest1', 'crest2', 'n_trans1', 'n_trans2', ...
    'n_trans_short1', 'n_trans_short2', 'n_shared', 'r0', 'frac_no_burst'};
for k = 1:numel(names), G.(names{k}) = M(:, k); end

% Relative power: cycle power / median power of all cycles of the same signal
for ch = 1:2
    mus = G.("muscle" + ch);
    sk = G.subject + "|" + G.condition + "|" + G.leg + "|" + mus;
    [gg, ~] = findgroups(sk);
    med = splitapply(@median, G.("pow" + ch), gg);
    G.("rel_pow" + ch) = G.("pow" + ch) ./ med(gg);
end
% Worst channel per pair cycle (what can dominate the pair's spectra)
G.rel_pow_max = max(G.rel_pow1, G.rel_pow2);
G.lo_hi_dB_mean = (G.lo_hi_dB_1 + G.lo_hi_dB_2) / 2;
G.crest_max = max(G.crest1, G.crest2);
G.n_trans_short = G.n_trans_short1 + G.n_trans_short2;
G.abs_r0 = abs(G.r0);
writetable(G, fullfile(outDir, 'S2_PAIR_CYCLE_METRICS.csv'));

%% Summaries
metrics = {'rel_pow_max', 'lo_hi_dB_mean', 'crest_max', 'n_trans_short', 'n_shared', 'r0', 'abs_r0', 'frac_no_burst'};
groups = ["kept", "rej_da_only", "rej_db_only", "rej_both", "rej_other"];
pairs = unique(G.pair_name, 'stable');
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];

% (a) pooled: median [q25 q75] per pair x group (x age group)
rows = {};
for p = pairs'
    for a = ["ALL", ageOrder]
        for gname = groups
            sel = G.pair_name == p & G.qc_group == gname & (a == "ALL" | G.age_group == a);
            if ~any(sel), continue; end
            r = {p, a, gname, sum(sel), numel(unique(G.subject(sel)))};
            for mm = metrics
                v = G.(mm{1})(sel);
                r = [r, {median(v, 'omitnan'), prctile(v, 25), prctile(v, 75)}]; %#ok<AGROW>
            end
            rows(end+1, :) = r; %#ok<AGROW>
        end
    end
end
vn = {'pair', 'age_group', 'qc_group', 'n_cycles', 'n_participants'};
for mm = metrics, vn = [vn, {[mm{1} '_med'], [mm{1} '_q25'], [mm{1} '_q75']}]; end %#ok<AGROW>
T1 = cell2table(rows, 'VariableNames', vn);
writetable(T1, fullfile(outDir, 'S2_SUMMARY_POOLED.csv'));

% (b) within signal: signals with both kept and rej_da_only (and with kept and rej_both)
G.sig = G.subject + "|" + G.condition + "|" + G.leg + "|" + G.pair_name;
rows = {};
for p = pairs'
    for cmp = ["rej_da_only", "rej_both", "rej_db_only"]
        sigs = intersect(unique(G.sig(G.pair_name == p & G.qc_group == "kept")), ...
                         unique(G.sig(G.pair_name == p & G.qc_group == cmp)));
        r = {p, cmp, numel(sigs), numel(unique(extractBefore(sigs, "|")))};
        for mm = metrics
            d = nan(numel(sigs), 1);
            for k = 1:numel(sigs)
                v = G.(mm{1});
                d(k) = median(v(G.sig == sigs(k) & G.qc_group == cmp), 'omitnan') - ...
                       median(v(G.sig == sigs(k) & G.qc_group == "kept"), 'omitnan');
            end
            if numel(d) >= 5
                pw = signrank(d);
            else
                pw = NaN;
            end
            r = [r, {median(d, 'omitnan'), prctile(d, 25), prctile(d, 75), pw}]; %#ok<AGROW>
        end
        rows(end+1, :) = r; %#ok<AGROW>
    end
end
vn = {'pair', 'compared_to_kept', 'n_signals', 'n_participants'};
for mm = metrics, vn = [vn, {[mm{1} '_dmed'], [mm{1} '_dq25'], [mm{1} '_dq75'], [mm{1} '_p_signrank']}]; end %#ok<AGROW>
T2 = cell2table(rows, 'VariableNames', vn);
writetable(T2, fullfile(outDir, 'S2_WITHIN_SIGNAL_DIFFERENCES.csv'));

%% Print
fmt = @(T, cols) T(:, cols);
fprintf('\n== Pooled medians, all ages ==\n');
disp(fmt(T1(T1.age_group == "ALL", :), [{'pair', 'qc_group', 'n_cycles', 'n_participants'}, strcat(metrics, '_med')]));
fprintf('\n== Within-signal differences (group minus kept), median and Wilcoxon p ==\n');
disp(fmt(T2, [{'pair', 'compared_to_kept', 'n_signals', 'n_participants'}, strcat(metrics, '_dmed')]));
disp(fmt(T2, [{'pair', 'compared_to_kept'}, strcat(metrics, '_p_signrank')]));
fprintf('\n== Pooled medians by age group (kept / rej_da_only / rej_both) ==\n');
sel = T1.age_group ~= "ALL" & ismember(T1.qc_group, ["kept", "rej_da_only", "rej_both"]);
disp(fmt(T1(sel, :), {'pair', 'age_group', 'qc_group', 'n_cycles', 'rel_pow_max_med', 'lo_hi_dB_mean_med', 'n_trans_short_med', 'r0_med', 'frac_no_burst_med'}));

%% Figure: distributions per pair, kept vs rej_da_only vs rej_both
S = vc_style();
gShow = ["kept", "rej_da_only", "rej_both"];
gLab = ["Gardé", "Rejeté par d_a seul", "Rejeté par les deux"];
gCol = [0.45 0.45 0.45; 0.93 0.55 0.13; 0.75 0.20 0.20];
show = {'rel_pow_max', 'Puissance 20–60 Hz relative (pire canal)', true; ...
        'lo_hi_dB_mean', 'Puissance 20–60 / 60–250 Hz (dB)', false; ...
        'n_trans_short', 'Transitoires < 50 ms (2 canaux)', false; ...
        'r0', 'Corrélation à décalage nul r', false; ...
        'frac_no_burst', 'Fraction de la fenêtre sans burst', false};
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1500 620]);
tl = tiledlayout(f, numel(pairs), size(show, 1), 'TileSpacing', 'compact', 'Padding', 'compact');
for ip = 1:numel(pairs)
    for im = 1:size(show, 1)
        ax = nexttile(tl); hold(ax, 'on');
        for ig = 1:numel(gShow)
            v = G.(show{im, 1})(G.pair_name == pairs(ip) & G.qc_group == gShow(ig));
            if show{im, 3}, v = log10(v); end
            boxchart(ax, ig * ones(size(v)), v, 'BoxFaceColor', gCol(ig, :), 'MarkerColor', gCol(ig, :), ...
                'MarkerStyle', '.', 'BoxWidth', 0.6);
        end
        set(ax, 'XTick', 1:numel(gShow), 'XTickLabel', [], 'XColor', S.ink, 'YColor', S.ink);
        ax.YGrid = 'on'; ax.GridColor = S.grid;
        if show{im, 3}
            yl = ylim(ax); tk = floor(yl(1)):ceil(yl(2));
            set(ax, 'YTick', tk, 'YTickLabel', compose('%g', 10.^tk));
        end
        if ip == 1, title(ax, show{im, 2}, 'Color', S.ink, 'FontWeight', 'normal', 'FontSize', 9); end
        if im == 1, ylabel(ax, strrep(pairs(ip), '_', '–'), 'FontWeight', 'bold'); end
        if ip == numel(pairs), set(ax, 'XTickLabel', gLab, 'XTickLabelRotation', 25); end
    end
end
exportgraphics(f, fullfile(outDir, 'S2_DISTRIBUTIONS_BY_QC_GROUP.png'), 'Resolution', 150);
close(f);

fprintf('\nDone in %.0f s. Outputs in %s\n', toc(tStart), outDir);
diary off

%% Local functions
function [ev, nShort] = local_transients(y, w, k, baseWin, shortMax)
% Runs where the 20-60 Hz envelope exceeds k x its moving median, inside window w.
    env = abs(hilbert(y));
    base = movmedian(env, baseWin);
    ex = false(size(y));
    ex(w) = env(w) > k * base(w);
    d = diff([false; ex; false]);
    ev = [find(d == 1), find(d == -1) - 1];
    nShort = sum(ev(:, 2) - ev(:, 1) + 1 < shortMax);
end

function n = local_shared(ev1, ev2, tol)
% Number of transients of channel 1 that overlap one of channel 2 within +-tol samples.
    n = 0;
    for i = 1:size(ev1, 1)
        if any(ev2(:, 1) - tol <= ev1(i, 2) & ev2(:, 2) + tol >= ev1(i, 1))
            n = n + 1;
        end
    end
end
